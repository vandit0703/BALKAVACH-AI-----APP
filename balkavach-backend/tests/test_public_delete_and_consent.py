"""Tests for public /delete-account page, OTP deletion flow, and consent versioning."""

from __future__ import annotations

import io
from uuid import UUID

from PIL import Image

from app.db.base import get_model
from app.integrations import email as mailer
from app.integrations import storage as storage_mod
from app.services import account_deletion_service
from tests.harness import PASSWORD


def _png_bytes() -> bytes:
	buf = io.BytesIO()
	Image.new("RGB", (8, 8), color=(10, 20, 30)).save(buf, format="PNG")
	return buf.getvalue()


def test_public_delete_account_page_accessible_with_csp_and_privacy_link(api):
	res = api.client.get("/delete-account")
	assert res.status_code == 200
	assert "text/html" in res.headers.get("content-type", "")
	assert res.headers.get("Cache-Control") == "no-store"
	assert res.headers.get("X-Frame-Options") == "DENY"
	assert "nonce-" in (res.headers.get("Content-Security-Policy") or "")
	# The legal pages are served by this same (API) host, so the link is relative.
	assert 'href="/privacy-policy"' in res.text
	assert "permanently deletes" in res.text


def test_public_delete_request_does_not_enumerate_emails(api, monkeypatch):
	monkeypatch.setattr(mailer, "email_configured", lambda: True)
	sent: list[tuple[str, str]] = []
	monkeypatch.setattr(mailer, "send_account_deletion_code", lambda email, otp, minutes: sent.append((email, otp)))

	# Unknown email still gets 202 with generic message and no email sent
	unknown = api.post("/auth/account/delete-request", json={"email": "nobody@example.com"})
	assert unknown.status_code == 202
	assert sent == []
	assert "If an account exists" in unknown.json()["message"]

	# Known parent gets the exact same 202 response and receives an OTP
	ctx = api.family_with_child()
	known = api.post("/auth/account/delete-request", json={"email": ctx["parent"]["email"]})
	assert known.status_code == 202
	assert known.json() == unknown.json()
	assert len(sent) == 1
	assert sent[0][0] == ctx["parent"]["email"]


def test_public_delete_confirm_requires_confirmation_and_valid_otp(api, monkeypatch):
	monkeypatch.setattr(mailer, "email_configured", lambda: True)
	sent: list[tuple[str, str]] = []
	monkeypatch.setattr(mailer, "send_account_deletion_code", lambda email, otp, minutes: sent.append((email, otp)))

	ctx = api.family_with_child()
	child_session = api.post(f"/auth/children/{ctx['child']['id']}/session", ctx["parent"]["token"]).json()
	upload_res = api.client.post(
		"/api/v1/uploads/task-proofs",
		headers={"Authorization": f"Bearer {child_session['access_token']}"},
		files={"file": ("proof.png", _png_bytes(), "image/png")},
	)
	assert upload_res.status_code == 201
	storage_key = (
		api.session.query(get_model("ProofUpload"))
		.filter(get_model("ProofUpload").id == UUID(upload_res.json()["upload_id"]))
		.one()
		.storage_key
	)

	req = api.post("/auth/account/delete-request", json={"email": ctx["parent"]["email"]})
	assert req.status_code == 202
	otp = sent[0][1]

	# Missing explicit confirmation
	no_confirm = api.post(
		"/auth/account/delete-confirm",
		json={"email": ctx["parent"]["email"], "otp": otp, "confirm": False},
	)
	assert no_confirm.status_code == 422

	# Wrong OTP
	bad_otp = api.post(
		"/auth/account/delete-confirm",
		json={"email": ctx["parent"]["email"], "otp": "000000", "confirm": True},
	)
	assert bad_otp.status_code == 400

	# Correct OTP + confirmation deletes account & storage
	ok = api.post(
		"/auth/account/delete-confirm",
		json={"email": ctx["parent"]["email"], "otp": otp, "confirm": True},
	)
	assert ok.status_code == 204
	assert api.get("/auth/me", ctx["parent"]["token"]).status_code == 401
	assert storage_mod.get_storage_provider().get(storage_key) is None


