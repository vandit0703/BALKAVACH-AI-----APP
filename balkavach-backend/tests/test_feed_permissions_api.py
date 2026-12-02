"""Parent feed permission over the real API on PostgreSQL: request, approval, persistence, toggles,
revocation, authorization and sibling isolation.

Test type: PostgreSQL integration (``api`` fixture, rolled-back transaction), migration 0033 applied to the
test database. The schema under it is the reconstructed baseline, not production.
"""

from datetime import timedelta

import pytest
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

from app.db.base import get_model, has_model
from app.services import feed_permission_service

pytestmark = pytest.mark.real_feed_permission

NOTIFICATION = "child_feed_access_requested"


@pytest.fixture(autouse=True)
def _migrated(isolated_test_engine):
	if not has_model("ChildFeedPermission"):
		pytest.skip("Migration 0033 is not applied to the test database")


def me(api, child):
	response = api.get("/feed-permission/me", child["token"])
	assert response.status_code == 200, response.text
	return response.json()


def ask(api, child):
	return api.post("/feed-permission/me/request", child["token"])


def parent_path(family, child):
	return f"/feed-permission/families/{family['family']['id']}/children/{child['id']}"


def put(api, token, path, *, videos: bool, shorts: bool):
	return api.client.put(
		f"/api/v1{path}", headers=api.auth(token), json={"videos_enabled": videos, "shorts_enabled": shorts}
	)


def decide(api, token, path, action):
	return api.post(f"{path}/decision", token, {"action": action})


def notifications_for(api, user_id) -> int:
	Notification = get_model("Notification")
	return (
		api.session.query(Notification)
		.filter(Notification.recipient_user_id == user_id, Notification.notification_type == NOTIFICATION)
		.count()
	)


def later(monkeypatch, delta: timedelta):
	real_now = feed_permission_service._now()
	monkeypatch.setattr(feed_permission_service, "_now", lambda: real_now + delta)


# ---- first request ------------------------------------------------------------------------------------------


def test_a_new_child_has_no_feed_access_until_asked(api):
	family = api.family_with_child()
	state = me(api, family["child"])
	assert state["available"] is True
	assert (state["videos_enabled"], state["shorts_enabled"]) == (False, False)
	assert (state["videos_status"], state["shorts_status"]) == ("disabled", "disabled")
	assert state["request_status"] == "none" and state["can_request"] is True


def test_the_first_request_creates_one_pending_request_and_notifies_parents_once(api):
	family = api.family_with_child()
	first = ask(api, family["child"])
	assert first.status_code == 200, first.text
	assert first.json()["request_status"] == "pending"
	assert (first.json()["videos_status"], first.json()["shorts_status"]) == ("pending", "pending")
	assert first.json()["videos_enabled"] is False, "asking never enables anything"

	again = ask(api, family["child"])
	assert again.status_code == 200
	assert again.json()["requested_at"] == first.json()["requested_at"]
	assert notifications_for(api, family["parent"]["id"]) == 1

	parent_view = api.get(parent_path(family, family["child"]), family["parent"]["token"])
	assert parent_view.status_code == 200 and parent_view.json()["request_status"] == "pending"


# ---- approval and persistence -------------------------------------------------------------------------------


def test_parent_approval_enables_both_feeds_and_survives_a_new_session(api):
	family = api.family_with_child()
	ask(api, family["child"])
	approved = decide(api, family["parent"]["token"], parent_path(family, family["child"]), "approve")
	assert approved.status_code == 200, approved.text
	body = approved.json()
	assert (body["videos_enabled"], body["shorts_enabled"]) == (True, True)
	assert body["request_status"] == "approved"
	assert body["decided_by"] == family["parent"]["id"] and body["decided_at"]

	# A fresh child session (an app restart or another device) reads the same server-side permission.
	new_session = api.post(f"/auth/children/{family['child']['id']}/session", family["parent"]["token"])
	assert new_session.status_code == 200, new_session.text
	fresh = {**family["child"], "token": new_session.json()["access_token"]}
	state = me(api, fresh)
	assert (state["videos_status"], state["shorts_status"]) == ("enabled", "enabled")
	api.session.expire_all()
	row = api.session.get(get_model("ChildFeedPermission"), family["child"]["id"])
	assert row.videos_enabled and row.shorts_enabled


