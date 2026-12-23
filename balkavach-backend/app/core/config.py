from functools import lru_cache
from uuid import UUID

from pydantic import AliasChoices, Field
from pydantic_settings import BaseSettings, SettingsConfigDict
from sqlalchemy.engine import make_url


class Settings(BaseSettings):
	model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

	app_name: str = "BalKavach API"
	environment: str = "development"
	debug: bool = False
	api_docs_enabled: bool = False
	database_url: str | None = Field(default=None, repr=False)
	jwt_secret_key: str | None = Field(default=None, repr=False)
	child_credentials_encryption_key: str | None = Field(default=None, repr=False)
	jwt_algorithm: str = "HS256"
	access_token_expire_minutes: int = Field(default=30, ge=1, le=1440)
	refresh_token_expire_days: int = Field(default=30, ge=1, le=365)
	child_refresh_token_expire_days: int = Field(default=14, ge=1, le=90)
	login_rate_limit: int = Field(default=8, ge=1, le=100)
	login_rate_window_seconds: int = Field(default=300, ge=10, le=3600)
	registration_rate_limit: int = Field(default=5, ge=1, le=50)
	verification_resend_rate_limit: int = Field(default=1, ge=1, le=10)
	# One-time codes (registration verification and passwordless sign-in). Verification attempts are
	# limited per address and per client; sign-in code requests per client and per address.
	otp_verify_rate_limit: int = Field(default=10, ge=1, le=100)
	otp_verify_ip_rate_limit: int = Field(default=30, ge=1, le=500)
	otp_verify_window_seconds: int = Field(default=900, ge=60, le=86400)
	login_code_request_rate_limit: int = Field(default=5, ge=1, le=50)
	login_code_request_ip_rate_limit: int = Field(default=10, ge=1, le=200)
	login_code_request_window_seconds: int = Field(default=900, ge=60, le=86400)
	password_reset_rate_limit: int = Field(default=3, ge=1, le=20)
	password_reset_window_seconds: int = Field(default=900, ge=60, le=86400)
	parent_pin_rate_limit: int = Field(default=5, ge=1, le=30)
	parent_pin_window_seconds: int = Field(default=300, ge=30, le=3600)
	# PIN sign-ins from one client address, whatever the account: stops one PIN being tried on many accounts.
	parent_pin_ip_rate_limit: int = Field(default=30, ge=1, le=500)
	# Parent-mode entry (leaving child mode): email + password step-up. Failures are tracked per
	# target account, per family and per child device session, never per client IP.
	parent_mode_rate_limit: int = Field(default=10, ge=1, le=100)
	parent_mode_rate_window_seconds: int = Field(default=300, ge=10, le=3600)
	parent_mode_max_failures: int = Field(default=5, ge=3, le=20)
	parent_mode_failure_window_seconds: int = Field(default=900, ge=60, le=86400)
	parent_mode_lock_seconds: int = Field(default=900, ge=30, le=86400)
	parent_mode_lock_max_seconds: int = Field(default=3600, ge=60, le=86400)
	parent_mode_strike_window_seconds: int = Field(default=86400, ge=60, le=604800)
	parent_mode_refresh_hours: int = Field(default=12, ge=1, le=720)
	password_reset_expire_minutes: int = Field(default=30, ge=5, le=1440)
	parent_pin_reset_expire_minutes: int = Field(default=15, ge=5, le=60)
	password_reset_url: str | None = None
	android_package_name: str = "com.balkavach.balkavach_app"
	android_assetlinks_sha256: list[str] = Field(default_factory=list)
	password_reset_from_email: str | None = Field(
		default=None,
		validation_alias=AliasChoices("SMTP_FROM_EMAIL", "PASSWORD_RESET_FROM_EMAIL"),
	)
	redis_url: str | None = Field(default=None, repr=False)
	redis_rate_limit_prefix: str = "balkavach:auth-rate-limit"
	smtp_host: str | None = None
	smtp_port: int = Field(default=587, ge=1, le=65535)
	smtp_username: str | None = Field(default=None, repr=False)
	smtp_password: str | None = Field(default=None, repr=False)
	smtp_use_tls: bool = True
	smtp_use_ssl: bool = False
	cors_origins: list[str] = Field(default_factory=list)
	video_playback_provider: str | None = None
	# D6 play tickets. Off by default. Has no effect until the deferred
	# video_play_tickets table exists (app/services/charging_path.py).
	video_play_tickets_enabled: bool = False
	youtube_api_key: str | None = Field(
		default=None,
		validation_alias=AliasChoices("YOUTUBE_DATA_API_KEY", "YOUTUBE_API_KEY"),
		repr=False,
	)
	youtube_region_code: str = Field(default="IN", pattern=r"^[A-Z]{2}$")
	youtube_discovery_topics: list[str] = Field(
		default_factory=lambda: [
			"early_learning",
			"math",
			"science",
			"coding",
			"stories",
			"academic_explainers",
			"nature",
		]
	)
	youtube_discovery_max_results: int = Field(default=10, ge=1, le=50)
	youtube_auto_publish_max_seconds: int = Field(default=180, ge=1, le=600)
	youtube_trusted_auto_publish_max_seconds: int = Field(default=3600, ge=61, le=86400)
	youtube_short_watch_completion_percent: int = Field(default=80, ge=1, le=100)
	youtube_short_min_watch_seconds: int = Field(default=6, ge=1, le=60)
	youtube_long_watch_completion_percent: int = Field(default=90, ge=1, le=100)
	youtube_auto_publish_non_trusted: bool = False
	# Audience for automatically approved videos from non-trusted channels: one of
	# 3-5, 6-8, 9-12, 13-15. Unset means such videos wait for a person.
	youtube_auto_publish_age_band: str | None = None
	youtube_discovery_actor_id: UUID | None = Field(default=None, repr=False)
	youtube_reverify_hours: int = Field(default=72, ge=1, le=720)
	notification_provider: str | None = None
	fcm_service_account_json: str | None = Field(default=None, repr=False)
	fcm_service_account_file: str | None = None
	allow_schema_migrations: bool = False
	# Server-side parental consent gates (app/services/consent_service.py). Emergency switch only:
	# consent submission validation always applies.
	consent_enforcement_enabled: bool = True
	storage_provider: str = "local"
	upload_dir: str = "uploads"
	max_upload_bytes: int = Field(default=5_000_000, ge=1024, le=20_000_000)
	max_unattached_uploads: int = Field(default=10, ge=1, le=100)
	s3_bucket: str | None = None
	s3_endpoint_url: str | None = None
	s3_region: str | None = None
	s3_access_key_id: str | None = Field(default=None, repr=False)
	s3_secret_access_key: str | None = Field(default=None, repr=False)
	# Account-deletion storage cleanup retries (python -m app.cli deletion-retry). After the last
	# attempt a job becomes ``storage_failed`` (terminal) and needs an operator; see
	# docs/account-deletion-operations.md. After n failed attempts the next one is due at once for
	# n <= 1, otherwise after base * 2**(n-2) seconds, capped (defaults: ~16 h of retrying in total).
	deletion_retry_max_attempts: int = Field(default=10, ge=1, le=100)
	deletion_retry_base_delay_seconds: int = Field(default=300, ge=0, le=86_400)
	deletion_retry_max_delay_seconds: int = Field(default=21_600, ge=0, le=604_800)
	log_level: str = "INFO"


