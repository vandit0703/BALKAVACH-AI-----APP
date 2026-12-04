"""Server-side parental consent: submission validation, gates, withdrawal and re-consent.

See docs/release/consent-enforcement-design.md. Runs only against the disposable test database.
"""

from __future__ import annotations

import inspect
import re
from pathlib import Path
from uuid import UUID

from app.db.base import get_model
from tests.harness import PASSWORD

DRAFT = "2026-10-draft"
TERMS = "parent_guardian_terms"


def _consent(api, token, family_id, **overrides):
	body = {"consent_type": TERMS, "document_version": DRAFT, "accepted": True}
	body.update(overrides)
	return api.post(f"/settings/families/{family_id}/consents", token, body)


def _parent_family(api):
	parent = api.register_parent()
	return parent, api.create_family(parent["token"])


def _error(response):
	return response.json()["error"]


def _revoke_all(api, token, family_id):
	for row in api.get(f"/settings/families/{family_id}/consents", token).json():
		if row["revoked_at"] is None:
			assert api.post(f"/settings/consents/{row['id']}/revoke", token, {}).status_code == 200


def _set_version(api, admin, version):
	response = api.client.put(
		"/api/v1/admin/settings/consent_versions",
		headers=api.auth(admin["token"]),
		json={"value": {TERMS: version}},
	)
	assert response.status_code == 200, response.text


def _child_payload(name="Kid"):
	from uuid import uuid4

	from tests.harness import default_child_birth_date

	return {
		"display_name": name,
		"username": f"kid-{uuid4().hex[:12]}",
		"password": PASSWORD,
		"date_of_birth": default_child_birth_date(),
		"preferred_language": "en",
	}


# 1, 2 -- child-profile creation ------------------------------------------------------------------


def test_child_creation_without_consent_is_refused(api):
	parent, family = _parent_family(api)
	response = api.post(f"/families/{family['id']}/children", parent["token"], _child_payload())
	assert response.status_code == 403
	error = _error(response)
	assert error["code"] == "consent_required"
	assert error["details"] == {"consent_type": TERMS, "required_version": DRAFT, "scope": "parent"}
	ChildProfile = get_model("ChildProfile")
	assert api.session.query(ChildProfile).filter(ChildProfile.family_id == UUID(family["id"])).count() == 0


def test_child_creation_with_valid_consent_succeeds(api):
	parent, family = _parent_family(api)
	assert _consent(api, parent["token"], family["id"]).status_code == 201
	assert api.post(f"/families/{family['id']}/children", parent["token"], _child_payload()).status_code == 201


def test_co_parent_needs_own_consent_to_create_children(api):
	parent, family = _parent_family(api)
	assert _consent(api, parent["token"], family["id"]).status_code == 201
	co = api.register_parent("Co Parent")
	FamilyMember = get_model("FamilyMember")
	api.session.add(
		FamilyMember(
			family_id=UUID(family["id"]),
			user_id=UUID(co["id"]),
			relationship="parent",
			is_primary_parent=False,
			is_active=True,
		)
	)
	api.session.commit()
	refused = api.post(f"/families/{family['id']}/children", co["token"], _child_payload())
	assert refused.status_code == 403 and _error(refused)["details"]["scope"] == "parent"
	assert _consent(api, co["token"], family["id"]).status_code == 201
	assert api.post(f"/families/{family['id']}/children", co["token"], _child_payload()).status_code == 201


# 3, 4 -- submission validation ---------------------------------------------------------------------


