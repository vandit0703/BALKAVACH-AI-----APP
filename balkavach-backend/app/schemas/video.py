from datetime import date, datetime
from typing import Any, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, HttpUrl, field_serializer, model_validator

from app.utils import utc_aware


class VideoCategoryCreate(BaseModel):
	name: str = Field(min_length=2, max_length=100)
	slug: str = Field(pattern=r"^[a-z0-9]+(?:-[a-z0-9]+)*$", max_length=120)
	description: str | None = Field(default=None, max_length=2000)
	icon_url: HttpUrl | None = None
	display_order: int = Field(default=0, ge=0)


class VideoCategoryPublic(BaseModel):
	model_config = ConfigDict(from_attributes=True)

	id: UUID
	name: str
	slug: str
	description: str | None
	icon_url: str | None
	display_order: int
	is_active: bool = True


class VideoCategoryUpdate(BaseModel):
	name: str | None = Field(default=None, min_length=2, max_length=100)
	slug: str | None = Field(default=None, pattern=r"^[a-z0-9]+(?:-[a-z0-9]+)*$", max_length=120)
	description: str | None = Field(default=None, max_length=2000)
	icon_url: HttpUrl | None = None
	display_order: int | None = Field(default=None, ge=0)
	is_active: bool | None = None


class VideoCreate(BaseModel):
	title: str = Field(min_length=2, max_length=200)
	description: str | None = Field(default=None, max_length=5000)
	video_source: Literal["hosted", "youtube", "external"] = "hosted"
	video_url: HttpUrl
	external_video_id: str | None = Field(default=None, max_length=200)
	storage_key: str | None = Field(default=None, max_length=2000)
	thumbnail_url: HttpUrl | None = None
	duration_seconds: int = Field(gt=0, le=86400)
	category_id: UUID | None = None
	language_code: str = Field(default="en", min_length=2, max_length=10)
	age_min: int = Field(default=4, ge=0, le=18)
	age_max: int = Field(default=18, ge=0, le=18)
	content_rating: Literal["general", "educational", "parent_review_required"] = "general"
	display_order: int = Field(default=0, ge=0)

	@model_validator(mode="after")
	def validate_age_range(self):
		if self.age_max < self.age_min:
			raise ValueError("age_max must be greater than or equal to age_min")
		return self


class VideoUpdate(BaseModel):
	title: str | None = Field(default=None, min_length=2, max_length=200)
	description: str | None = Field(default=None, max_length=5000)
	video_url: HttpUrl | None = None
	external_video_id: str | None = Field(default=None, max_length=200)
	storage_key: str | None = Field(default=None, max_length=2000)
	thumbnail_url: HttpUrl | None = None
	duration_seconds: int | None = Field(default=None, gt=0, le=86400)
	category_id: UUID | None = None
	language_code: str | None = Field(default=None, min_length=2, max_length=10)
	age_min: int | None = Field(default=None, ge=0, le=18)
	age_max: int | None = Field(default=None, ge=0, le=18)
	content_rating: Literal["general", "educational", "parent_review_required"] | None = None
	display_order: int | None = Field(default=None, ge=0)


class VideoAdminPublic(BaseModel):
	model_config = ConfigDict(from_attributes=True)

	id: UUID
	title: str
	description: str | None
	video_source: str
	video_url: str
	external_video_id: str | None
	thumbnail_url: str | None
	duration_seconds: int
	category_id: UUID | None
	language_code: str
	age_min: int
	age_max: int
	content_rating: str
	is_published: bool
	published_at: datetime | None
	display_order: int

	@field_serializer("published_at")
	def serialize_published_at(self, value: datetime | None) -> datetime | None:
		return utc_aware(value) if value else None


