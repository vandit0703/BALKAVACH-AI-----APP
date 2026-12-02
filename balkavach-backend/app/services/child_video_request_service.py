"""Read-only history of the retired per-video requests (migration 0032).

New requests are not created any more; feed access is a one-time parent
permission (``feed_permission_service``). Deciding an old pending row records the
answer for the record and grants nothing."""

from datetime import datetime, timezone
from typing import Literal
from uuid import UUID

from fastapi import HTTPException
from sqlalchemy.orm import Session

from app.core.exceptions import APIError
from app.db.base import get_model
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
