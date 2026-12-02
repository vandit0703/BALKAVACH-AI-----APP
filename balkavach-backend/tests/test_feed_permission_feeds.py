"""The parent feed permission gates the video and Shorts feeds and playback, on top of every safety rule.

Test type: in-memory SQLite (``tests/feed_world.py``: the REAL eligibility queries) behind the real FastAPI
routes, with only the child sign-in and the database dependency overridden. The permission row is written
directly here, as a parent's choice would leave it; the parent API, authorization and persistence run on
PostgreSQL in ``test_feed_permissions_api.py``. Not PostgreSQL; says nothing about production data.
"""

from datetime import datetime, timedelta, timezone

import pytest

from app.services.video_entitlement_service import FREE_DAILY_ALLOWANCE_SECONDS
from app.utils import utc_naive
from tests.feed_world import (
	ChildFeedPermission,
	ChildVideoDailyUsage,
	ChildVideoWatchHistory,
	add_video,
	add_youtube,
	feed_db,  # noqa: F401  (fixture)
	make_child,
)

pytestmark = pytest.mark.real_feed_permission


@pytest.fixture
def api(feed_db):
	from fastapi.testclient import TestClient

	from app.core.dependencies import require_child
	from app.db.session import get_db
	from app.main import app

	child = make_child(feed_db)
	app.dependency_overrides[require_child] = lambda: child
	app.dependency_overrides[get_db] = lambda: feed_db
	try:
		yield TestClient(app), child, feed_db
	finally:
		app.dependency_overrides.pop(require_child, None)
		app.dependency_overrides.pop(get_db, None)


def set_feeds(session, child, *, videos: bool, shorts: bool) -> None:
	"""What a parent's choice leaves in ``child_feed_permissions``."""
	now = utc_naive(datetime.now(timezone.utc))
	row = session.get(ChildFeedPermission, child.id)
	if row is None:
		row = ChildFeedPermission(child_id=child.id)
		session.add(row)
	if (row.videos_enabled and not videos) or (row.shorts_enabled and not shorts):
		row.revoked_at = now
	row.videos_enabled = videos
	row.shorts_enabled = shorts
	row.request_status = "approved"
	row.decided_at = now
	row.updated_at = now
	session.commit()


def titles(response) -> list[str]:
	assert response.status_code == 200, response.text
	return [item["title"] for item in response.json()]


def progress(http, video, position=5):
	return http.post(
		f"/api/v1/videos/watch-history/{video.id}/progress", json={"position_seconds": position, "is_playing": True}
	)


def catalogue(session):
	long = add_youtube(session, title="Counting", duration_seconds=240, youtube_id="lllllllllll").video
	short = add_youtube(session, title="Quick", duration_seconds=30, youtube_id="sssssssssss").video
	return long, short


# ---- no permission: nothing listed, nothing playable (fail closed) ---------------------------------------------


def test_a_child_without_a_permission_row_sees_no_videos_or_shorts(api):
	http, child, session = api
	long, short = catalogue(session)
	assert titles(http.get("/api/v1/videos/feed")) == []
	assert titles(http.get("/api/v1/videos/shorts")) == []
	assert titles(http.get(f"/api/v1/videos/{long.id}/next")) == []
	for video, code in ((long, "video_feed_access_required"), (short, "shorts_feed_access_required")):
		refused = progress(http, video)
		assert refused.status_code == 403
		assert refused.json()["error"]["code"] == code


def test_both_feeds_disabled_hides_and_refuses_everything(api):
	http, child, session = api
	long, short = catalogue(session)
	set_feeds(session, child, videos=False, shorts=False)
	assert titles(http.get("/api/v1/videos/feed")) == []
	assert titles(http.get("/api/v1/videos/shorts")) == []
	assert progress(http, long).status_code == 403
	assert progress(http, short).status_code == 403


# ---- each feed independently --------------------------------------------------------------------------------


