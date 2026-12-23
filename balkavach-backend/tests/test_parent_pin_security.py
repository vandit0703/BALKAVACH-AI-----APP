"""Parent PIN hardening: input rules, spraying limits, recovery after a lockout, recovery email delivery.

DB-backed like ``test_api_parent_mode.py``: needs TEST_DATABASE_URL and REDIS_URL, see ``scripts/testenv.py``.
"""

from uuid import uuid4

import pytest

from app.core.config import settings
from app.db.base import get_model
from tests.harness import PASSWORD

PIN = "482913"
NEW_PIN = "306719"


@pytest.fixture
def recovery_mail(monkeypatch):
	monkeypatch.setattr(settings, "password_reset_url", "https://api.test.invalid/reset-password")
	mailbox = []
	monkeypatch.setattr(
		"app.integrations.email.send_parent_pin_reset", lambda email, token: mailbox.append((email, token))
	)
	return mailbox


def _family_with_pin(api):
	data = api.family_with_child()
	assert api.post("/auth/parent-pin", data["parent"]["token"], {"pin": PIN}).status_code == 204
	return data, data["child"]["token"]


def _enter(api, child_token, **credential):
	return api.post("/auth/parent-mode/enter", child_token, credential)


def _pin_login(api, email, pin):
	return api.post("/auth/login/pin", json={"email": email, "pin": pin})


# -- input rules ---------------------------------------------------------------------------

@pytest.mark.parametrize("pin", ["１２３４５６", "१२३४५६", "٤٨٢٩١٣"])
def test_only_ascii_digits_are_accepted_everywhere(api, pin):
	data, child_token = _family_with_pin(api)
	assert api.post("/auth/parent-pin", data["parent"]["token"], {"pin": pin, "current_pin": PIN}).status_code == 422
	assert api.post("/auth/parent-pin", data["parent"]["token"], {"pin": NEW_PIN, "current_pin": pin}).status_code == 422
	assert _pin_login(api, data["parent"]["email"], pin).status_code == 422
	assert _enter(api, child_token, pin=pin).status_code == 422
	assert api.post("/auth/parent-pin/reset", json={"token": "x" * 40, "pin": pin}).status_code == 422


@pytest.mark.parametrize("pin", ["000000", "777777", "123456", "654321", "012345", "890123", "121212", "123123"])
def test_trivially_guessable_pins_are_refused_when_set(api, pin):
	parent = api.register_parent()
	response = api.post("/auth/parent-pin", parent["token"], {"pin": pin})
	assert response.status_code == 422
	assert response.json()["error"]["code"] == "weak_pin"
	assert api.get("/auth/parent-pin", parent["token"]).json() == {"is_set": False}


@pytest.mark.parametrize("pin", ["482913", "306719", "112358", "135790", "100200"])
def test_ordinary_pins_are_accepted(api, pin):
	parent = api.register_parent()
	assert api.post("/auth/parent-pin", parent["token"], {"pin": pin}).status_code == 204


def test_a_weak_pin_does_not_use_up_the_reset_link(api, recovery_mail):
	data, child_token = _family_with_pin(api)
	api.post("/auth/parent-pin/forgot", child_token)
	token = recovery_mail[0][1]
	weak = api.post("/auth/parent-pin/reset", json={"token": token, "pin": "123456"})
	assert (weak.status_code, weak.json()["error"]["code"]) == (422, "weak_pin")
	assert api.post("/auth/parent-pin/reset", json={"token": token, "pin": NEW_PIN}).status_code == 204


def test_an_existing_weak_pin_still_signs_in(api):
	"""The rule applies when a PIN is chosen; nobody with an older PIN is locked out by it."""
	from app.core.security import hash_password

	data, child_token = _family_with_pin(api)
	parent = api.session.get(get_model("User"), data["parent"]["id"])
	parent.parent_pin_hash = hash_password("123456")
	api.session.commit()
	assert _pin_login(api, data["parent"]["email"], "123456").status_code == 200
	assert _enter(api, child_token, pin="123456").status_code == 200