def test_unsupported_or_forged_submissions_are_rejected(api):
	parent, family = _parent_family(api)
	token, fid = parent["token"], family["id"]

	future = _consent(api, token, fid, document_version="2099-01-01")
	assert future.status_code == 422
	assert _error(future)["code"] == "consent_version_mismatch"
	assert _error(future)["details"]["required_version"] == DRAFT

	# Per-child Panda grants have their own flows and disclosures; they cannot be posted here.
	forged = _consent(api, token, fid, consent_type="panda_voice", document_version="panda-voice-2026-11-20")
	assert forged.status_code == 422 and _error(forged)["code"] == "unsupported_consent_type"

	refusal = _consent(api, token, fid, accepted=False)
	assert refusal.status_code == 422 and _error(refusal)["code"] == "consent_not_accepted"

	child = api.create_child(token, fid)  # records a valid consent first
	scoped = _consent(api, token, fid, child_id=child["id"])
	assert scoped.status_code == 422 and _error(scoped)["code"] == "consent_child_not_supported"

	ConsentRecord = get_model("ConsentRecord")
	rows = api.session.query(ConsentRecord).filter(ConsentRecord.family_id == UUID(fid)).all()
	assert [(r.consent_type, r.document_version) for r in rows] == [(TERMS, DRAFT)]


def test_missing_consent_version_is_rejected(api):
	parent, family = _parent_family(api)
	response = api.post(
		f"/settings/families/{family['id']}/consents",
		parent["token"],
		{"consent_type": TERMS, "accepted": True},
	)
	assert response.status_code == 422


def test_resubmitting_the_same_version_does_not_duplicate(api):
	parent, family = _parent_family(api)
	first = _consent(api, parent["token"], family["id"])
	second = _consent(api, parent["token"], family["id"])
	assert (first.status_code, second.status_code) == (201, 200)
	assert first.json()["id"] == second.json()["id"]
	assert len(api.get(f"/settings/families/{family['id']}/consents", parent["token"]).json()) == 1


def test_server_records_its_own_version_and_time(api):
	parent, family = _parent_family(api)
	body = _consent(api, parent["token"], family["id"], document_version=f"  {DRAFT} ").json()
	assert body["document_version"] == DRAFT
	assert body["accepted"] is True and body["accepted_at"] is not None
	assert body["parent_user_id"] == parent["id"] and body["family_id"] == family["id"]


# 5, 6, 7 -- revoked and outdated consent, re-consent ----------------------------------------------------


def test_revoked_consent_blocks_child_creation_login_and_use(api):
	ctx = api.family_with_child()
	token, fid, child = ctx["parent"]["token"], ctx["family"]["id"], ctx["child"]
	_revoke_all(api, token, fid)

	assert _error(api.post(f"/families/{fid}/children", token, _child_payload()))["code"] == "consent_required"
	login = api.post("/auth/login", json={"username": child["username"], "password": PASSWORD})
	assert login.status_code == 403 and _error(login)["code"] == "consent_required"
	blocked = api.get(f"/progress/children/{child['id']}", child["token"])
	assert blocked.status_code == 403 and _error(blocked)["details"]["scope"] == "family"


def test_outdated_version_blocks_until_reconsent(api):
	ctx = api.family_with_child()
	admin = api.make_admin()
	token, fid, child = ctx["parent"]["token"], ctx["family"]["id"], ctx["child"]
	_set_version(api, admin, "2027-01-01")

	assert api.get(f"/progress/children/{child['id']}", child["token"]).status_code == 403
	assert api.post(f"/families/{fid}/children", token, _child_payload()).status_code == 403
	stale = _consent(api, token, fid, document_version=DRAFT)
	assert stale.status_code == 422 and _error(stale)["details"]["required_version"] == "2027-01-01"

	status = api.get(f"/settings/families/{fid}/consent-status", token).json()
	assert status["reconsent_required"] is True and status["family_consent_active"] is False

	assert _consent(api, token, fid, document_version="2027-01-01").status_code == 201
	status = api.get(f"/settings/families/{fid}/consent-status", token).json()
	assert status["reconsent_required"] is False
	assert status["family_consent_active"] is True and status["parent_consent_active"] is True
	assert api.get(f"/progress/children/{child['id']}", child["token"]).status_code == 200
	assert api.post(f"/families/{fid}/children", token, _child_payload()).status_code == 201


# 8, 9 -- cross-family access and revocation authority -------------------------------------------------------


