from datetime import datetime, timezone
from typing import Literal
from uuid import UUID

from fastapi import HTTPException
from sqlalchemy.orm import Session

from app.core.exceptions import APIError
from app.db.base import get_model
from app.services import notification_service
from app.utils import utc_naive

Decision = Literal["approve", "reject"]


def _active_child(query, ChildProfile):
    if hasattr(ChildProfile, "is_active"):
        return query.filter(ChildProfile.is_active.is_(True))
    return query


def _public(row) -> dict:
    return {
        "id": row.id,
        "child_id": row.child_id,
        "video_id": row.video_id,
        "youtube_video_id": row.youtube_video_id,
        "title": row.title,
        "thumbnail_url": row.thumbnail_url,
        "status": row.status,
        "requested_at": row.requested_at,
        "decided_at": row.decided_at,
        "decided_by": row.decided_by,
    }


def request_video(session: Session, child, youtube_video_id: str) -> dict:
    ChildProfile = get_model("ChildProfile")
    locked_child = _active_child(
        session.query(ChildProfile).filter(ChildProfile.id == child.id), ChildProfile
    ).with_for_update().one_or_none()
    if locked_child is None:
        raise HTTPException(status_code=404, detail="Child profile not found")

    Video = get_model("Video")
    video = session.query(Video).filter(
        Video.video_source == "youtube",
        Video.external_video_id == youtube_video_id,
        Video.is_published.is_(True),
    ).one_or_none()
    if video is None:
        raise APIError(404, "video_not_requestable", "This video is not available to request.")

    Request = get_model("ChildVideoRequest")
    existing = session.query(Request).filter(
        Request.child_id == child.id,
        Request.youtube_video_id == youtube_video_id,
        Request.status == "pending",
    ).one_or_none()
    if existing is not None:
        return _public(existing)

    now = utc_naive(datetime.now(timezone.utc))
    row = Request(
        child_id=child.id,
        video_id=video.id,
        youtube_video_id=youtube_video_id,
        title=video.title,
        thumbnail_url=video.thumbnail_url or f"https://i.ytimg.com/vi/{youtube_video_id}/hqdefault.jpg",
        status="pending",
        requested_at=now,
    )
    session.add(row)
    session.flush()
    for parent_id in notification_service.family_parent_ids(session, locked_child.family_id):
        notification_service.create_notification(
            session,
            parent_id,
            "child_video_requested",
            "Video request",
            f"{locked_child.display_name} asked to watch a video with a grown-up.",
            now=now,
        )
    session.commit()
    session.refresh(row)
    return _public(row)


def child_requests(session: Session, child_id: UUID) -> list[dict]:
    Request = get_model("ChildVideoRequest")
    rows = session.query(Request).filter(Request.child_id == child_id).order_by(
        Request.requested_at.desc(), Request.id.desc()
    ).limit(100).all()
    return [_public(row) for row in rows]


def _require_parent_child(session: Session, family_id: UUID, child_id: UUID, parent_id: UUID):
    FamilyMember = get_model("FamilyMember")
    ChildProfile = get_model("ChildProfile")
    member = session.query(FamilyMember.id).filter(
        FamilyMember.family_id == family_id,
        FamilyMember.user_id == parent_id,
        FamilyMember.is_active.is_(True),
    ).first()
    child = _active_child(
        session.query(ChildProfile).filter(
            ChildProfile.id == child_id,
            ChildProfile.family_id == family_id,
        ), ChildProfile
    ).one_or_none()
    if member is None or child is None:
        raise HTTPException(status_code=404, detail="Child profile not found")
    return child


def parent_requests(session: Session, family_id: UUID, child_id: UUID, parent_id: UUID) -> list[dict]:
    child = _require_parent_child(session, family_id, child_id, parent_id)
    Request = get_model("ChildVideoRequest")
    rows = session.query(Request).filter(Request.child_id == child.id).order_by(
        Request.requested_at.desc(), Request.id.desc()
    ).limit(100).all()
    return [_public(row) for row in rows]


def decide(
    session: Session,
    family_id: UUID,
    child_id: UUID,
    request_id: UUID,
    parent_id: UUID,
    decision: Decision,
) -> dict:
    child = _require_parent_child(session, family_id, child_id, parent_id)
    Request = get_model("ChildVideoRequest")
    row = session.query(Request).filter(
        Request.id == request_id,
        Request.child_id == child.id,
    ).with_for_update().one_or_none()
    if row is None:
        raise HTTPException(status_code=404, detail="Video request not found")
    target_status = "approved" if decision == "approve" else "rejected"
    if row.status == target_status:
        return _public(row)
    if row.status != "pending":
        raise APIError(409, "video_request_not_pending", "This video request has already been decided.")
    row.status = target_status
    row.decided_at = utc_naive(datetime.now(timezone.utc))
    row.decided_by = parent_id
    session.commit()
    return _public(row)