# -- guessing across accounts --------------------------------------------------------------

def test_one_client_cannot_try_a_pin_against_unlimited_accounts(api, monkeypatch):
	monkeypatch.setattr(settings, "parent_pin_ip_rate_limit", 6, raising=False)
	statuses = [_pin_login(api, f"spray-{uuid4().hex}@example.com", PIN).status_code for _ in range(8)]
	assert statuses == [401] * 6 + [429] * 2


# -- recovery after a lockout --------------------------------------------------------------

def test_a_reset_pin_works_at_once_after_a_parent_mode_lockout(api, recovery_mail, monkeypatch):
	monkeypatch.setattr(settings, "parent_mode_max_failures", 3)
	data, child_token = _family_with_pin(api)
	assert [_enter(api, child_token, pin="111222").status_code for _ in range(3)][-1] == 423
	assert _enter(api, child_token, pin=PIN).status_code == 423
	api.post("/auth/parent-pin/forgot", child_token)
	assert api.post("/auth/parent-pin/reset", json={"token": recovery_mail[0][1], "pin": NEW_PIN}).status_code == 204
	assert _enter(api, child_token, pin=PIN).status_code == 403
	assert _enter(api, child_token, pin=NEW_PIN).status_code == 200
	assert _pin_login(api, data["parent"]["email"], NEW_PIN).status_code == 200


def test_a_reset_does_not_unlock_another_family(api, recovery_mail, monkeypatch):
	monkeypatch.setattr(settings, "parent_mode_max_failures", 3)
	_, child_token = _family_with_pin(api)
	_, other_child = _family_with_pin(api)
	for _ in range(3):
		_enter(api, other_child, pin="111222")
	api.post("/auth/parent-pin/forgot", child_token)
	assert api.post("/auth/parent-pin/reset", json={"token": recovery_mail[0][1], "pin": NEW_PIN}).status_code == 204
	assert _enter(api, other_child, pin=PIN).status_code == 423


def test_a_reset_password_works_at_once_after_a_login_lockout(api, monkeypatch):
	monkeypatch.setattr(settings, "parent_mode_max_failures", 3)
	monkeypatch.setattr(settings, "password_reset_url", "https://api.test.invalid/reset-password")
	mailbox = []
	monkeypatch.setattr("app.integrations.email.send_password_reset", lambda email, token: mailbox.append(token))
	parent = api.register_parent()
	wrong = {"email": parent["email"], "password": "not-the-password-0000"}
	assert [api.post("/auth/login", json=wrong).status_code for _ in range(3)][-1] == 423
	api.post("/auth/password/forgot", json={"email": parent["email"]})
	assert api.post("/auth/password/reset", json={"token": mailbox[0], "password": PASSWORD + "-new"}).status_code == 204
	assert api.post("/auth/login", json={"email": parent["email"], "password": PASSWORD + "-new"}).status_code == 200


# -- recovery email delivery ---------------------------------------------------------------

def test_one_failing_mailbox_does_not_stop_the_other_parents_mail(api, monkeypatch):
	monkeypatch.setattr(settings, "password_reset_url", "https://api.test.invalid/reset-password")
	data, child_token = _family_with_pin(api)
	second = api.register_parent()
	api.session.add(
		get_model("FamilyMember")(
			family_id=data["family"]["id"], user_id=second["id"], relationship="parent", is_active=True
		)
	)
	api.session.commit()
	attempted = []

	def _refuse(email, token):
		attempted.append(email)
		raise OSError("mailbox unavailable")

	monkeypatch.setattr("app.integrations.email.send_parent_pin_reset", _refuse)
	assert api.post("/auth/parent-pin/forgot", child_token).status_code == 202
	assert set(attempted) == {data["parent"]["email"], second["email"]}
