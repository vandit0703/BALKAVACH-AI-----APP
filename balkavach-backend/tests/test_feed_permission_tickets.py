"""Play tickets obey the parent feed permission: no ticket for a disabled feed, and a running ticket is
revoked at its next heartbeat once a parent turns the feed off.

Test type: SQLite service tests over ``tests/video_world.py`` (the real ``play_ticket_service`` and repository,
see ``test_play_ticket_service.py``). The parent's choice is a stand-in for
``feed_permission_service.allowed_kinds`` (reading the stored row is covered by
``test_feed_permission_feeds.py`` and ``test_feed_permissions_api.py``). Not PostgreSQL.
"""

from datetime import timedelta

import pytest

from app.core.exceptions import APIError
from app.services import feed_permission_service
from tests.test_play_ticket_service import beat, start, ticket_row
from tests.test_play_ticket_service import tickets_on  # noqa: F401  (fixture)
from tests.video_world import db, make_child  # noqa: F401  (db is a fixture)

pytestmark = pytest.mark.real_feed_permission


@pytest.fixture
def feeds(monkeypatch):
	enabled: set[str] = set()
	monkeypatch.setattr(feed_permission_service, "allowed_kinds", lambda session, child_id: set(enabled))
	return enabled


def test_no_ticket_is_issued_for_a_feed_the_parent_has_not_enabled(db, tickets_on, feeds):
	child, video = make_child(db)  # a 10-minute regular video
	with pytest.raises(APIError) as refused:
		start(db, child, video)
	assert refused.value.status_code == 403
	assert refused.value.code == "video_feed_access_required"


def test_shorts_permission_alone_does_not_issue_a_ticket_for_a_regular_video(db, tickets_on, feeds):
	child, video = make_child(db)
	feeds.add("shorts")
	with pytest.raises(APIError) as refused:
		start(db, child, video)
	assert refused.value.code == "video_feed_access_required"


def test_turning_the_feed_off_revokes_a_running_ticket_at_its_next_heartbeat(db, tickets_on, feeds):
	from tests.test_play_ticket_service import now_utc

	child, video = make_child(db)
	feeds.update({"videos", "shorts"})
	t0 = now_utc()
	repo, issued = start(db, child, video, at=t0)
	beat(db, repo, child, issued, seq=0, at=t0 + timedelta(seconds=3))
	feeds.discard("videos")
	with pytest.raises(APIError) as refused:
		beat(db, repo, child, issued, seq=1, at=t0 + timedelta(seconds=13))
	assert refused.value.status_code == 403
	assert refused.value.code == "ticket_revoked"
	row = ticket_row(db, issued)
	assert row.state == "revoked"
	assert row.end_reason == "feed_access_revoked"
