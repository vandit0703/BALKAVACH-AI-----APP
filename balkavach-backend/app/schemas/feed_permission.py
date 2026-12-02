from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, field_serializer

from app.utils import utc_aware

FeedStatus = Literal["enabled", "disabled", "pending"]
FeedRequestStatus = Literal["none", "pending", "approved", "rejected"]


class FeedPermissionPublic(BaseModel):
    """The server's feed permission for one child. ``*_status`` is what the apps
    show: ``enabled``, ``disabled`` or ``pending`` (awaiting a parent)."""

    child_id: UUID
    available: bool
    videos_enabled: bool
    shorts_enabled: bool
    videos_status: FeedStatus
    shorts_status: FeedStatus
    request_status: FeedRequestStatus
    requested_at: datetime | None = None
    decided_at: datetime | None = None
    decided_by: UUID | None = None
    revoked_at: datetime | None = None
    updated_at: datetime | None = None
    can_request: bool
    request_available_at: datetime | None = None

    @field_serializer("requested_at", "decided_at", "revoked_at", "updated_at", "request_available_at")
    def serialize_timestamp(self, value: datetime | None) -> datetime | None:
        return utc_aware(value) if value else None


class FeedPermissionUpdate(BaseModel):
    videos_enabled: bool
    shorts_enabled: bool


class FeedPermissionDecision(BaseModel):
    action: Literal["approve", "reject"]


class FeedPermissionPendingItem(BaseModel):
    """A child's pending video-access request in a family."""

    child_id: UUID
    child_name: str
    request_status: FeedRequestStatus
    requested_at: datetime | None = None
    videos_status: FeedStatus
    shorts_status: FeedStatus

    @field_serializer("requested_at")
    def serialize_requested_at(self, value: datetime | None) -> datetime | None:
        return utc_aware(value) if value else None
