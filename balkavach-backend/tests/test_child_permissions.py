from uuid import uuid4

import pytest

from app.db.base import get_model, has_model

YOUTUBE_ID = "dQw4w9WgXcQ"


def test_video_request_notifications_use_parent_review_preferences():
    from app.services.notification_preferences_service import category_of

    category = category_of("child_video_requested")
    assert category is not None and category.key == "mission_reviews"


def _require_permission_tables():
    if not has_model("ChildVideoRequest") or not has_model("ChildPandaAccessSettings"):
        pytest.skip("Migration 0032 is not applied to the test database")


def _catalog_video(api, parent_id, youtube_id=YOUTUBE_ID):
    Video = get_model("Video")
    video = Video(
        title="A science video",
        description="A safe educational video.",
        video_source="youtube",
        video_url=f"https://www.youtube.com/watch?v={youtube_id}",
        external_video_id=youtube_id,
        thumbnail_url=f"https://i.ytimg.com/vi/{youtube_id}/hqdefault.jpg",
        duration_seconds=180,
        language_code="en",
        age_min=6,
        age_max=12,
        content_rating="educational",
        is_published=True,
        display_order=0,
        uploaded_by=parent_id,
    )
    api.session.add(video)
    api.session.commit()
    return video


def test_child_video_request_is_deduplicated_and_parent_approval_is_child_scoped(api):
    _require_permission_tables()
    family = api.family_with_child()
    video = _catalog_video(api, family["parent"]["id"])
    payload = {
        "youtube_video_id": YOUTUBE_ID,
        "title": "Client title is not authoritative",
        "thumbnail_url": f"https://i.ytimg.com/vi/{YOUTUBE_ID}/hqdefault.jpg",
    }

    first = api.post("/video-requests/me", family["child"]["token"], payload)
    second = api.post("/video-requests/me", family["child"]["token"], payload)
    assert first.status_code == 200, first.text
    assert second.status_code == 200, second.text
    assert first.json()["id"] == second.json()["id"]
    assert first.json()["video_id"] == str(video.id)
    assert first.json()["title"] == video.title
    assert len(api.get("/video-requests/me", family["child"]["token"]).json()) == 1

    listed = api.get(
        f"/video-requests/families/{family['family']['id']}/children/{family['child']['id']}",
        family["parent"]["token"],
    )
    assert listed.status_code == 200 and listed.json()[0]["status"] == "pending"
    request_id = first.json()["id"]
    decided = api.post(
        f"/video-requests/families/{family['family']['id']}/children/{family['child']['id']}/{request_id}/decision",
        family["parent"]["token"],
        {"action": "approve"},
    )
    assert decided.status_code == 200 and decided.json()["status"] == "approved"
    assert decided.json()["decided_by"] == family["parent"]["id"]
    assert api.get("/video-requests/me", family["child"]["token"]).json()[0]["status"] == "approved"


def test_unrelated_parent_cannot_read_or_decide_child_video_requests(api):
    _require_permission_tables()
    family = api.family_with_child()
    video = _catalog_video(api, family["parent"]["id"])
    request = api.post(
        "/video-requests/me",
        family["child"]["token"],
        {
            "youtube_video_id": YOUTUBE_ID,
            "title": video.title,
            "thumbnail_url": video.thumbnail_url,
        },
    )
    outsider = api.family_with_child()
    path = f"/video-requests/families/{family['family']['id']}/children/{family['child']['id']}"
    assert api.get(path, outsider["parent"]["token"]).status_code == 404
    decision_path = f"{path}/{request.json()['id']}/decision"
    assert api.post(decision_path, outsider["parent"]["token"], {"action": "approve"}).status_code == 404


def test_panda_access_is_independent_per_child_and_server_enforced(api):
    _require_permission_tables()
    family = api.family_with_child()
    other = api.create_child(family["parent"]["token"], family["family"]["id"], "Sibling")
    path = f"/settings/families/{family['family']['id']}/children/{family['child']['id']}/panda-access"
    changed = api.client.put(
        f"/api/v1{path}",
        headers=api.auth(family["parent"]["token"]),
        json={
            "chat_enabled": False,
            "voice_enabled": True,
            "text_enabled": False,
            "speech_recognition_enabled": True,
        },
    )
    assert changed.status_code == 200, changed.text
    assert changed.json()["chat_enabled"] is False
    sibling = api.get(
        f"/settings/families/{family['family']['id']}/children/{other['id']}/panda-access",
        family["parent"]["token"],
    )
    assert sibling.status_code == 200 and sibling.json()["chat_enabled"] is True
    disabled_chat = api.post(
        "/companion/chat",
        family["child"]["token"],
        {"text": "Hello Panda", "turn_id": str(uuid4())},
    )
    assert disabled_chat.status_code == 403
    assert disabled_chat.json()["error"]["code"] == "panda_chat_disabled"
    child_write = api.client.put(
        f"/api/v1{path}",
        headers=api.auth(family["child"]["token"]),
        json={
            "chat_enabled": True,
            "voice_enabled": True,
            "text_enabled": True,
            "speech_recognition_enabled": True,
        },
    )
    assert child_write.status_code == 403


def test_panda_text_voice_and_speech_flags_are_independently_enforced(api):
    _require_permission_tables()
    family = api.family_with_child()
    child = family["child"]
    family_id = family["family"]["id"]
    child_id = child["id"]
    access_path = f"/settings/families/{family_id}/children/{child_id}/panda-access"
    chat_path = f"/settings/families/{family_id}/children/{child_id}/panda-chat-access"

    requested = api.post("/companion/chat-access/request", child["token"])
    assert requested.status_code == 200
    approved = api.client.put(
        f"/api/v1{chat_path}",
        headers=api.auth(family["parent"]["token"]),
        json={"action": "approve"},
    )
    assert approved.status_code == 200, approved.text

    def set_access(**overrides):
        values = {
            "chat_enabled": True,
            "voice_enabled": True,
            "text_enabled": True,
            "speech_recognition_enabled": True,
        }
        values.update(overrides)
        response = api.client.put(
            f"/api/v1{access_path}",
            headers=api.auth(family["parent"]["token"]),
            json=values,
        )
        assert response.status_code == 200, response.text

    text_turn = {"text": "Hello Panda", "turn_id": str(uuid4())}
    voice_turn = {
        "text": "Hello Panda",
        "turn_id": str(uuid4()),
        "input": "voice",
        "speech": "on_device",
    }

    set_access(text_enabled=False)
    response = api.post("/companion/chat", child["token"], text_turn)
    assert response.status_code == 403
    assert response.json()["error"]["code"] == "panda_text_disabled"

    set_access(voice_enabled=False)
    response = api.post("/companion/chat", child["token"], voice_turn)
    assert response.status_code == 403
    assert response.json()["error"]["code"] == "panda_voice_disabled"

    set_access(speech_recognition_enabled=False)
    response = api.post("/companion/chat", child["token"], voice_turn)
    assert response.status_code == 403
    assert response.json()["error"]["code"] == "panda_speech_recognition_disabled"
