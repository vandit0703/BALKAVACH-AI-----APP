"""Parent Hub notifications, child attribution, unread counts, idempotency, and activity history."""

from datetime import datetime, timezone

from app.db.base import get_model
from app.services import notification_service


def test_parent_unread_count_attribution_and_mark_read(api):
    family = api.family_with_child()
    parent_token = family["parent"]["token"]
    child1 = family["child"]
    child2 = api.create_child(parent_token, family["family"]["id"], name="Okayy")

    assert api.get("/notifications/unread-count", parent_token).json() == {"unread_count": 0}

    # Child 1 requests video access; Child 2 unlocks a badge (parent notification).
    assert api.post("/feed-permission/me/request", child1["token"]).status_code == 200
    notification_service.create_notification(
        api.session,
        family["parent"]["id"],
        "badge_unlocked",
        "Badge earned",
        f"{child2['display_name']} earned the Explorer badge.",
        family_id=family["family"]["id"],
        child_id=child2["id"],
        idempotency_key=f"parent_badge:{child2['id']}:explorer",
    )
    api.session.commit()

    assert api.get("/notifications/unread-count", parent_token).json() == {"unread_count": 2}

    all_notifs = api.get("/notifications", parent_token).json()
    assert len(all_notifs) == 2
    by_child = {n["child_id"]: n for n in all_notifs}
    assert by_child[child1["id"]]["child_name"] == child1["display_name"]
    assert by_child[child2["id"]]["child_name"] == child2["display_name"]

    # Filter by child_id
    c1_only = api.get(f"/notifications?child_id={child1['id']}", parent_token).json()
    assert len(c1_only) == 1
    assert c1_only[0]["notification_type"] == "child_feed_access_requested"

    # Filter by category=approvals vs activities
    approvals = api.get("/notifications?category=approvals", parent_token).json()
    assert len(approvals) == 1 and approvals[0]["child_id"] == child1["id"]
    activities = api.get("/notifications?category=activities", parent_token).json()
    assert len(activities) == 1 and activities[0]["child_id"] == child2["id"]

    # Reading one decrements unread count
    assert api.post(f"/notifications/{c1_only[0]['id']}/read", parent_token).status_code == 200
    assert api.get("/notifications/unread-count", parent_token).json() == {"unread_count": 1}
    assert len(api.get("/notifications?unread_only=true", parent_token).json()) == 1

    # Mark all read resets unread count to 0
    mark_all = api.post("/notifications/read-all", parent_token)
    assert mark_all.status_code == 200 and mark_all.json() == {"marked_read": 1}
    assert api.get("/notifications/unread-count", parent_token).json() == {"unread_count": 0}


def test_repeated_event_delivery_does_not_create_duplicate_notifications(api):
    family = api.family_with_child()
    parent_id = family["parent"]["id"]
    child_id = family["child"]["id"]
    family_id = family["family"]["id"]

    first = notification_service.create_notification(
        api.session,
        parent_id,
        "task_submitted",
        "Task submitted for review",
        "Submitted math mission.",
        family_id=family_id,
        child_id=child_id,
        idempotency_key="sub:same-event-1",
    )
    second = notification_service.create_notification(
        api.session,
        parent_id,
        "task_submitted",
        "Task submitted for review",
        "Submitted math mission.",
        family_id=family_id,
        child_id=child_id,
        idempotency_key="sub:same-event-1",
    )
    api.session.commit()

    # Even in a subsequent transaction, same idempotency key returns the existing row.
    third = notification_service.create_notification(
        api.session,
        parent_id,
        "task_submitted",
        "Task submitted for review",
        "Submitted math mission.",
        family_id=family_id,
        child_id=child_id,
        idempotency_key="sub:same-event-1",
    )
    api.session.commit()

    assert first.id == second.id == third.id
    assert api.get("/notifications/unread-count", family["parent"]["token"]).json() == {"unread_count": 1}


