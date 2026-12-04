"""Every child field is required when a child is added or edited (Create Child / Update Child APIs).

Isolated PostgreSQL test database only (``TEST_DATABASE_URL``; skipped without it, see ``tests/conftest.py``).
"""

from datetime import date, timedelta
from uuid import uuid4

import pytest

from app.db.base import get_model
from tests.harness import PASSWORD, default_child_birth_date


def _family(api):
	parent = api.register_parent()
	family = api.create_family(parent["token"])
	assert api.accept_consent(parent["token"], family["id"]).status_code in (200, 201)
	return parent["token"], family["id"]


def _payload(**overrides):
	body = {
		"display_name": "Aarav",
		"username": f"kid-{uuid4().hex[:10]}",
		"password": PASSWORD,
		"date_of_birth": default_child_birth_date(),
		"preferred_language": "gu",
	}
	body.update(overrides)
	return {key: value for key, value in body.items() if value is not ...}


def _error_fields(response) -> set[str]:
	assert response.status_code == 422, response.text
	error = response.json()["error"]
	assert error["code"] == "validation_error"
	return {detail["location"][-1] for detail in error["details"]}


def _child_path(ctx) -> str:
	return f"/families/{ctx['family']['id']}/children/{ctx['child']['id']}"


# --- Create Child ---------------------------------------------------------------------------------


def test_add_child_with_every_field_succeeds(api):
	token, family_id = _family(api)
	dob = default_child_birth_date(6)
	response = api.post(f"/families/{family_id}/children", token, _payload(display_name="  Aarav  ", date_of_birth=dob))
	assert response.status_code == 201, response.text
	body = response.json()
	assert body["display_name"] == "Aarav"
	assert body["date_of_birth"] == dob


def test_add_child_without_date_of_birth_fails(api):
	token, family_id = _family(api)
	response = api.post(f"/families/{family_id}/children", token, _payload(date_of_birth=...))
	assert _error_fields(response) == {"date_of_birth"}


@pytest.mark.parametrize(
	("field", "value"),
	[
		("display_name", ...),
		("display_name", ""),
		("display_name", "   "),
		("username", ...),
		("username", ""),
		("username", "   "),
		("password", ...),
		("password", ""),
		("password", " " * 12),
		("preferred_language", ...),
		("preferred_language", ""),
		("preferred_language", "fr"),
		("preferred_language", "   "),
		("preferred_language", None),
		("date_of_birth", None),
		("date_of_birth", ""),
	],
)
def test_add_child_with_a_missing_or_empty_field_fails(api, field, value):
	token, family_id = _family(api)
	response = api.post(f"/families/{family_id}/children", token, _payload(**{field: value}))
	assert _error_fields(response) == {field}
	ChildProfile = get_model("ChildProfile")
	assert api.session.query(ChildProfile).filter(ChildProfile.family_id == family_id).count() == 0


@pytest.mark.parametrize(
	"dob",
	[
		"not-a-date",
		"2020-13-40",
		"04/05/2019",
		(date.today() + timedelta(days=1)).isoformat(),
		date.today().isoformat(),
		(date.today() - timedelta(days=18 * 366)).isoformat(),
	],
)
def test_add_child_with_an_invalid_date_of_birth_fails(api, dob):
	token, family_id = _family(api)
	response = api.post(f"/families/{family_id}/children", token, _payload(date_of_birth=dob))
	assert _error_fields(response) == {"date_of_birth"}


@pytest.mark.parametrize(
	("field", "value"),
	[
		("display_name", 123),
		("display_name", ["Aarav"]),
		("display_name", "x" * 101),
		("username", 42),
		("password", {"plain": "text"}),
		("date_of_birth", 20190504),
		("date_of_birth", "2019-05-04T10:00:00"),
		("preferred_language", ["en"]),
	],
)
def test_add_child_with_a_wrong_type_or_shape_fails(api, field, value):
	token, family_id = _family(api)
	response = api.post(f"/families/{family_id}/children", token, _payload(**{field: value}))
	assert _error_fields(response) == {field}


@pytest.mark.parametrize("raw", ["not json", "[]", "null", '"text"', '{"display_name": '])
def test_malformed_create_and_update_bodies_are_rejected(api, raw):
	ctx = api.family_with_child()
	headers = {**api.auth(ctx["parent"]["token"]), "Content-Type": "application/json"}
	family_id = ctx["family"]["id"]
	created = api.client.post(f"/api/v1/families/{family_id}/children", headers=headers, content=raw)
	assert created.status_code == 422, created.text
	updated = api.client.patch(f"/api/v1{_child_path(ctx)}", headers=headers, content=raw)
	assert updated.status_code == 422, updated.text
	ChildProfile = get_model("ChildProfile")
	assert api.session.query(ChildProfile).filter(ChildProfile.family_id == family_id).count() == 1