def test_an_approved_child_is_never_asked_again_on_later_days(api, monkeypatch):
	family = api.family_with_child()
	ask(api, family["child"])
	decide(api, family["parent"]["token"], parent_path(family, family["child"]), "approve")
	for days in (1, 2, 30):
		later(monkeypatch, timedelta(days=days))
		state = me(api, family["child"])
		assert (state["videos_status"], state["shorts_status"]) == ("enabled", "enabled")
		assert state["can_request"] is False
		repeat = ask(api, family["child"])
		assert repeat.status_code == 200 and repeat.json()["request_status"] == "approved"
	assert notifications_for(api, family["parent"]["id"]) == 1


# ---- parent toggles -----------------------------------------------------------------------------------------


@pytest.mark.parametrize(
	("videos", "shorts"), [(True, False), (False, True), (True, True), (False, False)]
)
def test_parent_sets_each_feed_independently(api, videos, shorts):
	family = api.family_with_child()
	path = parent_path(family, family["child"])
	changed = put(api, family["parent"]["token"], path, videos=videos, shorts=shorts)
	assert changed.status_code == 200, changed.text
	state = me(api, family["child"])
	assert (state["videos_enabled"], state["shorts_enabled"]) == (videos, shorts)
	assert state["videos_status"] == ("enabled" if videos else "disabled")
	assert state["shorts_status"] == ("enabled" if shorts else "disabled")


def test_a_parent_switch_settles_a_pending_request(api):
	family = api.family_with_child()
	path = parent_path(family, family["child"])
	ask(api, family["child"])
	settled = put(api, family["parent"]["token"], path, videos=True, shorts=False)
	assert settled.json()["request_status"] == "approved"
	assert settled.json()["shorts_status"] == "disabled", "no longer pending once the parent has answered"


# ---- revocation ---------------------------------------------------------------------------------------------


def test_revocation_takes_effect_at_once_and_is_never_restored_silently(api, monkeypatch):
	family = api.family_with_child()
	path = parent_path(family, family["child"])
	ask(api, family["child"])
	decide(api, family["parent"]["token"], path, "approve")
	revoked = put(api, family["parent"]["token"], path, videos=False, shorts=False)
	assert revoked.status_code == 200 and revoked.json()["revoked_at"]
	assert (me(api, family["child"])["videos_status"]) == "disabled"

	# The child cannot ask straight away after a parent turned access off...
	refused = ask(api, family["child"])
	assert refused.status_code == 429
	assert refused.json()["error"]["code"] == "feed_access_request_cooldown"
	# ...and asking later only creates a request; access stays off until a parent says yes.
	later(monkeypatch, feed_permission_service.REQUEST_COOLDOWN + timedelta(minutes=1))
	pending = ask(api, family["child"])
	assert pending.status_code == 200 and pending.json()["request_status"] == "pending"
	assert pending.json()["videos_enabled"] is False and pending.json()["shorts_enabled"] is False


def test_rejecting_a_request_keeps_what_the_parent_already_enabled(api):
	family = api.family_with_child()
	path = parent_path(family, family["child"])
	put(api, family["parent"]["token"], path, videos=True, shorts=False)
	asked = ask(api, family["child"])  # Shorts are still off, so the child may ask
	assert asked.status_code == 200
	assert (asked.json()["videos_status"], asked.json()["shorts_status"]) == ("enabled", "pending")
	rejected = decide(api, family["parent"]["token"], path, "reject")
	assert rejected.status_code == 200, rejected.text
	assert rejected.json()["request_status"] == "rejected"
	assert (rejected.json()["videos_enabled"], rejected.json()["shorts_enabled"]) == (True, False)
	assert ask(api, family["child"]).status_code == 429


def test_deciding_without_a_pending_request_is_refused(api):
	family = api.family_with_child()
	response = decide(api, family["parent"]["token"], parent_path(family, family["child"]), "approve")
	assert response.status_code == 409
	assert response.json()["error"]["code"] == "feed_access_request_not_pending"
	assert me(api, family["child"])["videos_enabled"] is False