def test_videos_enabled_with_shorts_disabled(api):
	http, child, session = api
	long, short = catalogue(session)
	set_feeds(session, child, videos=True, shorts=False)
	assert titles(http.get("/api/v1/videos/feed")) == ["Counting"]
	assert titles(http.get("/api/v1/videos/shorts")) == []
	assert progress(http, long).status_code == 200
	refused = progress(http, short)
	assert refused.status_code == 403
	assert refused.json()["error"]["code"] == "shorts_feed_access_required"


def test_shorts_enabled_with_videos_disabled(api):
	http, child, session = api
	long, short = catalogue(session)
	set_feeds(session, child, videos=False, shorts=True)
	assert titles(http.get("/api/v1/videos/feed")) == []
	assert titles(http.get("/api/v1/videos/shorts")) == ["Quick"]
	assert progress(http, short).status_code == 200
	refused = progress(http, long)
	assert refused.status_code == 403
	assert refused.json()["error"]["code"] == "video_feed_access_required"


def test_both_feeds_enabled(api):
	http, child, session = api
	long, short = catalogue(session)
	set_feeds(session, child, videos=True, shorts=True)
	assert titles(http.get("/api/v1/videos/feed")) == ["Counting"]
	assert titles(http.get("/api/v1/videos/shorts")) == ["Quick"]
	assert progress(http, long).status_code == 200
	assert progress(http, short).status_code == 200


def test_up_next_comes_only_from_enabled_feeds(api):
	http, child, session = api
	long, short = catalogue(session)
	add_youtube(session, title="More counting", duration_seconds=300, youtube_id="mmmmmmmmmmm")
	set_feeds(session, child, videos=True, shorts=False)
	assert titles(http.get(f"/api/v1/videos/{long.id}/next")) == ["More counting"]


def test_history_and_continue_watching_drop_items_from_a_disabled_feed(api):
	http, child, session = api
	long, short = catalogue(session)
	now = utc_naive(datetime.now(timezone.utc))
	for video, format_name in ((long, "regular"), (short, "short")):
		session.add(
			ChildVideoWatchHistory(
				child_id=child.id, video_id=video.id, youtube_video_id=video.external_video_id,
				video_format=format_name, started_at=now, last_watched_at=now, last_position_seconds=10,
				completion_percentage=5, is_completed=False,
			)
		)
	session.commit()
	set_feeds(session, child, videos=False, shorts=True)
	assert titles(http.get("/api/v1/videos/watch-history")) == ["Quick"]
	assert titles(http.get("/api/v1/videos/watch-history/continue-watching")) == []
	set_feeds(session, child, videos=True, shorts=True)
	assert titles(http.get("/api/v1/videos/watch-history/continue-watching")) == ["Counting"]


# ---- revocation ---------------------------------------------------------------------------------------------


def test_turning_a_feed_off_stops_playback_that_is_already_running(api):
	http, child, session = api
	long, _ = catalogue(session)
	set_feeds(session, child, videos=True, shorts=True)
	assert progress(http, long, 5).status_code == 200
	set_feeds(session, child, videos=False, shorts=True)
	refused = progress(http, long, 15)
	assert refused.status_code == 403, "the app stops the player on this 403"
	assert refused.json()["error"]["code"] == "video_feed_access_required"
	assert titles(http.get("/api/v1/videos/feed")) == []


def test_a_revoked_feed_stays_off_until_a_parent_turns_it_on_again(api):
	http, child, session = api
	long, _ = catalogue(session)
	set_feeds(session, child, videos=True, shorts=True)
	set_feeds(session, child, videos=False, shorts=False)
	for _ in range(3):  # nothing restores it on its own: not a new day, not more requests to the feed
		assert titles(http.get("/api/v1/videos/feed")) == []
	assert progress(http, long).status_code == 403


# ---- content safety is untouched by the permission ----------------------------------------------------------