class VideoFeedItem(BaseModel):
	id: UUID
	title: str
	description: str | None
	thumbnail_url: str | None
	# Null when the real duration is unknown (never guessed).
	duration_seconds: int | None
	category_id: UUID | None
	language_code: str
	content_rating: str
	video_source: str = "hosted"
	# "short" (1-60 s), "regular" or "unknown"; decided only by the backend.
	video_format: Literal["short", "regular", "unknown"] = "regular"
	channel_name: str | None = None
	# Only for approved YouTube videos, which play in the official embedded
	# player. Hosted videos never expose a media URL here.
	youtube_video_id: str | None = None
	last_position_seconds: int = 0
	# True when today's watch allowance is used up: the video is listed (browsing never needs
	# approval) but its playable id is withheld, so the lock cannot be bypassed by reading this JSON.
	playback_locked: bool = False


class VideoWatchProgressRequest(BaseModel):
	position_seconds: int = Field(ge=0, le=86400)
	is_playing: bool = True


class VideoWatchHistoryPublic(BaseModel):
	video_id: UUID
	title: str
	description: str | None
	thumbnail_url: str | None
	duration_seconds: int | None
	category_id: UUID | None
	language_code: str
	video_source: str
	youtube_video_id: str | None
	video_format: Literal["short", "regular"]
	started_at: datetime
	last_watched_at: datetime
	last_position_seconds: int
	watch_duration_seconds: int
	completion_percentage: int
	is_completed: bool


class VideoWatchProgressPublic(VideoWatchHistoryPublic):
	accepted_seconds: int
	remaining_allowance_seconds: int | None = None
	is_exhausted: bool = False


YouTubeReviewStatus = Literal[
	"discovered", "pending_review", "approved", "rejected", "quarantined", "revoked", "unavailable"
]
ReportReason = Literal["inappropriate", "scary", "violent", "misleading", "advertising", "other"]
YOUTUBE_AGE_BANDS = {(3, 5), (6, 8), (9, 12), (13, 15)}
YOUTUBE_AGE_RANGES = {
	(3, 5), (3, 8), (3, 12), (3, 15),
	(6, 8), (6, 12), (6, 15),
	(9, 12), (9, 15),
	(13, 15),
}


class YouTubeDiscoverRequest(BaseModel):
	topic: Literal[
		"early_learning",
		"math",
		"science",
		"coding",
		"stories",
		"academic_explainers",
		"nature",
		"animals",
		"language",
		"art",
		"preschool",
		"teen_funny_shorts",
	]
	shorts: bool = False
	page_token: str | None = Field(default=None, pattern=r"^[A-Za-z0-9_-]{1,128}$")
	relevance_language: str | None = Field(default=None, pattern=r"^[a-z]{2,3}(?:-[A-Za-z]{2,4})?$")
	region_code: str | None = Field(default=None, pattern=r"^[A-Z]{2}$")
	max_results: int = Field(default=25, ge=1, le=50)


class YouTubeImportRequest(BaseModel):
	url: str = Field(min_length=11, max_length=300)


class YouTubeReviewPublic(BaseModel):
	model_config = ConfigDict(from_attributes=True)

	id: UUID
	video_id: UUID
	youtube_video_id: str
	source_url: str
	channel_id: str | None
	channel_title: str | None
	source_published_at: datetime | None
	made_for_kids: bool | None
	status: str
	screening_flags: list[str]
	rights_status: str
	discovered_at: datetime
	reviewed_by: UUID | None
	reviewed_at: datetime | None
	review_notes: str | None
	last_verified_at: datetime | None
	revoked_reason: str | None
	revoked_at: datetime | None
	title: str | None = None
	description: str | None = None
	thumbnail_url: str | None = None
	duration_seconds: int | None = None
	language_code: str | None = None
	video_format: str | None = None
	age_min: int | None = None
	age_max: int | None = None
	category_name: str | None = None
	discovery_topic: str | None = None
	youtube_category_id: str | None = None
	publication_source: str = "manual"
	publication_reason: str | None = None
	is_published: bool = False
	published_at: datetime | None = None
	category_id: UUID | None = None
	publication_status: str = "unpublished"
	not_published_reason: str | None = None


