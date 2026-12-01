"""B-18: mission video time expires at the end of the family-local day it was granted on.

Runs on the in-memory SQLite video world (``tests/video_world.py``) with its frozen clock, through the real
grant, allowance, consumption, progress and play-ticket code. The family time zone is the only zone the server
uses (``family_settings.mission_settings["timezone"]``); a device's zone is never sent to or read by it.
"""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
from types import SimpleNamespace
from uuid import uuid4
from zoneinfo import ZoneInfo

import pytest

import app.services.charging_path as charging_path
import app.services.play_ticket_service as tickets
import app.services.video_access_service as access
from app.core.config import settings
from app.core.exceptions import APIError
from app.services.play_ticket_service import SqlPlayTicketRepository
from app.services.video_entitlement_service import (
	FREE_DAILY_ALLOWANCE_SECONDS,
	MISSION_REWARD_ALLOWANCE_SECONDS,
	consume_video_allowance,
	end_of_local_day_utc_naive,
	entitlement_expiry_for_playback,
	get_child_video_allowance_today,
	grant_mission_video_entitlement,
	mission_grant_expiry,
	mission_grant_is_spendable,
)
from app.utils import utc_naive
from tests.video_world import (  # noqa: F401 - db is a fixture
	MODELS,
	ChildVideoDailyUsage,
	FamilySetting,
	VideoAccessEntitlement,
	VideoPlayTicket,
	_clock,
	db,
	make_child,
	report,
)

UTC = timezone.utc
KOLKATA = ZoneInfo("Asia/Kolkata")
NEW_YORK = ZoneInfo("America/New_York")
DEVICE = "device-expiry-1111"


def at(*parts) -> datetime:
	"""A UTC instant; also moves the world's frozen clock there."""
	moment = datetime(*parts, tzinfo=UTC)
	_clock.current = moment
	return moment


def approve(db, child, moment):
	"""A parent approves a standard mission at ``moment`` (the real grant path)."""
	task = SimpleNamespace(id=uuid4(), family_id=child.family_id, is_custom=False, repeat_rule=None)
	submission = SimpleNamespace(id=uuid4(), submitted_at=utc_naive(moment))
	entitlement = grant_mission_video_entitlement(db, child, task, submission, now_utc=moment)
	db.commit()
	assert entitlement is not None
	return entitlement


def allowance(db, child, moment):
	return get_child_video_allowance_today(db, child.id, child.family_id, now_utc=moment)


def legacy_grant(db, child, granted_at, *, seconds=900, consumed=0):
	"""A grant made while expiry was disabled: ``expires_at`` is NULL."""
	row = VideoAccessEntitlement(
		child_id=child.id, source_type="mission_reward", submission_id=uuid4(), granted_seconds=seconds,
		consumed_seconds=consumed, granted_at=granted_at, valid_from=granted_at, expires_at=None, status="active",
	)
	db.add(row)
	db.commit()
	return row


def reload(db, row):
	db.expire_all()
	return db.get(VideoAccessEntitlement, row.id)


# --------------------------------------------------------------------------- midnight boundaries


def test_grant_shortly_before_midnight_expires_at_that_midnight(db):
	start = at(2026, 11, 30, 18, 25)  # 23:55 IST on 30 Nov
	child, _ = make_child(db, free_left=0)
	grant = approve(db, child, start)

	assert grant.expires_at == datetime(2026, 11, 30, 18, 30)  # 00:00 IST on 1 Dec
	assert allowance(db, child, at(2026, 11, 30, 18, 29, 59))["mission_remaining_seconds"] == MISSION_REWARD_ALLOWANCE_SECONDS
	assert allowance(db, child, at(2026, 11, 30, 18, 30, 1))["mission_remaining_seconds"] == 0


def test_grant_shortly_after_midnight_lasts_the_whole_new_day(db):
	start = at(2026, 11, 30, 18, 35)  # 00:05 IST on 1 Dec
	child, _ = make_child(db)
	grant = approve(db, child, start)

	assert grant.expires_at == datetime(2026, 12, 1, 18, 30)  # 00:00 IST on 2 Dec
	assert allowance(db, child, at(2026, 12, 1, 18, 29, 59))["mission_remaining_seconds"] == MISSION_REWARD_ALLOWANCE_SECONDS
	assert allowance(db, child, at(2026, 12, 1, 18, 30, 1))["mission_remaining_seconds"] == 0


