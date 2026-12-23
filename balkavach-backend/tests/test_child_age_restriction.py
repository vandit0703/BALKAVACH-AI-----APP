"""New children are 3 to 15 years old; children who already exist outside that range keep working.

Isolated PostgreSQL test database only (``TEST_DATABASE_URL``; skipped without it, see ``tests/conftest.py``).
"""

from datetime import UTC, date, datetime, timedelta
from uuid import uuid4
from zoneinfo import ZoneInfo

import pytest

from app.db.base import get_model
from app.schemas.user import child_birth_date_error
from tests.harness import PASSWORD


def _years_before(day: date, years: int) -> date:
	try:
		return day.replace(year=day.year - years)
	except ValueError:  # 29 February
		return day.replace(year=day.year - years, day=28)


def _today() -> date:
	return datetime.now(UTC).date()  # a family without a time zone lives in UTC


def _aged(years: int) -> str:
	"""A birth date ``years`` years ago, with the birthday 60 days behind us."""
	return _years_before(_today() - timedelta(days=60), years).isoformat()


def _create(api, token, family_id, dob: str):
	return api.post(
		f"/families/{family_id}/children",
		token,
		{
			"display_name": "Aarav",
			"username": f"kid-{uuid4().hex[:10]}",
			"password": PASSWORD,
			"date_of_birth": dob,
			"preferred_language": "en",
		},
	)


def _family(api, timezone_name: str | None = None):
	parent = api.register_parent()
	family = api.create_family(parent["token"])
	assert api.accept_consent(parent["token"], family["id"]).status_code in (200, 201)
	if timezone_name:
		saved = api.patch(
			f"/settings/families/{family['id']}", parent["token"], {"mission_settings": {"timezone": timezone_name}}
		)
		assert saved.status_code == 200, saved.text
	return parent["token"], family["id"]


def _assert_refused(response) -> None:
	assert response.status_code == 422, response.text
	error = response.json()["error"]
	assert error["code"] == "validation_error"
	assert [detail["location"] for detail in error["details"]] == [["body", "date_of_birth"]]


# -- the rule itself -------------------------------------------------------------------------------


@pytest.mark.parametrize(
	("born", "today", "allowed"),
	[
		(date(2024, 12, 24), date(2026, 12, 23), False),  # 1
		(date(2023, 12, 24), date(2026, 12, 23), False),  # turns 3 tomorrow
		(date(2023, 12, 23), date(2026, 12, 23), True),  # turns 3 today
		(date(2010, 12, 24), date(2026, 12, 23), True),  # turns 16 tomorrow
		(date(2010, 12, 23), date(2026, 12, 23), False),  # turns 16 today
		# Born on 29 February: a year older on 1 March when the year has no 29 February.
		(date(2024, 2, 29), date(2027, 2, 28), False),
		(date(2024, 2, 29), date(2027, 3, 1), True),
		(date(2012, 2, 29), date(2028, 2, 28), True),
		(date(2012, 2, 29), date(2028, 2, 29), False),
		(date(2026, 12, 23), date(2026, 12, 23), False),  # born today
		(date(2027, 1, 1), date(2026, 12, 23), False),  # in the future
	],
)
def test_birth_date_rule(born, today, allowed):
	assert (child_birth_date_error(born, today) is None) is allowed


# -- adding a child --------------------------------------------------------------------------------


@pytest.mark.parametrize("age", [2, 16, 17, 18])
def test_adding_a_child_outside_3_to_15_is_refused(api, age):
	token, family_id = _family(api)
	_assert_refused(_create(api, token, family_id, _aged(age)))
	ChildProfile = get_model("ChildProfile")
	assert api.session.query(ChildProfile).filter(ChildProfile.family_id == family_id).count() == 0


@pytest.mark.parametrize("age", [3, 15])
def test_adding_a_child_aged_3_or_15_is_accepted(api, age):
	token, family_id = _family(api)
	response = _create(api, token, family_id, _aged(age))
	assert response.status_code == 201, response.text
	assert response.json()["date_of_birth"] == _aged(age)


def test_the_familys_own_day_decides_a_birthday(api):
	# These two zones are 26 hours apart, so they are never on the same date.
	ahead, behind = "Pacific/Kiritimati", "Etc/GMT+12"
	third_birthday = _years_before(datetime.now(ZoneInfo(ahead)).date(), 3).isoformat()
	token, family_id = _family(api, ahead)
	assert _create(api, token, family_id, third_birthday).status_code == 201
	token, family_id = _family(api, behind)
	_assert_refused(_create(api, token, family_id, third_birthday))


# -- children who already exist outside the range --------------------------------------------------


@pytest.fixture(params=[2, 16, 21])
def legacy(api, request):
	"""A child saved before the rule, whose stored birth date is now outside 3 to 15."""
	ctx = api.family_with_child("Aarav")
	born = date.fromisoformat(_aged(request.param))
	ChildProfile = get_model("ChildProfile")
	api.session.query(ChildProfile).filter(ChildProfile.id == ctx["child"]["id"]).update({ChildProfile.date_of_birth: born})
	api.session.commit()
	return {
		**ctx,
		"born": born.isoformat(),
		"token": ctx["parent"]["token"],
		"path": f"/families/{ctx['family']['id']}/children/{ctx['child']['id']}",
	}


def _saved(api, legacy) -> dict:
	return api.get(f"/families/{legacy['family']['id']}/children", legacy["token"]).json()[0]


def test_existing_child_can_sign_in_and_use_child_mode(api, legacy):
	child = legacy["child"]
	login = api.post("/auth/login", json={"username": child["username"], "password": child["password"]})
	assert login.status_code == 200, login.text
	assert api.get("/auth/me", login.json()["access_token"]).status_code == 200
	assert api.post(f"/auth/children/{child['id']}/session", legacy["token"]).status_code == 200


def test_existing_child_can_be_renamed_without_sending_a_birth_date(api, legacy):
	response = api.patch(legacy["path"], legacy["token"], {"display_name": "Aarav S"})
	assert response.status_code == 200, response.text
	assert response.json()["display_name"] == "Aarav S"
	assert response.json()["date_of_birth"] == legacy["born"]


def test_existing_child_can_be_renamed_with_the_unchanged_birth_date(api, legacy):
	# What the published app sends: the edit form always includes the stored date.
	body = {"display_name": "Aarav S", "date_of_birth": legacy["born"]}
	response = api.patch(legacy["path"], legacy["token"], body)
	assert response.status_code == 200, response.text
	assert response.json()["date_of_birth"] == legacy["born"]


def test_existing_child_can_be_paused_and_resumed(api, legacy):
	assert api.patch(legacy["path"], legacy["token"], {"is_active": False}).status_code == 200
	assert api.patch(legacy["path"], legacy["token"], {"is_active": True}).status_code == 200


@pytest.mark.parametrize("age", [2, 16])
def test_changing_a_birth_date_to_an_invalid_age_is_refused(api, legacy, age):
	other = (date.fromisoformat(_aged(age)) + timedelta(days=1)).isoformat()
	_assert_refused(api.patch(legacy["path"], legacy["token"], {"display_name": "Changed", "date_of_birth": other}))
	saved = _saved(api, legacy)
	assert saved["date_of_birth"] == legacy["born"] and saved["display_name"] == "Aarav"


def test_changing_a_birth_date_to_a_valid_age_is_accepted(api, legacy):
	response = api.patch(legacy["path"], legacy["token"], {"date_of_birth": _aged(9)})
	assert response.status_code == 200, response.text
	assert _saved(api, legacy)["date_of_birth"] == _aged(9)