class YouTubeDiscoverResult(BaseModel):
	created: list[YouTubeReviewPublic]
	skipped_existing: int
	skipped_unplayable: int
	next_page_token: str | None
	automatically_published: int = 0
	quarantined: int = 0


class YouTubeTrustedChannelRequest(BaseModel):
	channel_id: str = Field(pattern=r"^UC[A-Za-z0-9_-]{22}$", max_length=64)
	channel_title: str | None = Field(default=None, max_length=200)
	thumbnail_url: str | None = Field(default=None, max_length=1000)
	age_min: int | None = Field(default=None, ge=3, le=15)
	age_max: int | None = Field(default=None, ge=3, le=15)
	language_code: str | None = Field(default=None, min_length=2, max_length=10)
	category_id: UUID | None = None
	rights_status: Literal["cleared"]
	notes: str | None = Field(default=None, max_length=2000)

	@model_validator(mode="after")
	def validate_age_range(self):
		if (self.age_min is None) != (self.age_max is None):
			raise ValueError("Provide both age bounds or leave both unconfigured")
		if self.age_min is not None and (self.age_min, self.age_max) not in YOUTUBE_AGE_RANGES:
			raise ValueError("Choose a complete supported age band or contiguous combination of bands")
		return self


class YouTubeTrustedChannelUpdateRequest(BaseModel):
	channel_title: str | None = Field(default=None, min_length=1, max_length=255)
	thumbnail_url: str | None = None
	age_min: int | None = Field(default=None, ge=0, le=18)
	age_max: int | None = Field(default=None, ge=0, le=18)
	language_code: str | None = Field(default=None, min_length=2, max_length=10)
	category_id: UUID | None = None
	rights_status: Literal["unknown", "cleared", "restricted"] | None = None
	is_active: bool | None = None
	notes: str | None = Field(default=None, max_length=2000)

	@model_validator(mode="after")
	def validate_payload(self):
		values = self.model_dump(exclude_unset=True)
		if not values:
			raise ValueError("At least one field must be provided")
		if ("age_min" in values) ^ ("age_max" in values):
			raise ValueError("age_min and age_max must be provided together")
		if self.age_min is not None and self.age_max is not None:
			if (self.age_min, self.age_max) not in YOUTUBE_AGE_RANGES:
				raise ValueError("Choose a complete supported age band or contiguous combination of bands")
		if self.language_code is not None:
			self.language_code = self.language_code.lower()
		return self


class YouTubeTrustedChannelPublic(BaseModel):
	model_config = ConfigDict(from_attributes=True, extra="allow")

	id: UUID
	channel_id: str
	channel_title: str | None = None
	thumbnail_url: str | None = None
	age_min: int | None = Field(default=None, ge=0, le=18)
	age_max: int | None = Field(default=None, ge=0, le=18)
	language_code: str | None = None
	category_id: UUID | None = None
	rights_status: str
	is_active: bool
	created_by: UUID | None = None
	notes: str | None = None
	created_at: datetime
	updated_at: datetime
	status: str | None = None
	total_videos: int | None = None
	shorts_count: int | None = None
	long_videos_count: int | None = None
	last_discovery_at: datetime | None = None
	initial_discovery: dict[str, Any] | None = None


class YouTubeChannelCountsPublic(BaseModel):
	"""How many discovered videos ended up in each review state for a channel."""

	discovered: int = 0
	approved: int = 0
	pending_review: int = 0
	quarantined: int = 0
	rejected: int = 0
	published: int = 0
	published_shorts: int = 0
	published_regular: int = 0
	total_videos: int = 0
	unavailable: int = 0
	shorts_count: int = 0
	long_videos_count: int = 0


