"""Tests for trusted-channel publishing safety rules."""

from __future__ import annotations

from types import SimpleNamespace
from uuid import uuid4

import pytest

from app.services import youtube_review_service


def _make_channel(**overrides):
	base = dict(
		id=uuid4(),
		channel_id="UC_TRUSTED_1",
		channel_title="Trusted Kids Science",
		age_min=4,
		age_max=10,
		language_code="en",
		category_id=None,
		rights_status="cleared",
		is_active=True,
	)
	base.update(overrides)
	return SimpleNamespace(**base)


def _make_video(**overrides):
	base = dict(
		id=uuid4(),
		title="Fun Science",
		duration_seconds=120,
		language_code="en",
		category_id=None,
		age_min=4,
		age_max=10,
		content_rating="parent_review_required",
		is_published=False,
		published_at=None,
	)
	base.update(overrides)
	return SimpleNamespace(**base)


def _make_review(**overrides):
	base = dict(
		id=uuid4(),
		youtube_video_id="vid12345678",
		channel_id="UC_TRUSTED_1",
		status="pending_review",
		rights_status="unreviewed",
		made_for_kids=True,
		screening_flags=[],
		publication_source="manual",
		publication_reason=None,
		last_verified_at=None,
	)
	base.update(overrides)
	return SimpleNamespace(**base)


def test_eligible_trusted_channel_video_auto_publishes(monkeypatch):
	monkeypatch.setattr(youtube_review_service, "_move", lambda s, a, r, v, target, details=None: setattr(r, "status", target))
	channel = _make_channel()
	video = _make_video()
	review = _make_review()

	result = youtube_review_service._force_publish_for_trusted_channel(None, uuid4(), review, video, channel)
	assert result == "automatically_published"
	assert review.status == "approved"
	assert video.is_published is True
	assert review.made_for_kids is True


@pytest.mark.parametrize(
	"flag",
	[
		"language_unknown",
		"no_thumbnail",
		"duration_unknown",
		"missing_title",
		"keyword:scary",
	],
)
def test_missing_descriptive_metadata_and_keywords_do_not_block_and_flags_are_preserved(monkeypatch, flag):
	monkeypatch.setattr(youtube_review_service, "_move", lambda s, a, r, v, target, details=None: setattr(r, "status", target))
	channel = _make_channel()
	video = _make_video()
	review = _make_review(screening_flags=[flag], made_for_kids=True)

	result = youtube_review_service._force_publish_for_trusted_channel(None, uuid4(), review, video, channel)
	assert result == "automatically_published"
	assert review.status == "approved"
	assert video.is_published is True
	# Flags and made_for_kids must NEVER be erased or overwritten
	assert review.screening_flags == [flag]
	assert review.made_for_kids is True


@pytest.mark.parametrize(
	"review_overrides",
	[
		{"status": "rejected"},
		{"status": "revoked"},
		{"status": "unavailable"},
		{"status": "quarantined"},
		{"rights_status": "not_cleared"},
		{"made_for_kids": False},
		{"made_for_kids": None},
		{"screening_flags": ["age_restricted"]},
		{"screening_flags": ["not_made_for_kids"]},
		{"screening_flags": ["made_for_kids_unknown"]},
		{"screening_flags": ["live_content"]},
		{"screening_flags": ["live_status_unknown"]},
		{"screening_flags": ["not_returned"]},
		{"screening_flags": ["not_public"]},
		{"screening_flags": ["not_embeddable"]},
		{"screening_flags": ["privacy_status_unknown"]},
		{"screening_flags": ["embeddable_unknown"]},
		{"screening_flags": ["upload_status_unknown"]},
		{"screening_flags": ["not_processed"]},
		{"screening_flags": ["region_blocked"]},
	],
)
def test_blocking_conditions_prevent_trusted_channel_publishing(monkeypatch, review_overrides):
	monkeypatch.setattr(youtube_review_service, "_move", lambda s, a, r, v, target, details=None: setattr(r, "status", target))
	channel = _make_channel()
	video = _make_video(is_published=False)
	review = _make_review(**review_overrides)
	initial_status = review.status
	initial_mfk = review.made_for_kids
	initial_flags = list(review.screening_flags)

	result = youtube_review_service._force_publish_for_trusted_channel(None, uuid4(), review, video, channel)
	assert result != "automatically_published"
	assert video.is_published is False
	assert review.status == initial_status
	assert review.made_for_kids is initial_mfk
	assert review.screening_flags == initial_flags


def test_retrust_publishes_eligible_approved_but_unpublished_video(monkeypatch):
	monkeypatch.setattr(youtube_review_service, "_move", lambda s, a, r, v, target, details=None: setattr(r, "status", target))
	channel = _make_channel()
	video = _make_video(is_published=False)
	review = _make_review(status="approved", made_for_kids=True, screening_flags=[])

	result = youtube_review_service._force_publish_for_trusted_channel(None, uuid4(), review, video, channel)
	assert result == "automatically_published"
	assert video.is_published is True