def test_family_child_activities_endpoint_and_authorization(api):
    first = api.family_with_child()
    second = api.family_with_child()
    child1 = first["child"]
    child2 = api.create_child(first["parent"]["token"], first["family"]["id"], name="Arav")

    # Seed activity for child1 (feed permission request) and child2 (badge)
    assert api.post("/feed-permission/me/request", child1["token"]).status_code == 200
    Badge = get_model("Badge")
    ChildBadge = get_model("ChildBadge")
    badge = Badge(
        name="Star Helper",
        description="Helped at home",
        criteria_type="total_stars",
        criteria_value=1,
        is_active=True,
    )
    api.session.add(badge)
    api.session.flush()
    api.session.add(ChildBadge(child_id=child2["id"], badge_id=badge.id, unlocked_at=datetime.now(timezone.utc).replace(tzinfo=None)))
    api.session.commit()

    path = f"/notifications/families/{first['family']['id']}/activities"
    # Child cannot access parent activity API; other family parent gets 404
    assert api.get(path, child1["token"]).status_code == 403
    assert api.get(path, second["parent"]["token"]).status_code == 404

    all_items = api.get(path, first["parent"]["token"])
    assert all_items.status_code == 200, all_items.text
    rows = all_items.json()
    assert len(rows) >= 2
    assert {r["child_id"] for r in rows} >= {child1["id"], child2["id"]}

    c2_items = api.get(f"{path}?child_id={child2['id']}", first["parent"]["token"]).json()
    assert len(c2_items) == 1
    assert c2_items[0]["child_name"] == "Arav"
    assert c2_items[0]["category"] == "rewards"


def test_unread_count_is_accurate_beyond_50_notifications(api):
    family = api.family_with_child()
    parent_id = family["parent"]["id"]
    family_id = family["family"]["id"]
    child_id = family["child"]["id"]

    for i in range(55):
        notification_service.create_notification(
            api.session,
            parent_id,
            "task_submitted",
            f"Mission {i}",
            f"Submitted mission {i}",
            family_id=family_id,
            child_id=child_id,
            idempotency_key=f"bulk:{i}",
        )
    api.session.commit()

    assert api.get("/notifications/unread-count", family["parent"]["token"]).json() == {"unread_count": 55}


def test_family_child_activities_handles_mixed_naive_and_aware_timestamps(api):
    family = api.family_with_child()
    child = family["child"]
    parent_token = family["parent"]["token"]
    family_id = family["family"]["id"]

    # 1. Mission submission (naive timestamp)
    task = api.create_task(parent_token, family_id, title="Clean desk")
    assert api.submit(child["token"], task["id"], note="Done").status_code == 201

    # 2. Reward redemption request (naive timestamp)
    api.grant_stars(child["id"], 20)
    reward = api.create_reward(parent_token, family_id, name="Ice Cream", star_cost=5).json()
    assert (
        api.post(
            "/redemptions",
            child["token"],
            {"reward_id": reward["id"]},
            headers={"Idempotency-Key": "r-act-12345"},
        ).status_code
        == 201
    )

    # 3. Feed permission request (naive timestamp)
    assert api.post("/feed-permission/me/request", child["token"]).status_code == 200

    # 4. Watch history (TIMESTAMPTZ / timezone-aware timestamp)
    Video = get_model("Video")
    ChildVideoWatchHistory = get_model("ChildVideoWatchHistory")
    video = Video(
        title="Space Facts",
        video_source="hosted",
        duration_seconds=120,
        age_min=5,
        age_max=15,
        content_rating="educational",
        is_published=True,
    )
    api.session.add(video)
    api.session.flush()
    api.session.add(
        ChildVideoWatchHistory(
            child_id=child["id"],
            video_id=video.id,
            video_format="regular",
            last_watched_at=datetime.now(timezone.utc),
        )
    )
    api.session.commit()

    resp = api.get(f"/notifications/families/{family_id}/activities", parent_token)
    assert resp.status_code == 200, resp.text
    categories = {row["category"] for row in resp.json()}
    assert {"missions", "rewards", "videos"} <= categories