def test_parent_cannot_touch_another_familys_consent(api):
	a = api.family_with_child()
	b = api.family_with_child()
	fid = a["family"]["id"]
	assert _consent(api, b["parent"]["token"], fid).status_code == 404
	assert api.get(f"/settings/families/{fid}/consents", b["parent"]["token"]).status_code == 404
	assert api.get(f"/settings/families/{fid}/consent-status", b["parent"]["token"]).status_code == 404
	record = api.get(f"/settings/families/{fid}/consents", a["parent"]["token"]).json()[0]
	assert api.post(f"/settings/consents/{record['id']}/revoke", b["parent"]["token"], {}).status_code == 404
	# A child cannot read or revoke consent records.
	assert api.get(f"/settings/families/{fid}/consents", a["child"]["token"]).status_code == 403
	assert api.post(f"/settings/consents/{record['id']}/revoke", a["child"]["token"], {}).status_code == 403
	assert api.get(f"/settings/families/{fid}/consents", a["parent"]["token"]).json()[0]["revoked_at"] is None


def test_departed_parents_consent_no_longer_counts(api):
	ctx = api.family_with_child()
	FamilyMember = get_model("FamilyMember")
	member = (
		api.session.query(FamilyMember)
		.filter(FamilyMember.family_id == UUID(ctx["family"]["id"]), FamilyMember.user_id == UUID(ctx["parent"]["id"]))
		.one()
	)
	member.is_active = False
	api.session.commit()
	assert api.get(f"/progress/children/{ctx['child']['id']}", ctx["child"]["token"]).status_code == 403


# 10 -- withdrawal and restoration -----------------------------------------------------------------------


def test_withdrawal_keeps_data_and_parent_access_and_reconsent_restores(api):
	ctx = api.family_with_child()
	token, fid, child = ctx["parent"]["token"], ctx["family"]["id"], ctx["child"]
	task = api.create_task(token, fid)
	submission = api.submit(child["token"], task["id"])
	assert submission.status_code == 201, submission.text
	_revoke_all(api, token, fid)

	# Child: every request refused, whichever dependency the route uses.
	for path in (f"/progress/children/{child['id']}", "/tasks", "/settings/me", "/notifications"):
		assert api.get(path, child["token"]).status_code == 403, path
	assert api.submit(child["token"], task["id"]).status_code == 403

	# Parent: reads, consent management and deletion still work; processing is refused.
	assert api.get(f"/families/{fid}/children", token).status_code == 200
	assert api.get(f"/progress/children/{child['id']}", token).status_code == 200
	assert api.get(f"/settings/families/{fid}/consents", token).status_code == 200
	assert _error(api.review(token, submission.json()["id"]))["code"] == "consent_required"
	assert api.post("/tasks", token, {"family_id": fid, "title": "New", "star_reward": 5}).status_code == 403
	assert api.patch(f"/families/{fid}/children/{child['id']}", token, {"display_name": "X"}).status_code == 403
	assert api.post(f"/auth/children/{child['id']}/session", token).status_code == 403
	assert api.post(f"/families/{fid}/children/{child['id']}/link-code", token).status_code == 403
	# Pausing a child reduces processing and stays allowed.
	assert api.patch(f"/families/{fid}/children/{child['id']}", token, {"is_active": False}).status_code == 200
	assert api.patch(f"/families/{fid}/children/{child['id']}", token, {"is_active": True}).status_code == 403

	# Nothing was deleted.
	TaskSubmission = get_model("TaskSubmission")
	assert api.session.query(TaskSubmission).filter(TaskSubmission.id == UUID(submission.json()["id"])).count() == 1

	# Re-consent restores the same child token without a new sign-in, and the pending review can proceed.
	assert _consent(api, token, fid).status_code == 201
	assert api.patch(f"/families/{fid}/children/{child['id']}", token, {"is_active": True}).status_code == 200
	assert api.get(f"/progress/children/{child['id']}", child["token"]).status_code == 200
	assert api.review(token, submission.json()["id"]).status_code == 200