# ---- authorization ------------------------------------------------------------------------------------------


def test_a_child_cannot_change_any_permission(api):
	family = api.family_with_child()
	path = parent_path(family, family["child"])
	ask(api, family["child"])
	assert put(api, family["child"]["token"], path, videos=True, shorts=True).status_code == 403
	assert decide(api, family["child"]["token"], path, "approve").status_code == 403
	assert api.get(path, family["child"]["token"]).status_code == 403
	state = me(api, family["child"])
	assert (state["videos_enabled"], state["shorts_enabled"]) == (False, False)


def test_a_parent_of_another_family_cannot_read_or_change_this_child(api):
	family = api.family_with_child()
	outsider = api.family_with_child()
	ask(api, family["child"])
	victim_path = parent_path(family, family["child"])
	# Through the victim's family id, and through the outsider's own family id.
	disguised = f"/feed-permission/families/{outsider['family']['id']}/children/{family['child']['id']}"
	for path in (victim_path, disguised):
		assert api.get(path, outsider["parent"]["token"]).status_code == 404
		assert put(api, outsider["parent"]["token"], path, videos=True, shorts=True).status_code == 404
		assert decide(api, outsider["parent"]["token"], path, "approve").status_code == 404
	state = me(api, family["child"])
	assert state["request_status"] == "pending"
	assert (state["videos_enabled"], state["shorts_enabled"]) == (False, False)


def test_a_parent_removed_from_the_family_loses_control(api):
	family = api.family_with_child()
	path = parent_path(family, family["child"])
	ask(api, family["child"])
	FamilyMember = get_model("FamilyMember")
	member = (
		api.session.query(FamilyMember)
		.filter(
			FamilyMember.family_id == family["family"]["id"],
			FamilyMember.user_id == family["parent"]["id"],
		)
		.one()
	)
	member.is_active = False
	api.session.commit()
	assert api.get(path, family["parent"]["token"]).status_code == 404
	assert put(api, family["parent"]["token"], path, videos=True, shorts=True).status_code == 404
	assert decide(api, family["parent"]["token"], path, "approve").status_code == 404
	# (The child's own calls now need a consenting parent, so read the stored row.)
	assert feed_permission_service.allowed_kinds(api.session, family["child"]["id"]) == set()


def test_siblings_have_separate_permissions(api):
	family = api.family_with_child("Older")
	younger = api.create_child(family["parent"]["token"], family["family"]["id"], "Younger")
	ask(api, family["child"])
	decide(api, family["parent"]["token"], parent_path(family, family["child"]), "approve")

	sibling = me(api, younger)
	assert (sibling["videos_enabled"], sibling["shorts_enabled"]) == (False, False)
	assert sibling["request_status"] == "none"

	put(api, family["parent"]["token"], parent_path(family, younger), videos=False, shorts=True)
	older = me(api, family["child"])
	assert (older["videos_enabled"], older["shorts_enabled"]) == (True, True)
	assert me(api, younger)["shorts_enabled"] is True and me(api, younger)["videos_enabled"] is False


def test_the_feed_follows_the_signed_in_child_not_a_sibling(api):
	family = api.family_with_child("Older")
	younger = api.create_child(family["parent"]["token"], family["family"]["id"], "Younger")
	put(api, family["parent"]["token"], parent_path(family, family["child"]), videos=True, shorts=True)
	assert feed_permission_service.allowed_kinds(api.session, family["child"]["id"]) == {"videos", "shorts"}
	assert feed_permission_service.allowed_kinds(api.session, younger["id"]) == set()


# ---- retired per-video requests -----------------------------------------------------------------------------


def test_per_video_requests_are_no_longer_created(api):
	family = api.family_with_child()
	response = api.post(
		"/video-requests/me",
		family["child"]["token"],
		{
			"youtube_video_id": "dQw4w9WgXcQ",
			"title": "Any video",
			"thumbnail_url": "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg",
		},
	)
	assert response.status_code == 410
	assert response.json()["error"]["code"] == "video_requests_replaced"
	if has_model("ChildVideoRequest"):
		Request = get_model("ChildVideoRequest")
		assert api.session.query(Request).filter(Request.child_id == family["child"]["id"]).count() == 0
	history = api.get("/video-requests/me", family["child"]["token"])
	assert history.status_code == 200 and history.json() == []