def test_expiry_is_exclusive_exactly_at_midnight(db):
	at(2026, 11, 30, 10, 0)
	child, _ = make_child(db, free_left=0)
	grant = approve(db, child, at(2026, 11, 30, 10, 0))
	midnight = datetime(2026, 11, 30, 18, 30)

	assert mission_grant_is_spendable(grant, KOLKATA, midnight - timedelta(seconds=1)) is True
	assert mission_grant_is_spendable(grant, KOLKATA, midnight) is False
	assert allowance(db, child, at(2026, 11, 30, 18, 30))["mission_remaining_seconds"] == 0


# --------------------------------------------------------------------------- time zones and DST


@pytest.mark.parametrize(
	("zone", "expected_expiry"),
	[
		("Asia/Kolkata", datetime(2026, 11, 30, 18, 30)),  # 11:30 IST -> ends 00:00 IST 1 Dec
		("America/New_York", datetime(2026, 12, 1, 5, 0)),  # 01:00 EST 30 Nov -> ends 00:00 EST 1 Dec
		("UTC", datetime(2026, 12, 1, 0, 0)),
	],
)
def test_the_same_instant_expires_at_each_familys_own_midnight(db, zone, expected_expiry):
	moment = at(2026, 11, 30, 6, 0)
	child, _ = make_child(db, timezone_name=zone)
	assert approve(db, child, moment).expires_at == expected_expiry


def test_a_family_without_a_time_zone_uses_utc(db):
	moment = at(2026, 11, 30, 6, 0)
	child, _ = make_child(db)
	db.query(FamilySetting).filter_by(family_id=child.family_id).one().mission_settings = {}
	db.commit()
	assert approve(db, child, moment).expires_at == datetime(2026, 12, 1, 0, 0)


def test_spring_forward_day_is_23_hours(db):
	# 8 Mar 2026: New York jumps from 02:00 EST to 03:00 EDT.
	assert end_of_local_day_utc_naive(NEW_YORK, datetime(2026, 3, 8, 16, 0)) == datetime(2026, 3, 9, 4, 0)
	start, end = datetime(2026, 3, 8, 5, 0), datetime(2026, 3, 9, 4, 0)  # local midnight to midnight
	assert end - start == timedelta(hours=23)
	moment = at(2026, 3, 8, 16, 0)  # 12:00 EDT
	child, _ = make_child(db, timezone_name="America/New_York")
	assert approve(db, child, moment).expires_at == datetime(2026, 3, 9, 4, 0)


def test_fall_back_day_is_25_hours_and_both_1_30s_share_one_expiry(db):
	# 1 Nov 2026: New York falls back from 02:00 EDT to 01:00 EST, so 01:30 happens twice.
	first_130 = datetime(2026, 11, 1, 5, 30)  # 01:30 EDT
	second_130 = datetime(2026, 11, 1, 6, 30)  # 01:30 EST
	expected = datetime(2026, 11, 2, 5, 0)  # 00:00 EST on 2 Nov
	assert end_of_local_day_utc_naive(NEW_YORK, first_130) == expected
	assert end_of_local_day_utc_naive(NEW_YORK, second_130) == expected
	assert expected - datetime(2026, 11, 1, 4, 0) == timedelta(hours=25)
	moment = at(2026, 11, 1, 4, 30)  # 00:30 EDT
	child, _ = make_child(db, timezone_name="America/New_York")
	assert approve(db, child, moment).expires_at == expected


# --------------------------------------------------------------------------- zone changes cannot extend