def test_public_delete_confirm_reports_503_when_storage_pending(api, monkeypatch):
	monkeypatch.setattr(mailer, "email_configured", lambda: True)
	sent: list[tuple[str, str]] = []
	monkeypatch.setattr(mailer, "send_account_deletion_code", lambda email, otp, minutes: sent.append((email, otp)))

	ctx = api.family_with_child()
	child_session = api.post(f"/auth/children/{ctx['child']['id']}/session", ctx["parent"]["token"]).json()
	api.client.post(
		"/api/v1/uploads/task-proofs",
		headers={"Authorization": f"Bearer {child_session['access_token']}"},
		files={"file": ("proof.png", _png_bytes(), "image/png")},
	)

	api.post("/auth/account/delete-request", json={"email": ctx["parent"]["email"]})
	otp = sent[0][1]

	class BrokenStorage:
		def delete(self, key):
			raise RuntimeError("S3 unavailable")

	monkeypatch.setattr(account_deletion_service, "get_storage_provider", lambda: BrokenStorage())
	res = api.post(
		"/auth/account/delete-confirm",
		json={"email": ctx["parent"]["email"], "otp": otp, "confirm": True},
	)
	assert res.status_code == 503
	assert res.json()["error"]["code"] == "deletion_incomplete"


def test_consent_versioning_status_and_reconsent_flow(api):
	parent = api.register_parent()
	ctx = {"parent": parent, "family": api.create_family(parent["token"])}
	admin = api.make_admin()

	# Initially unaccepted -> reconsent_required=True, is_draft=True (2026-10-draft)
	status1 = api.get(f"/settings/families/{ctx['family']['id']}/consent-status", ctx["parent"]["token"])
	assert status1.status_code == 200
	body1 = status1.json()
	assert body1["reconsent_required"] is True
	assert body1["is_draft"] is True
	assert body1["required_versions"]["parent_guardian_terms"] == "2026-10-draft"

	# Record consent for current version
	rec = api.post(
		f"/settings/families/{ctx['family']['id']}/consents",
		ctx["parent"]["token"],
		{
			"consent_type": "parent_guardian_terms",
			"document_version": "2026-10-draft",
			"accepted": True,
		},
	)
	assert rec.status_code == 201

	status2 = api.get(f"/settings/families/{ctx['family']['id']}/consent-status", ctx["parent"]["token"]).json()
	assert status2["reconsent_required"] is False
	assert status2["missing_or_outdated"] == []

	# Admin publishes a new version -> reconsent_required flips back to True
	upd = api.client.put(
		"/api/v1/admin/settings/consent_versions",
		headers=api.auth(admin["token"]),
		json={"value": {"parent_guardian_terms": "2026-12-01", "privacy_policy": "2026-12-01"}},
	)
	assert upd.status_code == 200, upd.text

	status3 = api.get(f"/settings/families/{ctx['family']['id']}/consent-status", ctx["parent"]["token"]).json()
	assert status3["reconsent_required"] is True
	assert status3["is_draft"] is False
	assert set(status3["missing_or_outdated"]) == {"parent_guardian_terms", "privacy_policy"}


def test_consent_withdrawal_and_reconsent_end_to_end(api):
	parent = api.register_parent()
	ctx = {"parent": parent, "family": api.create_family(parent["token"])}
	other = api.family_with_child()
	family_id = ctx["family"]["id"]
	token = ctx["parent"]["token"]
	base = f"/settings/families/{family_id}"

	rec = api.post(
		f"{base}/consents",
		token,
		{"consent_type": "parent_guardian_terms", "document_version": "2026-10-draft", "accepted": True},
	)
	assert rec.status_code == 201
	consent = rec.json()
	assert consent["revoked_at"] is None
	assert api.get(f"{base}/consent-status", token).json()["reconsent_required"] is False

	# Another family's parent and a child cannot withdraw this parent's consent.
	ctx["child"] = api.create_child(token, family_id, consent=False)
	assert api.post(f"/settings/consents/{consent['id']}/revoke", other["parent"]["token"], {}).status_code == 404
	assert api.post(f"/settings/consents/{consent['id']}/revoke", ctx["child"]["token"], {}).status_code == 403

	revoked = api.post(f"/settings/consents/{consent['id']}/revoke", token, {})
	assert revoked.status_code == 200
	first_revoked_at = revoked.json()["revoked_at"]
	assert first_revoked_at is not None
	# Withdrawing again is a no-op that keeps the original time.
	again = api.post(f"/settings/consents/{consent['id']}/revoke", token, {})
	assert again.status_code == 200 and again.json()["revoked_at"] == first_revoked_at

	# The record is kept (audit trail) but no longer counts.
	rows = api.get(f"{base}/consents", token).json()
	assert [r["id"] for r in rows] == [consent["id"]] and rows[0]["revoked_at"] == first_revoked_at
	status = api.get(f"{base}/consent-status", token).json()
	assert status["reconsent_required"] is True
	assert status["missing_or_outdated"] == ["parent_guardian_terms"]

	# Accepting again restores it.
	assert api.post(
		f"{base}/consents",
		token,
		{"consent_type": "parent_guardian_terms", "document_version": "2026-10-draft", "accepted": True},
	).status_code == 201
	assert api.get(f"{base}/consent-status", token).json()["reconsent_required"] is False