def test_feed_access_request_notifications_use_parent_review_preferences():
	from app.services.notification_preferences_service import category_of
	from app.services.push_service import GENERIC_TEXT

	assert category_of(NOTIFICATION).key == "mission_reviews"
	assert set(GENERIC_TEXT[NOTIFICATION]) == {"en", "hi", "gu"}


# ---- database constraints (migration 0033) ------------------------------------------------------------------


@pytest.mark.parametrize(
	"values",
	[
		"'bogus', NULL, NULL",  # unknown status
		"'pending', NULL, NULL",  # pending without requested_at
		"'approved', now(), NULL",  # decision without decided_at
	],
)
def test_the_table_rejects_inconsistent_rows(api, values):
	family = api.family_with_child()
	savepoint = api.session.begin_nested()
	with pytest.raises(IntegrityError):
		api.session.execute(
			text(
				"INSERT INTO child_feed_permissions (child_id, request_status, requested_at, decided_at) "
				f"VALUES (:child, {values})"
			),
			{"child": family["child"]["id"]},
		)
		api.session.flush()
	savepoint.rollback()


def test_one_row_per_child_and_it_goes_with_the_child(api):
	family = api.family_with_child()
	put(api, family["parent"]["token"], parent_path(family, family["child"]), videos=True, shorts=False)
	savepoint = api.session.begin_nested()
	with pytest.raises(IntegrityError):
		api.session.execute(
			text("INSERT INTO child_feed_permissions (child_id) VALUES (:child)"), {"child": family["child"]["id"]}
		)
	savepoint.rollback()
	fk = api.session.execute(
		text(
			"SELECT confdeltype FROM pg_constraint WHERE conrelid = 'child_feed_permissions'::regclass "
			"AND contype = 'f' AND confrelid = 'child_profiles'::regclass"
		)
	).scalar_one()
	assert fk == "c", "deleting a child deletes its permission (ON DELETE CASCADE)"


def test_parent_pending_endpoint_lists_only_own_family_pending_requests(api):
	first = api.family_with_child()
	second = api.family_with_child()
	assert ask(api, first["child"]).status_code == 200
	assert ask(api, second["child"]).status_code == 200

	pending_path = f"/feed-permission/families/{first['family']['id']}/pending"
	# Child and other-family parent are rejected.
	assert api.get(pending_path, first["child"]["token"]).status_code == 403
	assert api.get(pending_path, second["parent"]["token"]).status_code == 404

	listing = api.get(pending_path, first["parent"]["token"])
	assert listing.status_code == 200, listing.text
	items = listing.json()
	assert len(items) == 1
	assert items[0]["child_id"] == first["child"]["id"]
	assert items[0]["child_name"] == first["child"]["display_name"]
	assert items[0]["request_status"] == "pending"

	# After decision, it disappears from the pending list.
	assert decide(api, first["parent"]["token"], parent_path(first, first["child"]), "approve").status_code == 200
	assert api.get(pending_path, first["parent"]["token"]).json() == []


def test_parent_approval_and_revocation_write_audit_events(api):
	if not has_model("AuditLog"):
		pytest.skip("AuditLog model not present")
	AuditLog = get_model("AuditLog")
	family = api.family_with_child()
	child_id = family["child"]["id"]
	path = parent_path(family, family["child"])

	assert ask(api, family["child"]).status_code == 200
	assert decide(api, family["parent"]["token"], path, "approve").status_code == 200
	assert put(api, family["parent"]["token"], path, videos=False, shorts=True).status_code == 200
	assert put(api, family["parent"]["token"], path, videos=True, shorts=True).status_code == 200

	actions = [
		row.action
		for row in api.session.query(AuditLog)
		.filter(AuditLog.entity_type == "child_feed_permission", AuditLog.entity_id == child_id)
		.order_by(AuditLog.created_at.asc())
		.all()
	]
	assert actions == [
		"feed_permission.approved",
		"feed_permission.revoked",
		"feed_permission.updated",
	]