@lru_cache
def get_settings() -> Settings:
	return Settings()


settings = get_settings()


def validate_production_config(cfg: Settings) -> None:
	"""Fail fast at startup if production is misconfigured."""
	if cfg.environment.lower() not in {"production", "prod"}:
		return
	errors: list[str] = []
	if not cfg.jwt_secret_key or len(cfg.jwt_secret_key.encode("utf-8")) < 32:
		errors.append("JWT_SECRET_KEY must be set to at least 32 bytes in production")
	if not cfg.child_credentials_encryption_key:
		errors.append("CHILD_CREDENTIALS_ENCRYPTION_KEY must be set in production")
	if cfg.debug:
		errors.append("DEBUG must be false in production")
	if "*" in cfg.cors_origins:
		errors.append("CORS_ORIGINS must not contain '*' in production")
	if (cfg.storage_provider or "local").lower() == "local":
		errors.append("STORAGE_PROVIDER must not be 'local' in production")
	if errors:
		raise RuntimeError("Invalid production configuration: " + "; ".join(errors))


def get_database_url() -> str | None:
	if not settings.database_url:
		return None
	url = make_url(settings.database_url)
	if url.drivername in {"postgres", "postgresql"}:
		url = url.set(drivername="postgresql+psycopg")
	return url.render_as_string(hide_password=False)
from pydantic_settings import BaseSettings