def test_every_missing_field_is_reported_at_once(api):
	token, family_id = _family(api)
	response = api.post(f"/families/{family_id}/children", token, {})
	assert _error_fields(response) == {"display_name", "username", "password", "date_of_birth", "preferred_language"}


# --- Update Child ---------------------------------------------------------------------------------


def test_edit_child_with_all_valid_fields_succeeds(api):
	ctx = api.family_with_child()
	dob = default_child_birth_date(10)
	response = api.patch(_child_path(ctx), ctx["parent"]["token"], {"display_name": " Asha ", "date_of_birth": dob})
	assert response.status_code == 200, response.text
	assert response.json()["display_name"] == "Asha"
	assert response.json()["date_of_birth"] == dob


@pytest.mark.parametrize("dob", [None, "", "not-a-date", (date.today() + timedelta(days=3)).isoformat()])
def test_edit_child_clearing_or_breaking_date_of_birth_fails(api, dob):
	ctx = api.family_with_child()
	before = ctx["child"]["date_of_birth"]
	response = api.patch(_child_path(ctx), ctx["parent"]["token"], {"display_name": "Aarav", "date_of_birth": dob})
	assert _error_fields(response) == {"date_of_birth"}
	children = api.get(f"/families/{ctx['family']['id']}/children", ctx["parent"]["token"]).json()
	assert children[0]["date_of_birth"] == before


@pytest.mark.parametrize("name", [None, "", "    ", "\t\n", 7])
def test_edit_child_clearing_the_name_fails(api, name):
	ctx = api.family_with_child("Aarav")
	response = api.patch(_child_path(ctx), ctx["parent"]["token"], {"display_name": name})
	assert _error_fields(response) == {"display_name"}
	children = api.get(f"/families/{ctx['family']['id']}/children", ctx["parent"]["token"]).json()
	assert children[0]["display_name"] == "Aarav"


def test_edit_child_with_a_null_status_fails(api):
	ctx = api.family_with_child()
	assert _error_fields(api.patch(_child_path(ctx), ctx["parent"]["token"], {"is_active": None})) == {"is_active"}


# --- Existing records created before the rule -----------------------------------------------------


def _make_legacy(api, ctx) -> None:
	ChildProfile = get_model("ChildProfile")
	api.session.query(ChildProfile).filter(ChildProfile.id == ctx["child"]["id"]).update({ChildProfile.date_of_birth: None})
	api.session.commit()


def test_legacy_child_without_birth_date_must_be_completed_before_saving(api):
	ctx = api.family_with_child("Aarav")
	_make_legacy(api, ctx)
	token = ctx["parent"]["token"]

	# Still listed and readable: nothing about the existing record breaks.
	children = api.get(f"/families/{ctx['family']['id']}/children", token).json()
	assert children[0]["date_of_birth"] is None

	# Saving details without completing the birth date is refused.
	assert _error_fields(api.patch(_child_path(ctx), token, {"display_name": "Aarav S"})) == {"date_of_birth"}

	# Completing it saves.
	dob = default_child_birth_date(7)
	response = api.patch(_child_path(ctx), token, {"display_name": "Aarav S", "date_of_birth": dob})
	assert response.status_code == 200, response.text
	assert response.json()["date_of_birth"] == dob


def test_legacy_child_without_birth_date_can_still_be_paused_and_resumed(api):
	ctx = api.family_with_child()
	_make_legacy(api, ctx)
	token = ctx["parent"]["token"]
	assert api.patch(_child_path(ctx), token, {"is_active": False}).status_code == 200
	assert api.patch(_child_path(ctx), token, {"is_active": True}).status_code == 200


def test_audit_script_finds_incomplete_profiles_without_changing_them(api):
	from scripts.audit_child_required_fields import find_incomplete

	complete = api.family_with_child("Complete")
	legacy = api.family_with_child("Legacy")
	_make_legacy(api, legacy)
	found = find_incomplete(api.session.connection())
	missing_dob = {str(row.id) for row in found["missing date_of_birth"]}
	assert legacy["child"]["id"] in missing_dob
	assert complete["child"]["id"] not in missing_dob
	# Read only: the legacy record is untouched and still listed.
	children = api.get(f"/families/{legacy['family']['id']}/children", legacy["parent"]["token"]).json()
	assert children[0]["date_of_birth"] is None
