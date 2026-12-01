from datetime import datetime
from uuid import UUID

from pydantic import BaseModel, ConfigDict, field_serializer

from app.utils import utc_aware


class PandaAccessPublic(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    child_id: UUID
    chat_enabled: bool
    voice_enabled: bool
    text_enabled: bool
    speech_recognition_enabled: bool
    updated_at: datetime | None = None

    @field_serializer("updated_at")
    def serialize_updated_at(self, value: datetime | None) -> datetime | None:
        return utc_aware(value) if value else None


class PandaAccessUpdate(BaseModel):
    chat_enabled: bool
    voice_enabled: bool
    text_enabled: bool
    speech_recognition_enabled: bool
