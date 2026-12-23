from datetime import date, datetime
import re
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, HttpUrl, field_serializer, field_validator

from app.utils import utc_aware


class FamilyCreate(BaseModel):
	family_name: str = Field(min_length=2, max_length=160)


class FamilyPublic(BaseModel):
	model_config = ConfigDict(from_attributes=True)

	id: UUID
	family_name: str
	created_by: UUID
	created_at: datetime

	@field_serializer("created_at")
	def serialize_created_at(self, value: datetime) -> datetime:
		return utc_aware(value)


CHILD_LANGUAGES = {"en", "gu", "hi"}
# Ages a child may have when added, or when their birth date is changed (inclusive).
MIN_CHILD_AGE = 3
MAX_CHILD_AGE = 15


def _clean_display_name(value: str | None) -> str:
	name = (value or "").strip()
	if not name:
		raise ValueError("display_name is required")
	return name


def child_birth_date_error(value: date, today: date) -> str | None:
	"""Why ``value`` can't be a child's *new* birth date on ``today``, or None when it can.

	Applied by the family endpoints, not by the schemas: a child saved before this rule keeps their birth
	date, and only the endpoint knows what is stored and which day it is for the family. Someone born on
	29 February gets a year older on 1 March when the year has no 29 February.
	"""
	if value >= today:
		return "date_of_birth must be in the past"
	age = today.year - value.year - ((today.month, today.day) < (value.month, value.day))
	if not MIN_CHILD_AGE <= age <= MAX_CHILD_AGE:
		return f"child must be between {MIN_CHILD_AGE} and {MAX_CHILD_AGE} years old"
	return None


class ChildCreate(BaseModel):
	"""Every field the Add Child form collects is required (avatar_url is not on the form)."""

	display_name: str = Field(max_length=100)
	username: str = Field(min_length=3, max_length=32)
	password: str = Field(min_length=12, max_length=128)
	date_of_birth: date
	avatar_url: HttpUrl | None = None
	preferred_language: str

	@field_validator("display_name")
	@classmethod
	def validate_display_name(cls, value: str) -> str:
		return _clean_display_name(value)

	@field_validator("username")
	@classmethod
	def normalize_username(cls, value: str) -> str:
		username = value.strip().lower()
		if not re.fullmatch(r"[a-z][a-z0-9._-]{2,31}", username):
			raise ValueError("username must start with a letter and contain only letters, numbers, dots, underscores, or hyphens")
		return username

	@field_validator("password")
	@classmethod
	def validate_password(cls, value: str) -> str:
		if not value.strip():
			raise ValueError("password is required")
		return value

	@field_validator("preferred_language")
	@classmethod
	def validate_preferred_language(cls, value: str) -> str:
		language = value.strip().lower()
		if language not in CHILD_LANGUAGES:
			raise ValueError("preferred_language must be one of: en, gu, hi")
		return language


class ChildUpdate(BaseModel):
	"""Partial update. A field that is sent must be valid: name and birth date can't be cleared.

	Validators run only for fields present in the request (an explicit null included), so a
	pause/resume request carrying only ``is_active`` is unaffected.
	"""

	display_name: str | None = Field(default=None, max_length=100)
	date_of_birth: date | None = None
	avatar_url: HttpUrl | None = None
	is_active: bool | None = None

	@field_validator("display_name")
	@classmethod
	def validate_display_name(cls, value: str | None) -> str:
		return _clean_display_name(value)

	@field_validator("date_of_birth")
	@classmethod
	def validate_date_of_birth(cls, value: date | None) -> date:
		if value is None:
			raise ValueError("date_of_birth is required")
		return value

	@field_validator("is_active")
	@classmethod
	def validate_is_active(cls, value: bool | None) -> bool:
		if value is None:
			raise ValueError("is_active must be true or false")
		return value

	def profile_fields(self) -> set[str]:
		"""Fields sent other than ``is_active``: the request edits the child's details."""
		return self.model_fields_set - {"is_active"}


class ChildPublic(BaseModel):
	model_config = ConfigDict(from_attributes=True)

	id: UUID
	user_id: UUID
	family_id: UUID
	display_name: str
	date_of_birth: date | None
	avatar_url: str | None
	is_active: bool
	created_at: datetime

	@field_serializer("created_at")
	def serialize_created_at(self, value: datetime) -> datetime:
		return utc_aware(value)


class ChildCredentialsPublic(BaseModel):
	username: str
	password: str


class ChildCredentialsUpdate(BaseModel):
	username: str = Field(min_length=3, max_length=32)
	password: str = Field(min_length=12, max_length=128)

	@field_validator("username")
	@classmethod
	def normalize_username(cls, value: str) -> str:
		username = value.strip().lower()
		if not re.fullmatch(r"[a-z][a-z0-9._-]{2,31}", username):
			raise ValueError("username must start with a letter and contain only letters, numbers, dots, underscores, or hyphens")
		return username