def test_non_trusted_channel_moderation_unchanged(monkeypatch):
	video = _make_video(duration_seconds=120)
	review = _make_review(status="pending_review", rights_status="cleared", made_for_kids=True, screening_flags=["language_unknown"])
	# With default False, non-trusted auto-publish is disabled first.
	blocker = youtube_review_service.auto_approval_blocker(review, video, trusted_channel=None)
	assert blocker is not None
	assert blocker[0] == "non_trusted_auto_publish_disabled"
	# When explicitly enabled, screening flags still block publication.
	monkeypatch.setattr(youtube_review_service.settings, "youtube_auto_publish_non_trusted", True)
	blocker = youtube_review_service.auto_approval_blocker(review, video, trusted_channel=None)
	assert blocker is not None
	assert blocker[0] == "screening_flags"


def test_http_trust_channel_and_human_rejection_not_overridden(api, monkeypatch):
	ctx = api.family_with_child()
	api.patch(f"/families/{ctx['family']['id']}/children/{ctx['child']['id']}", ctx["parent"]["token"], {"date_of_birth": "2018-01-01"})
	admin = api.make_admin()

	def fake_item(video_id: str, made_for_kids: bool = True):
		return {
			"id": video_id,
			"snippet": {
				"title": f"Title {video_id}",
				"channelId": "UC1111111111111111111112",
				"channelTitle": "Safe Channel",
				"liveBroadcastContent": "none",
				"defaultLanguage": "en",
				"thumbnails": {"high": {"url": "https://i.ytimg.com/vi/abc/hqdefault.jpg"}},
			},
			"contentDetails": {"duration": "PT2M0S"},
			"status": {"privacyStatus": "public", "embeddable": True, "uploadStatus": "processed", "madeForKids": made_for_kids},
		}

	monkeypatch.setattr("app.services.youtube_review_service.settings.youtube_api_key", "test-key")
	monkeypatch.setattr(
		"app.integrations.youtube.YouTubeClient.videos",
		lambda self, ids, use_cache=True: {vid: fake_item(vid, made_for_kids=True) for vid in ids},
	)
	r1 = api.post("/admin/videos/youtube/import", admin["token"], {"url": "https://www.youtube.com/watch?v=safeVid0001"})
	r2 = api.post("/admin/videos/youtube/import", admin["token"], {"url": "https://www.youtube.com/watch?v=safeVid0002"})
	assert r1.status_code == 201 and r2.status_code == 201, (r1.text, r2.text)
	rev1_id = r1.json()["id"]
	rev2_id = r2.json()["id"]

	# Human explicitly rejects video 1
	rej = api.post(f"/admin/videos/youtube/reviews/{rev1_id}/reject", admin["token"], {"notes": "Off-topic"})
	assert rej.status_code == 200, rej.text

	# Admin trusts the channel -> video 2 auto-publishes, video 1 stays rejected!
	trust = api.post(
		"/admin/videos/youtube/channels/trust",
		admin["token"],
		{
			"channel_id": "UC1111111111111111111112",
			"channel_title": "Safe Channel",
			"age_min": 3,
			"age_max": 15,
			"language_code": "en",
			"rights_status": "cleared",
		},
	)
	assert trust.status_code in (200, 201), trust.text

	reviews = {r["id"]: r for r in api.get("/admin/videos/youtube/reviews", admin["token"]).json()}
	rev1 = reviews[rev1_id]
	rev2 = reviews[rev2_id]
	assert rev1["status"] == "rejected"
	assert rev1["is_published"] is False
	assert rev2["status"] == "approved"
	assert rev2["is_published"] is True

	# Child feed includes video 2 and excludes video 1
	child_session = api.post(f"/auth/children/{ctx['child']['id']}/session", ctx["parent"]["token"]).json()
	feed_res = api.get("/videos/feed", child_session["access_token"])
	assert feed_res.status_code == 200, feed_res.text
	feed = feed_res.json()
	feed_ids = {v["id"] for v in feed}
	assert rev2["video_id"] in feed_ids
	assert rev1["video_id"] not in feed_ids


@pytest.mark.parametrize("human_status", ["rejected", "revoked"])
def test_refresh_trusted_candidate_never_overrides_human_decision(monkeypatch, human_status):
	monkeypatch.setattr(youtube_review_service, "_move", lambda s, a, r, v, target, details=None: setattr(r, "status", target))
	channel = _make_channel(channel_id="UC1111111111111111111112")
	video = _make_video(is_published=False)
	review = _make_review(channel_id="UC1111111111111111111112", status=human_status, made_for_kids=True)
	actor = SimpleNamespace(id=uuid4())
	item = {
		"id": "vid12345678",
		"snippet": {
			"title": "Updated Title",
			"channelId": "UC1111111111111111111112",
			"liveBroadcastContent": "none",
			"defaultLanguage": "en",
			"thumbnails": {"high": {"url": "https://i.ytimg.com/vi/abc/hqdefault.jpg"}},
		},
		"contentDetails": {"duration": "PT2M0S"},
		"status": {"privacyStatus": "public", "embeddable": True, "uploadStatus": "processed", "madeForKids": True},
	}

	result = youtube_review_service._refresh_trusted_candidate(None, actor, review, video, item, channel)
	assert result == human_status
	assert review.status == human_status
	assert video.is_published is False
