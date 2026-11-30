"""Account-existence privacy of POST /auth/account/delete-request (web deletion step 1).

The response must be the same for known, unknown and cooldown addresses; the expensive code hash
runs on every path; the email is sent by a background task after the response; and delivery
failures never reach the requester or the logs with the address in them.
"""

from __future__ import annotations

import logging
import smtplib

from app.api.v1 import auth as auth_api
from app.core import security
from app.core.config import settings
from app.integrations import email as mailer

ENDPOINT = "/auth/account/delete-request"
_VOLATILE = {"date", "content-length"}


def _public(res) -> tuple[int, dict, dict]:
	headers = {k.lower(): v for k, v in res.headers.items() if k.lower() not in _VOLATILE}
	return res.status_code, res.json(), headers


# ---------------------------------------------------------------- pure (no database)


def test_background_delivery_failure_is_swallowed_and_logged_without_the_address(monkeypatch, caplog):
	address = "parent.secret@example.com"

	def refuse(email, otp, minutes):
		raise smtplib.SMTPRecipientsRefused({email: (550, b"mailbox unavailable")})

	monkeypatch.setattr(mailer, "send_account_deletion_code", refuse)
	with caplog.at_level(logging.ERROR, logger=auth_api.logger.name):
		auth_api._deliver_deletion_code(address, "123456", 15)  # must not raise
	assert "account_deletion.code_email_failed" in caplog.text
	assert "SMTPRecipientsRefused" in caplog.text
	assert address not in caplog.text
	assert "123456" not in caplog.text


# ---------------------------------------------------------------- database-backed


def _capture(monkeypatch) -> list[tuple[str, str]]:
	sent: list[tuple[str, str]] = []
	monkeypatch.setattr(mailer, "email_configured", lambda: True)
	monkeypatch.setattr(
		mailer, "send_account_deletion_code", lambda email, otp, minutes: sent.append((email, otp))
	)
	return sent


def test_known_and_unknown_addresses_get_identical_responses(api, monkeypatch):
	sent = _capture(monkeypatch)
	ctx = api.family_with_child()

	unknown = api.post(ENDPOINT, json={"email": "nobody-here@example.com"})
	known = api.post(ENDPOINT, json={"email": ctx["parent"]["email"]})
	cooldown = api.post(ENDPOINT, json={"email": ctx["parent"]["email"]})

	assert _public(unknown) == _public(known) == _public(cooldown)
	assert unknown.status_code == 202
	assert unknown.json() == {"message": auth_api.PUBLIC_DELETE_REQUEST_MESSAGE}
	assert [email for email, _ in sent] == [ctx["parent"]["email"]]  # cooldown sends nothing


def test_code_is_hashed_on_every_path(api, monkeypatch):
	_capture(monkeypatch)
	ctx = api.family_with_child()
	calls: list[int] = []
	real_hash = security.hash_password

	def counting_hash(value):
		calls.append(1)
		return real_hash(value)

	monkeypatch.setattr(security, "hash_password", counting_hash)
	for email in ("nobody-here@example.com", ctx["parent"]["email"], ctx["parent"]["email"]):
		before = len(calls)
		assert api.post(ENDPOINT, json={"email": email}).status_code == 202
		assert len(calls) - before == 1, email


def test_existing_account_receives_a_working_code_via_background_delivery(api, monkeypatch):
	sent = _capture(monkeypatch)
	ctx = api.family_with_child()
	scheduled: list[str] = []
	real_deliver = auth_api._deliver_deletion_code

	def deliver(email, otp, minutes):
		scheduled.append(email)
		real_deliver(email, otp, minutes)

	monkeypatch.setattr(auth_api, "_deliver_deletion_code", deliver)
	assert api.post(ENDPOINT, json={"email": ctx["parent"]["email"]}).status_code == 202
	assert scheduled == [ctx["parent"]["email"]]
	otp = sent[0][1]
	ok = api.post(
		"/auth/account/delete-confirm",
		json={"email": ctx["parent"]["email"], "otp": otp, "confirm": True},
	)
	assert ok.status_code == 204


def test_nonexistent_account_schedules_no_delivery(api, monkeypatch):
	_capture(monkeypatch)
	scheduled: list[str] = []
	monkeypatch.setattr(auth_api, "_deliver_deletion_code", lambda *args: scheduled.append(args[0]))
	assert api.post(ENDPOINT, json={"email": "nobody-here@example.com"}).status_code == 202
	assert scheduled == []


def test_email_delivery_failure_does_not_change_the_response(api, monkeypatch, caplog):
	monkeypatch.setattr(mailer, "email_configured", lambda: True)

	def refuse(email, otp, minutes):
		raise smtplib.SMTPServerDisconnected("connection lost")

	monkeypatch.setattr(mailer, "send_account_deletion_code", refuse)
	ctx = api.family_with_child()
	with caplog.at_level(logging.ERROR, logger=auth_api.logger.name):
		known = api.post(ENDPOINT, json={"email": ctx["parent"]["email"]})
	unknown = api.post(ENDPOINT, json={"email": "nobody-here@example.com"})
	assert _public(known) == _public(unknown)
	assert "account_deletion.code_email_failed" in caplog.text
	assert ctx["parent"]["email"] not in caplog.text


def test_rate_limited_requests_look_the_same_for_known_and_unknown(api, monkeypatch):
	_capture(monkeypatch)
	monkeypatch.setattr(settings, "login_code_request_rate_limit", 1)
	monkeypatch.setattr(settings, "login_code_request_ip_rate_limit", 100)
	ctx = api.family_with_child()

	for email in (ctx["parent"]["email"], "nobody-here@example.com"):
		assert api.post(ENDPOINT, json={"email": email}).status_code == 202
	known = api.post(ENDPOINT, json={"email": ctx["parent"]["email"]})
	unknown = api.post(ENDPOINT, json={"email": "nobody-here@example.com"})
	assert known.status_code == unknown.status_code == 429
	assert known.json() == unknown.json()