@pytest.mark.parametrize("status", ["pending_review", "rejected", "unavailable", "quarantined", "revoked"])
def test_blocked_or_unreviewed_content_stays_hidden_and_unplayable_with_both_feeds_on(api, status):
	http, child, session = api
	set_feeds(session, child, videos=True, shorts=True)
	hidden = add_youtube(session, title="Hidden", status=status, is_published=status == "pending_review").video
	hidden_short = add_youtube(
		session, title="Hidden short", status=status, duration_seconds=30, is_published=status == "pending_review"
	).video
	assert titles(http.get("/api/v1/videos/feed")) == []
	assert titles(http.get("/api/v1/videos/shorts")) == []
	assert progress(http, hidden).status_code == 404
	assert progress(http, hidden_short).status_code == 404


def test_age_rating_language_and_freshness_rules_still_apply_with_both_feeds_on(api):
	http, child, session = api
	set_feeds(session, child, videos=True, shorts=True)
	add_youtube(session, title="Fine", duration_seconds=200)
	teens = add_youtube(session, title="Teens", duration_seconds=200, age_min=13, age_max=15).video
	add_youtube(session, title="Mature", duration_seconds=200, content_rating="mature")
	add_youtube(session, title="Hindi only", duration_seconds=200, language_code="hi")
	add_youtube(session, title="Stale review", duration_seconds=200, verified_hours_ago=300)
	add_youtube(session, title="Not for kids", duration_seconds=30, made_for_kids=False)
	add_video(session, title="Draft", duration_seconds=200, is_published=False)
	assert titles(http.get("/api/v1/videos/feed")) == ["Fine"]
	assert titles(http.get("/api/v1/videos/shorts")) == []
	assert progress(http, teens).status_code == 403


def test_newly_published_eligible_content_plays_without_any_per_video_approval(api):
	http, child, session = api
	set_feeds(session, child, videos=True, shorts=True)
	assert titles(http.get("/api/v1/videos/feed")) == []
	fresh = add_youtube(session, title="Brand new", duration_seconds=200, youtube_id="nnnnnnnnnnn").video
	fresh_short = add_youtube(session, title="New short", duration_seconds=40, youtube_id="ttttttttttt").video
	assert titles(http.get("/api/v1/videos/feed")) == ["Brand new"]
	assert titles(http.get("/api/v1/videos/shorts")) == ["New short"]
	assert progress(http, fresh).status_code == 200
	assert progress(http, fresh_short).status_code == 200


# ---- video time stays a separate rule -----------------------------------------------------------------------


def test_feed_permission_does_not_lift_the_daily_video_time_limit(api):
	from app.services.timezone_service import local_today

	http, child, session = api
	long, short = catalogue(session)
	set_feeds(session, child, videos=True, shorts=True)
	session.add(
		ChildVideoDailyUsage(
			child_id=child.id,
			local_date=local_today(session, child.family_id),
			free_watched_seconds=FREE_DAILY_ALLOWANCE_SECONDS,
			last_heartbeat_at=utc_naive(datetime.now(timezone.utc)) - timedelta(minutes=5),
			is_playing=False,
		)
	)
	session.commit()
	feed = http.get("/api/v1/videos/feed").json()
	assert [item["title"] for item in feed] == ["Counting"]
	assert feed[0]["playback_locked"] is True and feed[0]["youtube_video_id"] is None
	for video in (long, short):
		refused = progress(http, video)
		assert refused.status_code == 403
		assert refused.json()["error"]["code"] == "video_time_exhausted"


def test_feed_permission_reads_and_writes_no_video_time(api):
	"""Turning feeds on or off neither grants nor removes seconds."""
	from app.services.video_entitlement_service import get_child_video_allowance_today

	http, child, session = api
	before = get_child_video_allowance_today(session, child.id, child.family_id)
	set_feeds(session, child, videos=True, shorts=True)
	set_feeds(session, child, videos=False, shorts=False)
	after = get_child_video_allowance_today(session, child.id, child.family_id)
	assert after["remaining_seconds"] == before["remaining_seconds"]
	assert after["total_earned_today_seconds"] == before["total_earned_today_seconds"]
	assert after["daily_cap_seconds"] == before["daily_cap_seconds"]