def test_link_code_is_not_consumed_while_consent_is_withdrawn(api):
	ctx = api.family_with_child()
	token, fid, child = ctx["parent"]["token"], ctx["family"]["id"], ctx["child"]
	code = api.post(f"/families/{fid}/children/{child['id']}/link-code", token)
	assert code.status_code == 201, code.text
	raw = code.json()["code"]
	_revoke_all(api, token, fid)
	assert _error(api.post("/auth/child-link/redeem", json={"code": raw}))["code"] == "consent_required"
	assert _consent(api, token, fid).status_code == 201
	assert api.post("/auth/child-link/redeem", json={"code": raw}).status_code == 200


def test_push_is_not_sent_to_children_without_consent(api):
	from app.services import consent_service

	ctx = api.family_with_child()
	child_user = UUID(ctx["child"]["user_id"])
	assert consent_service.child_user_allowed(api.session, child_user) is True
	_revoke_all(api, ctx["parent"]["token"], ctx["family"]["id"])
	assert consent_service.child_user_allowed(api.session, child_user) is False


def test_enforcement_switch_disables_gates_but_not_validation(api, monkeypatch):
	from app.core.config import settings

	monkeypatch.setattr(settings, "consent_enforcement_enabled", False)
	parent, family = _parent_family(api)
	assert api.post(f"/families/{family['id']}/children", parent["token"], _child_payload()).status_code == 201
	assert _consent(api, parent["token"], family["id"], document_version="2099").status_code == 422


# 11 -- every child-profile creation route ---------------------------------------------------------------


def test_only_one_route_creates_child_profiles_and_it_is_gated():
	from fastapi import APIRouter
	from fastapi.routing import APIRoute

	import app.api.router as api_router_module
	from app.main import app

	routes = [r for r in app.routes if isinstance(r, APIRoute)]
	for name, value in vars(api_router_module).items():
		if isinstance(value, APIRouter) and name != "api_router":
			routes.extend(r for r in value.routes if isinstance(r, APIRoute))
	assert len(routes) > 100, "route walk found too few routes"
	creators = [r for r in routes if "ChildProfile(" in inspect.getsource(r.endpoint)]
	assert [(r.path, sorted(r.methods)) for r in creators] == [("/families/{family_id}/children", ["POST"])]
	assert "require_parent_consent" in inspect.getsource(creators[0].endpoint)
	# No service or admin module constructs a child profile either.
	import app as app_package

	app_dir = Path(app_package.__file__).resolve().parent
	assert (app_dir / "api" / "v1" / "families.py").is_file()
	constructing = sorted(
		str(path.relative_to(app_dir)).replace("\\", "/")
		for path in app_dir.rglob("*.py")
		if re.search(r"\bChildProfile\(", path.read_text(encoding="utf-8"))
	)
	assert constructing == ["api/v1/families.py"]


# 12 -- account deletion after withdrawal ----------------------------------------------------------------


def test_account_can_be_deleted_after_withdrawal(api):
	ctx = api.family_with_child()
	token, fid = ctx["parent"]["token"], ctx["family"]["id"]
	_revoke_all(api, token, fid)
	res = api.client.request(
		"DELETE",
		"/api/v1/auth/account",
		headers={"Authorization": f"Bearer {token}"},
		json={"password": PASSWORD},
	)
	assert res.status_code in (200, 204), res.text
	Family = get_model("Family")
	assert api.session.query(Family).filter(Family.id == UUID(fid)).count() == 0


def test_child_profile_can_be_deleted_after_withdrawal(api):
	ctx = api.family_with_child()
	token, fid, child = ctx["parent"]["token"], ctx["family"]["id"], ctx["child"]
	_revoke_all(api, token, fid)
	res = api.client.request(
		"DELETE",
		f"/api/v1/families/{fid}/children/{child['id']}",
		headers={"Authorization": f"Bearer {token}"},
		json={"password": PASSWORD},
	)
	assert res.status_code in (200, 204), res.text