class YouTubeTrustedChannelDetailPublic(BaseModel):
	"""One trusted channel plus the counts of what discovery found for it."""

	channel: YouTubeTrustedChannelPublic
	status: str
	counts: YouTubeChannelCountsPublic
	last_discovered_at: datetime | None = None
	last_verified_at: datetime | None = None


class YouTubeChannelVideoPublic(BaseModel):
	review_id: UUID
	video_id: UUID
	youtube_video_id: str
	title: str | None
	thumbnail_url: str | None
	duration_seconds: int | None
	video_format: str | None
	discovery_topic: str | None = None
	category_id: UUID | None = None
	category_name: str | None = None
	age_min: int | None = None
	age_max: int | None = None
	review_status: str
	publication_status: str
	is_published: bool = False
	discovered_at: datetime
	source_url: str
	channel_id: str | None = None


class YouTubeChannelVideosResult(BaseModel):
	items: list[YouTubeChannelVideoPublic]
	total: int
	limit: int
	offset: int


class YouTubeChannelDiscoveryRunPublic(BaseModel):
	model_config = ConfigDict(from_attributes=True)

	id: UUID
	channel_id: str
	triggered_by: UUID | None = None
	trigger: str
	status: str
	started_at: datetime
	completed_at: datetime | None = None
	scanned_videos: int = 0
	new_videos: int = 0
	duplicate_videos: int = 0
	shorts_count: int = 0
	long_videos_count: int = 0
	auto_approved_count: int = 0
	pending_review_count: int = 0
	quarantined_count: int = 0
	unavailable_count: int = 0
	error_count: int = 0
	error_message: str | None = None


class YouTubeChannelDiscoverMoreResult(YouTubeChannelDiscoveryRunPublic):
	channel_title: str | None = None


class YouTubeChannelDiscoveryPublic(BaseModel):
	channel_id: str
	channel_title: str | None
	thumbnail_url: str | None
	is_trusted: bool = False


class YouTubeApproveRequest(BaseModel):
	age_min: int = Field(ge=0, le=18)
	age_max: int = Field(ge=0, le=18)
	language_code: str = Field(min_length=2, max_length=10)
	category_id: UUID | None = None
	# The reviewer attests that the licence and YouTube terms permit embedding
	# this video in Balkavach. Nothing in the YouTube API can establish that.
	rights_status: Literal["cleared"]
	notes: str | None = Field(default=None, max_length=2000)

	@model_validator(mode="after")
	def validate_age_range(self):
		if (self.age_min, self.age_max) not in YOUTUBE_AGE_RANGES:
			raise ValueError("Choose a complete supported age band or contiguous combination of bands")
		return self


class YouTubeReviewDecision(BaseModel):
	notes: str | None = Field(default=None, max_length=2000)


class YouTubeRevokeRequest(BaseModel):
	reason: str = Field(min_length=3, max_length=2000)


class YouTubeAutoReviewRequest(BaseModel):
	limit: int = Field(default=50, ge=1, le=200)
	include_quarantined: bool = True


class YouTubeAutoReviewResult(BaseModel):
	checked: int
	auto_approved: int
	needs_manual_review: int
	newly_quarantined: int
	still_quarantined: int
	returned_to_pending: int
	unavailable: int
	retry_later: int
	error: str | None = None
	blocked_reasons: dict[str, int]
	quarantine_reasons: dict[str, int]


class YouTubeRecheckRequest(BaseModel):
	limit: int = Field(default=100, ge=1, le=500)


class YouTubeRecheckResult(BaseModel):
	checked: int
	verified: int
	quarantined: int
	unavailable: int
	returned_to_review: int


class YouTubeApprovedPublishRequest(BaseModel):
	limit: int = Field(default=50, ge=1, le=50)
	after_id: UUID | None = None


class YouTubeApprovedPublishResult(BaseModel):
	checked: int
	newly_published: int
	blocked_by_reason: dict[str, int]
	approved_unpublished_remaining: int
	next_after_id: UUID | None
	complete: bool


