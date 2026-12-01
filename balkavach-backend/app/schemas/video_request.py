from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, HttpUrl, field_serializer

from app.utils import utc_aware

VideoRequestStatus = Literal["pending", "approved", "rejected"]

class ChildVideoRequestCreate(BaseModel):
    youtube_video_id: str = Field(pattern=r"^[A-Za-z0-9_-]{11}$")
    title: str = Field(min_length=1, max_length=200)
    thumbnail_url: HttpUrl


class ChildVideoRequestDecision(BaseModel):
    action: Literal["approve", "reject"]

class ChildVideoRequestPublic(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    child_id: UUID
    video_id: UUID
    youtube_video_id: str
    title: str
    thumbnail_url: HttpUrl
    status: VideoRequestStatus
    requested_at: datetime
    decided_at: datetime | None = None
    decided_by: UUID | None = None

    @field_serializer("requested_at", "decided_at")
    def serialize_timestamp(self, value: datetime | None) -> datetime | None:
        return utc_aware(value) if value else None