def test_public_delete_expired_replayed_max_attempts_and_cross_account(api, monkeypatch):
	from datetime import datetime, timedelta, timezone

	monkeypatch.setattr(mailer, "email_configured", lambda: True)
	sent: list[tuple[str, str]] = []
	monkeypatch.setattr(mailer, "send_account_deletion_code", lambda email, otp, minutes: sent.append((email, otp)))

	p1 = api.family_with_child()
	p2 = api.family_with_child()

	# Issue OTP for p1
	api.post("/auth/account/delete-request", json={"email": p1["parent"]["email"]})
	otp1 = sent[0][1]

	# Cross-account misuse: p1's OTP cannot delete p2
	cross = api.post(
		"/auth/account/delete-confirm",
		json={"email": p2["parent"]["email"], "otp": otp1, "confirm": True},
	)
	assert cross.status_code == 400

	# Max attempts: 5 wrong OTPs burn the challenge, 6th with correct OTP still fails
	for _ in range(account_deletion_service.DELETE_OTP_MAX_ATTEMPTS):
		bad = api.post(
			"/auth/account/delete-confirm",
			json={"email": p1["parent"]["email"], "otp": "999999", "confirm": True},
		)
		assert bad.status_code == 400
	burned = api.post(
		"/auth/account/delete-confirm",
		json={"email": p1["parent"]["email"], "otp": otp1, "confirm": True},
	)
	assert burned.status_code == 400

	# Expired OTP fails even if unconsumed
	Challenge = get_model("AuthOtpChallenge")
	api.session.query(Challenge).filter(Challenge.user_id == UUID(p1["parent"]["id"])).delete(synchronize_session=False)
	api.session.flush()
	sent.clear()
	api.post("/auth/account/delete-request", json={"email": p1["parent"]["email"]})
	otp_new = sent[0][1]
	row = api.session.query(Challenge).filter(
		Challenge.user_id == UUID(p1["parent"]["id"]),
		Challenge.consumed_at.is_(None),
	).one()
	row.expires_at = datetime.now(timezone.utc) - timedelta(minutes=1)
	api.session.flush()
	expired = api.post(
		"/auth/account/delete-confirm",
		json={"email": p1["parent"]["email"], "otp": otp_new, "confirm": True},
	)
	assert expired.status_code == 400

	# Valid OTP succeeds once, then replay fails
	row.expires_at = datetime.now(timezone.utc) + timedelta(minutes=10)
	api.session.flush()
	ok = api.post(
		"/auth/account/delete-confirm",
		json={"email": p1["parent"]["email"], "otp": otp_new, "confirm": True},
	)
	assert ok.status_code == 204
	replay = api.post(
		"/auth/account/delete-confirm",
		json={"email": p1["parent"]["email"], "otp": otp_new, "confirm": True},
	)
	assert replay.status_code == 400

	# Storage retry job idempotency: re-running process_pending_deletion_jobs is a no-op
	res = account_deletion_service.process_pending_deletion_jobs(api.session)
	assert res["completed"] == 0 and res["failed"] == 0


def test_public_delete_rate_limiting_and_consent_status_isolation(api, monkeypatch):
	from app.core import config as cfg

	monkeypatch.setattr(mailer, "email_configured", lambda: True)
	monkeypatch.setattr(mailer, "send_account_deletion_code", lambda email, otp, minutes: None)
	monkeypatch.setattr(cfg.settings, "login_code_request_rate_limit", 2)

	email = f"ratelimit-{UUID(int=1)}@example.com"
	assert api.post("/auth/account/delete-request", json={"email": email}).status_code == 202
	assert api.post("/auth/account/delete-request", json={"email": email}).status_code == 202
	limited = api.post("/auth/account/delete-request", json={"email": email})
	assert limited.status_code == 429

	# Consent-status authorization & cross-family isolation
	ctx1 = api.family_with_child()
	ctx2 = api.family_with_child()
	child_session = api.post(f"/auth/children/{ctx1['child']['id']}/session", ctx1["parent"]["token"]).json()

	assert api.get(f"/settings/families/{ctx1['family']['id']}/consent-status", ctx2["parent"]["token"]).status_code == 404
	assert api.get(f"/settings/families/{ctx1['family']['id']}/consent-status", child_session["access_token"]).status_code == 403