class YouTubeDiagnosticsPublic(BaseModel):
	total_video_records: int
	total_discovered: int
	automatically_published: int
	manually_published: int
	approved_published: int
	approved_unpublished: int
	pending_review_unpublished: int
	pending_review: int
	quarantined: int
	rejected: int
	revoked: int
	unavailable: int
	rights_not_cleared: int
	safety_screening_failed: int
	blocked_by_rights_or_safety: int
	invalid_age_band: int
	eligible_approved_unpublished: int
	published_shorts: int
	quarantine_reasons: dict[str, int]
	video_format_counts: dict[str, int]
	last_discovery_run: datetime | None
	last_discovery_result: dict[str, int]
	publication_failure_reasons: dict[str, int]
	configuration: dict[str, bool]
	oldest_approved_verification: datetime | None = None
	last_recheck_run: datetime | None = None
	last_recheck_result: dict[str, int] = {}
	last_recheck_failure: datetime | None = None
	last_recheck_failure_code: str | None = None
	approved_stale: int = 0
	reverify_hours: int = 72
	approved: int = 0
	approved_automatic: int = 0
	approved_manual: int = 0
	published: int = 0


class ContentReportCreate(BaseModel):
	video_id: UUID
	reason: ReportReason
	details: str | None = Field(default=None, max_length=1000)


class ContentReportReceipt(BaseModel):
	id: UUID
	status: str


class ContentReportPublic(BaseModel):
	model_config = ConfigDict(from_attributes=True)

	id: UUID
	video_id: UUID
	reported_by: UUID | None
	reason: str
	details: str | None
	status: str
	resolved_by: UUID | None
	resolved_at: datetime | None
	created_at: datetime


class ContentReportResolve(BaseModel):
	status: Literal["resolved", "dismissed"]


class VideoCollectionCreate(BaseModel):
	name: str = Field(min_length=2, max_length=160)
	description: str | None = Field(default=None, max_length=3000)
	language_code: str = Field(default="en", min_length=2, max_length=10)
	age_min: int = Field(default=4, ge=0, le=18)
	age_max: int = Field(default=18, ge=0, le=18)

	@model_validator(mode="after")
	def validate_age_range(self):
		if self.age_max < self.age_min:
			raise ValueError("age_max must be greater than or equal to age_min")
		return self


class CollectionItemCreate(BaseModel):
	video_id: UUID
	display_order: int = Field(default=0, ge=0)


class PlaybackStartRequest(BaseModel):
	video_id: UUID
	entitlement_id: UUID
	device_session_id: str = Field(min_length=8, max_length=180)


class PlaybackHeartbeatRequest(BaseModel):
	session_id: UUID


class PlaybackSessionPublic(BaseModel):
	session_id: UUID
	playback_url: HttpUrl
	remaining_seconds: int


class PlaybackHeartbeatPublic(BaseModel):
	session_id: UUID
	accepted_seconds: int
	watched_seconds: int
	remaining_seconds: int
	status: str


class VideoAllowancePublic(BaseModel):
	child_id: UUID
	local_date: date
	timezone: str
	total_earned_today_seconds: int
	consumed_today_seconds: int
	remaining_seconds: int
	# Free daily allowance is zero (earned via approved missions only); a
	# missing value must never restore the legacy 900-second free allowance.
	free_allowance_seconds: int = 0
	free_consumed_seconds: int = 0
	free_remaining_seconds: int = 0
	mission_remaining_seconds: int = 0
	daily_cap_seconds: int
	is_exhausted: bool
	active_entitlements_count: int


class MissionVideoRewardPublic(BaseModel):
	task_id: UUID | None
	task_title: str | None
	granted_seconds: int
	consumed_seconds: int
	granted_at: datetime


class VideoAllowanceSummaryPublic(VideoAllowancePublic):
	free_allowance_seconds: int
	free_consumed_seconds: int
	mission_rewards: list[MissionVideoRewardPublic]