def test_changing_the_family_zone_after_the_grant_does_not_extend_it(db):
	moment = at(2026, 11, 30, 6, 0)  # 11:30 IST
	child, _ = make_child(db, free_left=0)
	grant = approve(db, child, moment)
	assert grant.expires_at == datetime(2026, 11, 30, 18, 30)

	# A parent (the only one who can) moves the family to Los Angeles, where 30 Nov ends 18 hours later.
	db.query(FamilySetting).filter_by(family_id=child.family_id).one().mission_settings = {
		"timezone": "America/Los_Angeles"
	}
	db.commit()

	later = at(2026, 11, 30, 20, 0)  # 12:00 in Los Angeles, still 30 Nov there
	assert allowance(db, child, later)["mission_remaining_seconds"] == 0
	assert reload(db, grant).expires_at == datetime(2026, 11, 30, 18, 30)


def test_an_already_expired_grant_is_never_renewed(db):
	at(2026, 11, 30, 10, 0)
	child, _ = make_child(db, free_left=0)
	grant = approve(db, child, at(2026, 11, 30, 10, 0))
	next_day = at(2026, 12, 1, 9, 0)

	assert consume_video_allowance(db, child.id, child.family_id, 60, now_utc=next_day) == 0
	db.commit()
	row = reload(db, grant)
	assert row.consumed_seconds == 0 and row.status == "active" and row.expires_at == datetime(2026, 11, 30, 18, 30)
	assert allowance(db, child, next_day)["mission_remaining_seconds"] == 0


# --------------------------------------------------------------------------- offline / late reports


def test_progress_reported_after_midnight_never_charges_yesterdays_grant(db):
	at(2026, 11, 30, 18, 0)  # 23:30 IST
	child, video = make_child(db, free_left=0)
	grant = approve(db, child, at(2026, 11, 30, 18, 0))

	# The device was offline over midnight; its next report arrives at 00:10 IST.
	at(2026, 11, 30, 18, 40)
	usage = db.query(ChildVideoDailyUsage).filter_by(child_id=child.id).one()
	usage.last_heartbeat_at = datetime(2026, 11, 30, 18, 39, 30)
	db.commit()
	result = report(db, child, video)

	assert result["accepted_seconds"] == 0  # offline time across midnight is not charged to anything
	assert reload(db, grant).consumed_seconds == 0
	# Only the new day's free time is left, not yesterday's unspent mission time.
	today = allowance(db, child, at(2026, 11, 30, 18, 40))
	assert today["mission_remaining_seconds"] == 0
	assert today["remaining_seconds"] == FREE_DAILY_ALLOWANCE_SECONDS


@pytest.fixture
def tickets_on(monkeypatch):
	monkeypatch.setattr(settings, "jwt_secret_key", "expiry-test-secret-that-is-long-enough")
	monkeypatch.setattr(settings, "video_play_tickets_enabled", True)
	monkeypatch.setattr(charging_path, "has_model", lambda name: name in MODELS)


def test_no_play_ticket_from_an_expired_grant(db, tickets_on):
	at(2026, 11, 30, 10, 0)
	child, video = make_child(db, free_left=0)
	approve(db, child, at(2026, 11, 30, 10, 0))
	next_day = at(2026, 12, 1, 10, 0)
	db.add(ChildVideoDailyUsage(child_id=child.id, local_date=next_day.astimezone(KOLKATA).date(),
		free_watched_seconds=FREE_DAILY_ALLOWANCE_SECONDS, is_playing=False))
	db.commit()

	with pytest.raises(APIError) as refused:
		tickets.issue_ticket(db, SqlPlayTicketRepository(db), child, video_id=video.id,
			device_session_id=DEVICE, now_aware=next_day)
	assert refused.value.code == "video_time_exhausted"
	assert db.query(VideoPlayTicket).count() == 0


def test_a_ticket_playing_across_midnight_charges_only_the_seconds_before_it(db, tickets_on):
	at(2026, 11, 30, 10, 0)
	child, video = make_child(db, free_left=0)
	grant = approve(db, child, at(2026, 11, 30, 10, 0))
	repo = SqlPlayTicketRepository(db)
	t0 = at(2026, 11, 30, 18, 29, 40)  # 23:59:40 IST
	issued = tickets.issue_ticket(db, repo, child, video_id=video.id, device_session_id=DEVICE, now_aware=t0)
	tickets.ticket_heartbeat(db, repo, child, ticket_id=issued.ticket_id, token=issued.ticket_token, sequence=0,
		is_playing=True, position_seconds=0, now_aware=t0)

	after = at(2026, 11, 30, 18, 30, 10)  # 00:00:10 IST
	outcome = tickets.ticket_heartbeat(db, repo, child, ticket_id=issued.ticket_id, token=issued.ticket_token,
		sequence=1, is_playing=True, position_seconds=30, now_aware=after)

	assert outcome.state == "expired"
	assert reload(db, grant).consumed_seconds == 20  # 23:59:40 -> 00:00:00 only
	assert allowance(db, child, after)["mission_remaining_seconds"] == 0


