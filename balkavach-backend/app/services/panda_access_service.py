from datetime import datetime, timezone
from uuid import UUID

from fastapi import HTTPException
from sqlalchemy.orm import Session

from app.core.exceptions import APIError
from app.db.base import get_model, has_model
from app.utils import utc_naive

_DEFAULTS = {
    "chat_enabled": True,
    "voice_enabled": True,
    "text_enabled": True,
    "speech_recognition_enabled": True,
}


def _public(child_id: UUID, row=None) -> dict:
    return {
        "child_id": child_id,
        **({key: getattr(row, key) for key in _DEFAULTS} if row is not None else _DEFAULTS),
        "updated_at": getattr(row, "updated_at", None) if row is not None else None,
    }


def get_for_child(session: Session, child_id: UUID) -> dict:
    if not has_model("ChildPandaAccessSettings"):
        return _public(child_id)
    Settings = get_model("ChildPandaAccessSettings")
    row = session.query(Settings).filter(Settings.child_id == child_id).one_or_none()
    return _public(child_id, row)


def enabled(session: Session, child_id: UUID, feature: str) -> bool:
    if feature not in _DEFAULTS:
        raise ValueError(f"Unknown Panda feature: {feature}")
    return bool(get_for_child(session, child_id)[feature])


def _require_parent_child(session: Session, family_id: UUID, child_id: UUID, parent_id: UUID):
    FamilyMember = get_model("FamilyMember")
    ChildProfile = get_model("ChildProfile")
    member = session.query(FamilyMember.id).filter(
        FamilyMember.family_id == family_id,
        FamilyMember.user_id == parent_id,
        FamilyMember.is_active.is_(True),
    ).first()
    query = session.query(ChildProfile).filter(
        ChildProfile.id == child_id,
        ChildProfile.family_id == family_id,
    )
    if hasattr(ChildProfile, "is_active"):
        query = query.filter(ChildProfile.is_active.is_(True))
    child = query.one_or_none()
    if member is None or child is None:
        raise HTTPException(status_code=404, detail="Child profile not found")
    return child


def parent_get(session: Session, family_id: UUID, child_id: UUID, parent_id: UUID) -> dict:
    child = _require_parent_child(session, family_id, child_id, parent_id)
    return get_for_child(session, child.id)


def parent_update(session: Session, family_id: UUID, child_id: UUID, parent_id: UUID, values: dict) -> dict:
    child = _require_parent_child(session, family_id, child_id, parent_id)
    if not has_model("ChildPandaAccessSettings"):
        raise APIError(503, "panda_access_unavailable", "Panda access settings are not available yet.")
    Settings = get_model("ChildPandaAccessSettings")
    row = session.query(Settings).filter(Settings.child_id == child.id).with_for_update().one_or_none()
    if row is None:
        row = Settings(child_id=child.id, **_DEFAULTS)
        session.add(row)
    for key in _DEFAULTS:
        setattr(row, key, values[key])
    row.updated_at = utc_naive(datetime.now(timezone.utc))
    row.updated_by = parent_id
    session.commit()
    return _public(child.id, row)
