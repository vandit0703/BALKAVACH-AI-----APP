"""Regression tests for Phase 4A approved engineering batch (B-08, M-05, M-06, M-07)."""

from __future__ import annotations

from datetime import datetime, timezone
from types import SimpleNamespace
from uuid import uuid4

from app import cli
from app.db.base import get_model
from app.integrations import storage as storage_mod
from app.schemas.admin_manage import AdminUserPublic
from app.schemas.video import YouTubeTrustedChannelPublic
from app.services import account_deletion_service
from app.services import notification_preferences_service as prefs
from tests.harness import PASSWORD


def test_b08_deletion_retry_cli_noop_success_partial_and_idempotent(api, monkeypatch):
	closed_flags: list[bool] = []

	class TrackingSession:
		def __init__(self, inner):
			self._inner = inner

		def __enter__(self):
			return self._inner

		def __exit__(self, exc_type, exc, tb):
			closed_flags.append(True)
			return False

	monkeypatch.setattr("app.db.session.SessionLocal", lambda: TrackingSession(api.session), raising=False)

	# 1. No-op execution
	assert cli.main(["deletion-retry", "--limit", "10"]) == 0
	assert len(closed_flags) == 1

	# Create a pending deletion job with 2 storage keys
	provider = storage_mod.get_storage_provider()
	k1 = f"proofs/{uuid4()}/a.png"
	k2 = f"proofs/{uuid4()}/b.png"
	provider.put(k1, b"abc", "image/png")
	provider.put(k2, b"def", "image/png")

	Job = get_model("AccountDeletionJob")
	now = datetime.now(timezone.utc).replace(tzinfo=None)
	job_id = uuid4()
	api.session.add(
		Job(
			id=job_id,
			target_type="parent_account",
			target_id=uuid4(),
			requested_by_user_id=uuid4(),
			status="pending_storage",
			pending_storage_keys=[k1, k2],
			deleted_storage_keys=[],
			summary={"families_deleted": 1},
			attempts=0,
			created_at=now,
			updated_at=now,
		)
	)
	api.session.commit()

	# 2. Partial failure on k2 -> exits 1 and keeps k2 retryable
	class PartialFail:
		def delete(self, key):
			if key == k2:
				raise RuntimeError("transient S3 error")
			provider.delete(key)

	monkeypatch.setattr(account_deletion_service, "get_storage_provider", lambda: PartialFail())
	assert cli.main(["deletion-retry"]) == 1
	api.session.expire_all()
	job = api.session.query(Job).filter(Job.id == job_id).one()
	assert job.status == "storage_retry_pending"
	assert job.pending_storage_keys == [k2]
	assert provider.get(k1) is None
	assert provider.get(k2) is not None

	# 3. Storage recovers -> exits 0 and completes job
	monkeypatch.setattr(account_deletion_service, "get_storage_provider", lambda: provider)
	assert cli.main(["deletion-retry"]) == 0
	api.session.expire_all()
	job = api.session.query(Job).filter(Job.id == job_id).one()
	assert job.status == "completed"
	assert job.pending_storage_keys == []
	assert provider.get(k2) is None

	# 4. Repeated execution -> completed job is not re-processed, exits 0
	assert cli.main(["deletion-retry"]) == 0
	assert len(closed_flags) == 4


def test_m05_youtube_trusted_channel_public_allows_null_title(api):
	now = datetime.now(timezone.utc)
	row = SimpleNamespace(
		id=uuid4(),
		channel_id="UC1111111111111111111113",
		channel_title=None,
		rights_status="cleared",
		is_active=True,
		created_at=now,
		updated_at=now,
	)
	parsed = YouTubeTrustedChannelPublic.model_validate(row)
	assert parsed.channel_title is None

	# Also verify listing endpoint when DB row has NULL channel_title
	admin = api.make_admin()
	Trusted = get_model("YouTubeTrustedChannel")
	api.session.add(
		Trusted(
			id=uuid4(),
			channel_id="UC1111111111111111111114",
			channel_title=None,
			rights_status="cleared",
			is_active=True,
			created_at=now.replace(tzinfo=None),
			updated_at=now.replace(tzinfo=None),
		)
	)
	api.session.commit()
	res = api.get("/admin/videos/youtube/channels", admin["token"])
	assert res.status_code == 200
	null_rows = [c for c in res.json() if c["channel_id"] == "UC1111111111111111111114"]
	assert len(null_rows) == 1
	assert null_rows[0]["channel_title"] is None


def test_m06_admin_user_public_allows_missing_and_populated_last_login_at():
	now = datetime.now(timezone.utc)
	uid = uuid4()
	without_login = AdminUserPublic.model_validate(
		{
			"id": uid,
			"full_name": "Admin One",
			"email": "a1@example.com",
			"role": "admin",
			"preferred_language": "en",
			"is_active": True,
			"created_at": now,
		}
	)
	assert without_login.last_login_at is None

	with_login = AdminUserPublic.model_validate(
		{
			"id": uid,
			"full_name": "Admin One",
			"email": "a1@example.com",
			"role": "admin",
			"preferred_language": "en",
			"is_active": True,
			"created_at": now,
			"last_login_at": now,
		}
	)
	assert with_login.last_login_at is not None


def test_m07_panda_chat_access_requested_has_preference_category_and_toggles(api):
	cat = prefs.category_of("panda_chat_access_requested")
	assert cat is not None
	assert cat.key == "mission_reviews"

	ctx = api.family_with_child()
	# Read defaults
	get_res = api.get(f"/settings/families/{ctx['family']['id']}/notification-preferences", ctx["parent"]["token"])
	assert get_res.status_code == 200
	assert get_res.json()["categories"]["mission_reviews"] is True

	# Disable mission_reviews -> mutes panda_chat_access_requested
	upd = api.patch(
		f"/settings/families/{ctx['family']['id']}/notification-preferences",
		ctx["parent"]["token"],
		{"categories": {"mission_reviews": False}},
	)
	assert upd.status_code == 200
	assert upd.json()["categories"]["mission_reviews"] is False

	# Re-read preserves updated preference
	get_res2 = api.get(f"/settings/families/{ctx['family']['id']}/notification-preferences", ctx["parent"]["token"])
	assert get_res2.json()["categories"]["mission_reviews"] is False