# --------------------------------------------------------------------------- legacy grants (expires_at NULL)


def test_legacy_grant_expires_at_the_end_of_its_grant_day_without_being_written(db):
	at(2026, 11, 30, 4, 30)  # 10:00 IST
	child, _ = make_child(db, free_left=0)
	legacy = legacy_grant(db, child, datetime(2026, 11, 30, 4, 30), seconds=900, consumed=100)

	assert allowance(db, child, at(2026, 11, 30, 9, 30))["mission_remaining_seconds"] == 800  # 15:00 IST
	assert consume_video_allowance(db, child.id, child.family_id, 50, now_utc=at(2026, 11, 30, 9, 30)) == 50
	db.commit()

	next_day = at(2026, 11, 30, 18, 30, 1)  # 00:00:01 IST
	assert allowance(db, child, next_day)["mission_remaining_seconds"] == 0
	assert consume_video_allowance(db, child.id, child.family_id, 50, now_utc=next_day) == 0
	db.commit()
	row = reload(db, legacy)
	assert row.expires_at is None and row.status == "active" and row.consumed_seconds == 150


def test_legacy_grant_from_an_earlier_day_is_not_silently_extended(db):
	at(2026, 12, 1, 6, 0)
	child, _ = make_child(db, free_left=0)
	legacy_grant(db, child, datetime(2026, 11, 26, 8, 0))  # granted on a day that has long ended
	assert allowance(db, child, at(2026, 12, 1, 6, 0))["mission_remaining_seconds"] == 0


def test_legacy_grant_without_any_timestamp_fails_closed():
	row = SimpleNamespace(expires_at=None, granted_at=None, valid_from=None, status="active",
		granted_seconds=900, consumed_seconds=0)
	assert mission_grant_expiry(row, KOLKATA) == datetime.min
	assert mission_grant_is_spendable(row, KOLKATA, datetime(2026, 11, 30, 6, 0)) is False


def test_aware_timestamps_from_postgresql_are_read_as_utc():
	row = SimpleNamespace(expires_at=datetime(2026, 11, 30, 18, 30, tzinfo=UTC), granted_at=None, valid_from=None,
		status="active", granted_seconds=900, consumed_seconds=0)
	assert mission_grant_expiry(row, KOLKATA) == datetime(2026, 11, 30, 18, 30)


# --------------------------------------------------------------------------- playback authorisation


def test_playback_authorisation_uses_the_daily_rule_only_for_mission_grants(db):
	at(2026, 11, 30, 4, 30)
	child, _ = make_child(db)
	legacy = legacy_grant(db, child, datetime(2026, 11, 30, 4, 30))
	redemption = SimpleNamespace(source_type="reward_redemption", expires_at=None)

	assert entitlement_expiry_for_playback(db, child.family_id, legacy) == datetime(2026, 11, 30, 18, 30)
	assert access._is_expired(db, child, legacy, datetime(2026, 11, 30, 18, 29)) is False
	assert access._is_expired(db, child, legacy, datetime(2026, 11, 30, 18, 30)) is True
	# A reward-redemption entitlement keeps its own rule: NULL still means no expiry.
	assert entitlement_expiry_for_playback(db, child.family_id, redemption) is None
	assert access._is_expired(db, child, redemption, datetime(2030, 1, 1)) is False


def test_expiring_a_legacy_session_does_not_write_the_legacy_row(db):
	at(2026, 11, 30, 4, 30)
	child, _ = make_child(db)
	legacy = legacy_grant(db, child, datetime(2026, 11, 30, 4, 30))
	access._mark_expired(legacy)
	assert legacy.status == "active"  # derived expiry is never persisted
	stored = SimpleNamespace(expires_at=datetime(2026, 11, 30, 18, 30), status="active")
	access._mark_expired(stored)
	assert stored.status == "expired"


# --------------------------------------------------------------------------- parent / child access


@pytest.fixture
def client_as(db):
	from fastapi.testclient import TestClient

	from app.core.dependencies import get_current_user
	from app.db.session import get_db
	from app.main import app

	holder = SimpleNamespace(user=None)
	app.dependency_overrides[get_current_user] = lambda: holder.user
	app.dependency_overrides[get_db] = lambda: db
	try:
		with TestClient(app) as client:
			yield client, holder
	finally:
		app.dependency_overrides.pop(get_current_user, None)
		app.dependency_overrides.pop(get_db, None)


def test_a_parent_cannot_read_the_child_allowance_endpoint(client_as):
	client, holder = client_as
	holder.user = SimpleNamespace(id=uuid4(), role="parent")
	response = client.get("/api/v1/video-access/allowance")
	assert response.status_code == 403


def test_a_child_cannot_read_the_parent_allowance_endpoints(client_as):
	client, holder = client_as
	holder.user = SimpleNamespace(id=uuid4(), role="child")
	for path in (f"/api/v1/video-access/children/{uuid4()}/allowance", f"/api/v1/video-access/children/{uuid4()}/summary"):
		assert client.get(path).status_code == 403


def test_the_child_endpoint_reports_no_mission_time_after_expiry(db):
	from fastapi.testclient import TestClient

	from app.core.dependencies import require_child
	from app.db.session import get_db
	from app.main import app

	at(2026, 11, 30, 10, 0)
	child, _ = make_child(db, free_left=0)
	approve(db, child, at(2026, 11, 30, 10, 0))
	app.dependency_overrides[require_child] = lambda: child
	app.dependency_overrides[get_db] = lambda: db
	try:
		with TestClient(app) as client:
			before = client.get("/api/v1/video-access/allowance").json()
			at(2026, 11, 30, 18, 31)  # 00:01 IST next day (the endpoint reads the frozen clock)
			after = client.get("/api/v1/video-access/allowance").json()
	finally:
		app.dependency_overrides.pop(require_child, None)
		app.dependency_overrides.pop(get_db, None)
	assert before["mission_remaining_seconds"] == MISSION_REWARD_ALLOWANCE_SECONDS
	assert after["mission_remaining_seconds"] == 0


# --------------------------------------------------------------------------- read-only legacy report


def test_legacy_report_counts_derivations_and_writes_nothing(db, capsys):
	import contextlib

	from app import cli
	from app.services.video_entitlement_service import legacy_expiry_report

	at(2026, 11, 30, 6, 0)
	zoned, _ = make_child(db, timezone_name="Asia/Kolkata", free_left=0)
	unzoned, _ = make_child(db, free_left=0)
	db.query(FamilySetting).filter_by(family_id=unzoned.family_id).one().mission_settings = {}
	db.commit()
	spendable = legacy_grant(db, zoned, datetime(2026, 11, 30, 5, 0), seconds=900, consumed=300)  # today, IST
	legacy_grant(db, unzoned, datetime(2026, 11, 28, 5, 0))  # earlier day, zone unknown -> UTC
	approve(db, zoned, at(2026, 11, 30, 6, 0))  # new grant with a stored expiry: not legacy

	report = legacy_expiry_report(db, at(2026, 11, 30, 6, 0))
	assert report == {
		"legacy_grants": 2,
		"configured_zone": 1,
		"utc_fallback": 1,
		"no_family": 0,
		"no_timestamp": 0,
		"still_spendable_now": 1,
		"unspent_seconds_still_spendable": 600,
	}
	assert reload(db, spendable).expires_at is None  # derived, never written back

	# The operator command runs it inside a database-enforced read-only transaction.
	assert cli._video_expiry_report(lambda: contextlib.nullcontext(db)) == 0
	out = capsys.readouterr().out
	assert "zone not established (UTC used):       1" in out and "Nothing was changed" in out
