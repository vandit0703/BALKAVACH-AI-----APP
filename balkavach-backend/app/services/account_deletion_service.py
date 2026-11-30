"""Reliable, idempotent two-phase account and child deletion service."""

from __future__ import annotations

import logging
from datetime import datetime, timezone
from typing import Any
from uuid import UUID, uuid4

from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.exceptions import APIError
from app.db.base import get_model, has_model
from app.integrations.storage import get_storage_provider
from app.utils import utc_naive

logger = logging.getLogger(__name__)


class AccountNotFoundError(LookupError):
	"""Raised when the target parent or child no longer exists or is inactive."""


class StorageDeletionError(RuntimeError):
	"""Raised when one or more storage objects could not be deleted."""


def _now() -> datetime:
	return utc_naive(datetime.now(timezone.utc))


def _delete_where(session: Session, model_name: str, *clauses) -> int:
	if not has_model(model_name):
		return 0
	model = get_model(model_name)
	return int(session.query(model).filter(*clauses).delete(synchronize_session=False) or 0)


def _delete_by_col(session: Session, model_name: str, col_names: tuple[str, ...] | str, value: UUID) -> int:
	if not has_model(model_name):
		return 0
	model = get_model(model_name)
	names = (col_names,) if isinstance(col_names, str) else col_names
	total = 0
	for col_name in names:
		col = getattr(model, col_name, None)
		if col is not None:
			total += int(session.query(model).filter(col == value).delete(synchronize_session=False) or 0)
	return total


def _clear_fk(session: Session, model_name: str, column_name: str, value: UUID) -> None:
	if not has_model(model_name):
		return
	model = get_model(model_name)
	col = getattr(model, column_name, None)
	if col is None:
		return
	session.query(model).filter(col == value).update({col: None}, synchronize_session=False)


def _tombstone_user(user: Any, now: datetime) -> None:
	user.email = f"deleted-{user.id}@deleted.invalid"
	user.full_name = "Deleted User"
	if hasattr(user, "username"):
		user.username = None
	user.phone_number = None
	if hasattr(user, "parent_pin_hash"):
		user.parent_pin_hash = None
	if hasattr(user, "email_verified_at"):
		user.email_verified_at = None
	if hasattr(user, "avatar_url"):
		user.avatar_url = None
	user.password_hash = "!"
	user.is_active = False
	if hasattr(user, "deleted_at"):
		user.deleted_at = now


def _delete_or_tombstone_user(session: Session, user_id: UUID, now: datetime) -> bool:
	"""Delete the user row if unreferenced; otherwise irreversibly tombstone it.

	Returns True if the row was physically deleted, False if tombstoned.
	"""
	User = get_model("User")
	user = session.query(User).filter(User.id == user_id).with_for_update().one_or_none()
	if user is None:
		return True

	# Clear nullable SET NULL / audit-style user references first.
	for model_name, col_name in (
		("AppSetting", "updated_by"),
		("AuthSession", "issued_by"),
		("ChildProfile", "interests_updated_by"),
		("ContentReport", "reported_by"),
		("ContentReport", "reviewed_by"),
		("PresetTask", "created_by"),
		("Quiz", "created_by"),
		("YouTubeContentReview", "reviewed_by"),
		("YouTubeTrustedChannel", "created_by"),
		("YouTubeTrustedChannel", "updated_by"),
		("YouTubeChannelDiscoveryRun", "triggered_by"),
	):
		_clear_fk(session, model_name, col_name, user_id)

	try:
		with session.begin_nested():
			session.query(User).filter(User.id == user_id).delete(synchronize_session=False)
			session.flush()
		return True
	except IntegrityError:
		_tombstone_user(user, now)
		session.flush()
		return False


def _delete_user_owned_rows(session: Session, user_id: UUID, email: str | None = None) -> None:
	_delete_by_col(session, "AuthSession", "user_id", user_id)
	_delete_by_col(session, "DeviceToken", "user_id", user_id)
	_delete_by_col(session, "Notification", ("recipient_user_id", "user_id"), user_id)
	_delete_by_col(session, "UserSetting", "user_id", user_id)
	_delete_by_col(session, "ParentEmailVerification", "user_id", user_id)
	_delete_by_col(session, "PasswordResetToken", "user_id", user_id)
	if has_model("AuthOtpChallenge"):
		Challenge = get_model("AuthOtpChallenge")
		if hasattr(Challenge, "user_id"):
			session.query(Challenge).filter(Challenge.user_id == user_id).delete(synchronize_session=False)
		if email and hasattr(Challenge, "email"):
			session.query(Challenge).filter(Challenge.email == email).delete(synchronize_session=False)
	_delete_by_col(session, "UserAdminRole", "user_id", user_id)
	_delete_by_col(session, "FamilyMember", "user_id", user_id)
	_delete_by_col(session, "ChildLinkCode", "created_by", user_id)
	_delete_by_col(session, "ConsentRecord", ("parent_user_id", "user_id"), user_id)
	if has_model("AuditLog"):
		AuditLog = get_model("AuditLog")
		session.query(AuditLog).filter(
			(AuditLog.actor_user_id == user_id) | (AuditLog.entity_id == user_id)
		).delete(synchronize_session=False)


def _delete_task_dependents(session: Session, task_ids: list[UUID]) -> None:
	if not task_ids:
		return
	if has_model("TaskSubmission"):
		TaskSubmission = get_model("TaskSubmission")
		sub_ids = [
			row[0]
			for row in session.query(TaskSubmission.id).filter(TaskSubmission.task_id.in_(task_ids)).all()
		]
		if sub_ids:
			_delete_submission_dependents(session, sub_ids)
			session.query(TaskSubmission).filter(TaskSubmission.id.in_(sub_ids)).delete(synchronize_session=False)
	if has_model("MissionVideoWatchSession"):
		MVS = get_model("MissionVideoWatchSession")
		session.query(MVS).filter(MVS.task_id.in_(task_ids)).delete(synchronize_session=False)
	if has_model("VideoAccessEntitlement"):
		VAE = get_model("VideoAccessEntitlement")
		session.query(VAE).filter(VAE.task_id.in_(task_ids)).delete(synchronize_session=False)
	if has_model("DailyMissionAssignment"):
		DMA = get_model("DailyMissionAssignment")
		if hasattr(DMA, "task_id"):
			session.query(DMA).filter(DMA.task_id.in_(task_ids)).delete(synchronize_session=False)


def _delete_submission_dependents(session: Session, submission_ids: list[UUID]) -> None:
	if not submission_ids:
		return
	_delete_where(session, "TaskReview", get_model("TaskReview").submission_id.in_(submission_ids))
	for model_name in ("StarTransaction", "XPTransaction", "VideoAccessEntitlement"):
		if has_model(model_name):
			model = get_model(model_name)
			if hasattr(model, "submission_id"):
				session.query(model).filter(model.submission_id.in_(submission_ids)).update(
					{model.submission_id: None}, synchronize_session=False
				)
	if has_model("ProofUpload"):
		ProofUpload = get_model("ProofUpload")
		session.query(ProofUpload).filter(ProofUpload.submission_id.in_(submission_ids)).update(
			{ProofUpload.submission_id: None}, synchronize_session=False
		)


def _collect_and_delete_child(session: Session, child_id: UUID, now: datetime) -> list[str]:
	"""Delete all DB rows for a single child and return proof storage keys to purge."""
	ChildProfile = get_model("ChildProfile")
	child = session.query(ChildProfile).filter(ChildProfile.id == child_id).with_for_update().one_or_none()
	if child is None:
		return []

	storage_keys: list[str] = []
	if has_model("ProofUpload"):
		ProofUpload = get_model("ProofUpload")
		proofs = (
			session.query(ProofUpload)
			.filter(ProofUpload.child_id == child_id)
			.with_for_update()
			.all()
		)
		storage_keys.extend(p.storage_key for p in proofs if p.storage_key)
		session.query(ProofUpload).filter(ProofUpload.child_id == child_id).delete(synchronize_session=False)

	# Tasks assigned exclusively to this child
	if has_model("Task"):
		Task = get_model("Task")
		if hasattr(Task, "assigned_child_id"):
			child_task_ids = [
				row[0] for row in session.query(Task.id).filter(Task.assigned_child_id == child_id).all()
			]
			if child_task_ids:
				_delete_task_dependents(session, child_task_ids)
				session.query(Task).filter(Task.id.in_(child_task_ids)).delete(synchronize_session=False)

	# Child's submissions (for shared/family tasks)
	if has_model("TaskSubmission"):
		TaskSubmission = get_model("TaskSubmission")
		sub_ids = [
			row[0] for row in session.query(TaskSubmission.id).filter(TaskSubmission.child_id == child_id).all()
		]
		if sub_ids:
			_delete_submission_dependents(session, sub_ids)
			session.query(TaskSubmission).filter(TaskSubmission.id.in_(sub_ids)).delete(synchronize_session=False)

	# Quizzes
	if has_model("QuizAttempt"):
		QuizAttempt = get_model("QuizAttempt")
		attempt_ids = [
			row[0] for row in session.query(QuizAttempt.id).filter(QuizAttempt.child_id == child_id).all()
		]
		if attempt_ids and has_model("QuizAttemptAnswer"):
			QAA = get_model("QuizAttemptAnswer")
			session.query(QAA).filter(QAA.attempt_id.in_(attempt_ids)).delete(synchronize_session=False)
		session.query(QuizAttempt).filter(QuizAttempt.child_id == child_id).delete(synchronize_session=False)
	_delete_where(session, "QuizRewardGrant", get_model("QuizRewardGrant").child_id == child_id)

	# Ledgers, video, missions, rewards, consents, progress
	for model_name in (
		"StarTransaction",
		"XPTransaction",
		"VideoAccessEntitlement",
		"MissionVideoWatchSession",
		"VideoWatchSession",
		"VideoPlayTicket",
		"ChildVideoWatchHistory",
		"ChildVideoDailyUsage",
		"DailyMissionAssignment",
		"RedemptionRequest",
		"ConsentRecord",
		"ChildLinkCode",
		"ChildActivityDay",
		"ChildProgress",
		"ChildStreak",
		"ChildBadge",
	):
		if has_model(model_name):
			model = get_model(model_name)
			if hasattr(model, "child_id"):
				session.query(model).filter(model.child_id == child_id).delete(synchronize_session=False)

	if has_model("AuditLog"):
		AuditLog = get_model("AuditLog")
		session.query(AuditLog).filter(AuditLog.entity_id == child_id).delete(synchronize_session=False)

	child_user_id = child.user_id
	session.query(ChildProfile).filter(ChildProfile.id == child_id).delete(synchronize_session=False)

	child_email = None
	if has_model("User"):
		cu = session.query(get_model("User")).filter(get_model("User").id == child_user_id).one_or_none()
		if cu is not None:
			child_email = cu.email
	_delete_user_owned_rows(session, child_user_id, email=child_email)
	_delete_or_tombstone_user(session, child_user_id, now)
	return storage_keys


def _collect_and_delete_family(session: Session, family_id: UUID, now: datetime) -> tuple[list[str], int]:
	"""Delete an entire family (when no active parent remains) and return (storage_keys, children_deleted)."""
	ChildProfile = get_model("ChildProfile")
	child_ids = sorted(
		[row[0] for row in session.query(ChildProfile.id).filter(ChildProfile.family_id == family_id).all()],
		key=str,
	)
	storage_keys: list[str] = []
	for cid in child_ids:
		storage_keys.extend(_collect_and_delete_child(session, cid, now))

	if has_model("ProofUpload"):
		ProofUpload = get_model("ProofUpload")
		rem_proofs = (
			session.query(ProofUpload)
			.filter(ProofUpload.family_id == family_id)
			.with_for_update()
			.all()
		)
		storage_keys.extend(p.storage_key for p in rem_proofs if p.storage_key)
		session.query(ProofUpload).filter(ProofUpload.family_id == family_id).delete(synchronize_session=False)

	if has_model("Task"):
		Task = get_model("Task")
		task_ids = [row[0] for row in session.query(Task.id).filter(Task.family_id == family_id).all()]
		if task_ids:
			_delete_task_dependents(session, task_ids)
			session.query(Task).filter(Task.id.in_(task_ids)).delete(synchronize_session=False)

	if has_model("Reward"):
		Reward = get_model("Reward")
		reward_ids = [row[0] for row in session.query(Reward.id).filter(Reward.family_id == family_id).all()]
		if reward_ids and has_model("RedemptionRequest"):
			RR = get_model("RedemptionRequest")
			session.query(RR).filter(RR.reward_id.in_(reward_ids)).delete(synchronize_session=False)
		session.query(Reward).filter(Reward.family_id == family_id).delete(synchronize_session=False)

	for model_name in (
		"DailyMissionAssignment",
		"ConsentRecord",
		"ChildLinkCode",
		"FamilySetting",
		"FamilyMember",
	):
		if has_model(model_name):
			model = get_model(model_name)
			if hasattr(model, "family_id"):
				session.query(model).filter(model.family_id == family_id).delete(synchronize_session=False)

	if has_model("AuditLog"):
		AuditLog = get_model("AuditLog")
		session.query(AuditLog).filter(AuditLog.entity_id == family_id).delete(synchronize_session=False)

	Family = get_model("Family")
	session.query(Family).filter(Family.id == family_id).delete(synchronize_session=False)
	return storage_keys, len(child_ids)


def _record_receipt(session: Session, actor_id: UUID, action: str, entity_type: str, entity_id: UUID, summary: dict) -> None:
	if not has_model("AuditLog"):
		return
	AuditLog = get_model("AuditLog")
	try:
		with session.begin_nested():
			session.add(
				AuditLog(
					actor_user_id=actor_id,
					action=action,
					entity_type=entity_type,
					entity_id=entity_id,
					details=summary,
					created_at=_now(),
				)
			)
			session.flush()
	except IntegrityError:
		logger.warning("Could not write audit receipt with actor_user_id=%s", actor_id)


def purge_job_storage(session: Session, job_id: UUID) -> dict[str, Any]:
	"""Execute or resume storage object deletion for a durable AccountDeletionJob.

	Never marks the job completed while any storage key remains undeleted.
	"""
	Job = get_model("AccountDeletionJob")
	job = session.query(Job).filter(Job.id == job_id).with_for_update().one_or_none()
	if job is None:
		return {"status": "missing"}
	if job.status == "completed":
		return dict(job.summary or {})

	pending = list(job.pending_storage_keys or [])
	deleted = list(job.deleted_storage_keys or [])
	remaining: list[str] = []
	errors: list[str] = []

	if pending:
		try:
			provider = get_storage_provider()
		except Exception as error:
			job.attempts = int(job.attempts or 0) + 1
			job.last_error = str(error)[:500]
			job.status = "storage_retry_pending"
			job.updated_at = _now()
			session.commit()
			raise StorageDeletionError("Storage provider unavailable") from error

		for idx, key in enumerate(pending):
			try:
				provider.delete(key)
				deleted.append(key)
			except Exception as error:
				errors.append(f"{key}: {error}")
				remaining.extend(pending[idx:])
				break

	job.attempts = int(job.attempts or 0) + 1
	job.updated_at = _now()

	if remaining:
		job.pending_storage_keys = remaining
		job.deleted_storage_keys = deleted
		job.last_error = "; ".join(errors)[:500]
		job.status = "storage_retry_pending"
		session.commit()
		raise StorageDeletionError(f"Failed to delete {len(remaining)} storage object(s)")

	job.pending_storage_keys = []
	job.deleted_storage_keys = deleted
	job.last_error = None
	job.status = "completed"
	job.completed_at = _now()
	summary = dict(job.summary or {})
	summary["photos_deleted"] = len(deleted)
	job.summary = summary

	action = "account.deleted" if job.target_type == "parent_account" else "child.deleted"
	entity_type = "user" if job.target_type == "parent_account" else "child_profile"
	_record_receipt(session, job.requested_by_user_id, action, entity_type, job.target_id, summary)
	session.commit()
	return summary


def process_pending_deletion_jobs(session: Session, limit: int = 50) -> dict[str, int]:
	"""Retry any interrupted or storage-failed deletion jobs."""
	if not has_model("AccountDeletionJob"):
		return {"processed": 0, "completed": 0, "failed": 0}
	Job = get_model("AccountDeletionJob")
	job_ids = [
		row[0]
		for row in session.query(Job.id)
		.filter(Job.status.in_(("pending_storage", "storage_retry_pending")))
		.order_by(Job.created_at.asc())
		.limit(limit)
		.all()
	]
	completed = 0
	failed = 0
	for jid in job_ids:
		try:
			purge_job_storage(session, jid)
			completed += 1
		except StorageDeletionError:
			failed += 1
	return {"processed": len(job_ids), "completed": completed, "failed": failed}


def delete_parent_account(session: Session, parent_id: UUID) -> dict[str, Any]:
	"""Permanently delete a parent account, leaving shared families intact or deleting sole families."""
	User = get_model("User")
	Family = get_model("Family")
	FamilyMember = get_model("FamilyMember")
	now = _now()

	# Lock parent's families in deterministic UUID order first to prevent deadlocks.
	family_ids = sorted(
		[
			row[0]
			for row in session.query(FamilyMember.family_id)
			.filter(FamilyMember.user_id == parent_id, FamilyMember.is_active.is_(True))
			.all()
		],
		key=str,
	)
	if family_ids:
		session.query(Family).filter(Family.id.in_(family_ids)).order_by(Family.id.asc()).with_for_update().all()

	parent = (
		session.query(User)
		.filter(User.id == parent_id, User.is_active.is_(True))
		.with_for_update()
		.one_or_none()
	)
	if parent is None:
		raise AccountNotFoundError("Account not found")

	parent_email = parent.email
	all_storage_keys: list[str] = []
	families_deleted = 0
	children_deleted = 0
	families_preserved = 0

	for fid in family_ids:
		other_active_parent = (
			session.query(FamilyMember.id)
			.join(User, User.id == FamilyMember.user_id)
			.filter(
				FamilyMember.family_id == fid,
				FamilyMember.user_id != parent_id,
				User.role == "parent",
				FamilyMember.is_active.is_(True),
				User.is_active.is_(True),
			)
			.first()
		)
		if other_active_parent is not None:
			families_preserved += 1
			continue
		keys, c_count = _collect_and_delete_family(session, fid, now)
		all_storage_keys.extend(keys)
		families_deleted += 1
		children_deleted += c_count

	_delete_user_owned_rows(session, parent_id, email=parent_email)
	_delete_or_tombstone_user(session, parent_id, now)

	dedup_keys = list(dict.fromkeys(all_storage_keys))
	summary = {
		"families_deleted": families_deleted,
		"families_preserved": families_preserved,
		"children_deleted": children_deleted,
		"photos_queued": len(dedup_keys),
	}

	if has_model("AccountDeletionJob"):
		Job = get_model("AccountDeletionJob")
		job = Job(
			id=uuid4(),
			target_type="parent_account",
			target_id=parent_id,
			requested_by_user_id=parent_id,
			status="pending_storage",
			pending_storage_keys=dedup_keys,
			deleted_storage_keys=[],
			summary=summary,
			attempts=0,
			created_at=now,
			updated_at=now,
		)
		session.add(job)
		session.commit()
		try:
			return purge_job_storage(session, job.id)
		except StorageDeletionError as error:
			raise APIError(
				503,
				"deletion_incomplete",
				"Account data was removed, but some stored photos could not be deleted yet. Cleanup will retry.",
			) from error

	# Fallback if AccountDeletionJob migration is not present
	try:
		provider = get_storage_provider()
		for key in dedup_keys:
			provider.delete(key)
	except Exception as error:
		session.rollback()
		raise APIError(503, "deletion_incomplete", "Storage deletion failed") from error
	_record_receipt(session, parent_id, "account.deleted", "user", parent_id, summary)
	session.commit()
	return summary


def delete_child_profile(session: Session, family_id: UUID, child_id: UUID, parent_id: UUID) -> dict[str, Any]:
	"""Permanently delete a child profile and all associated data and proof photos."""
	User = get_model("User")
	Family = get_model("Family")
	FamilyMember = get_model("FamilyMember")
	ChildProfile = get_model("ChildProfile")
	now = _now()

	session.query(Family).filter(Family.id == family_id).with_for_update().one_or_none()
	membership = (
		session.query(FamilyMember.id)
		.join(User, User.id == FamilyMember.user_id)
		.filter(
			FamilyMember.family_id == family_id,
			FamilyMember.user_id == parent_id,
			User.role == "parent",
			FamilyMember.is_active.is_(True),
		)
		.first()
	)
	if membership is None:
		raise AccountNotFoundError("Child profile not found")

	child = (
		session.query(ChildProfile)
		.filter(ChildProfile.id == child_id, ChildProfile.family_id == family_id)
		.with_for_update()
		.one_or_none()
	)
	if child is None:
		raise AccountNotFoundError("Child profile not found")

	storage_keys = list(dict.fromkeys(_collect_and_delete_child(session, child_id, now)))
	summary = {
		"family_id": str(family_id),
		"children_deleted": 1,
		"photos_queued": len(storage_keys),
	}

	if has_model("AccountDeletionJob"):
		Job = get_model("AccountDeletionJob")
		job = Job(
			id=uuid4(),
			target_type="child_profile",
			target_id=child_id,
			requested_by_user_id=parent_id,
			status="pending_storage",
			pending_storage_keys=storage_keys,
			deleted_storage_keys=[],
			summary=summary,
			attempts=0,
			created_at=now,
			updated_at=now,
		)
		session.add(job)
		session.commit()
		try:
			return purge_job_storage(session, job.id)
		except StorageDeletionError as error:
			raise APIError(
				503,
				"deletion_incomplete",
				"Child data was removed, but some stored photos could not be deleted yet. Cleanup will retry.",
			) from error

	try:
		provider = get_storage_provider()
		for key in storage_keys:
			provider.delete(key)
	except Exception as error:
		session.rollback()
		raise APIError(503, "deletion_incomplete", "Storage deletion failed") from error
	_record_receipt(session, parent_id, "child.deleted", "child_profile", child_id, summary)
	session.commit()
	return summary


DELETE_OTP_PURPOSE = "account_delete"
DELETE_OTP_EXPIRY_MINUTES = 15
DELETE_OTP_MAX_ATTEMPTS = 5
DELETE_OTP_RESEND_COOLDOWN_SECONDS = 60


def issue_deletion_code(session: Session, email: str) -> tuple[str, str] | None:
	"""Create (or replace) a one-time deletion code for an active parent.

	Returns None for unknown/inactive emails or during resend cooldown so callers
	always return the same generic 202 response without leaking account existence.
	"""
	if not has_model("AuthOtpChallenge"):
		return None
	import secrets
	from datetime import timedelta
	from app.core.security import hash_password

	User = get_model("User")
	Challenge = get_model("AuthOtpChallenge")
	normalized = email.strip().lower()
	user = (
		session.query(User)
		.filter(User.email == normalized, User.role == "parent", User.is_active.is_(True))
		.with_for_update()
		.one_or_none()
	)
	if user is None:
		return None

	now = datetime.now(timezone.utc)
	session.query(Challenge).filter(
		Challenge.user_id == user.id,
		Challenge.purpose == DELETE_OTP_PURPOSE,
		Challenge.consumed_at.is_not(None),
	).delete(synchronize_session=False)

	row = (
		session.query(Challenge)
		.filter(
			Challenge.user_id == user.id,
			Challenge.purpose == DELETE_OTP_PURPOSE,
			Challenge.consumed_at.is_(None),
		)
		.with_for_update()
		.one_or_none()
	)
	if row is not None and (now - row.last_sent_at).total_seconds() < DELETE_OTP_RESEND_COOLDOWN_SECONDS:
		return None

	otp = f"{secrets.randbelow(1_000_000):06d}"
	values = {
		"otp_hash": hash_password(otp),
		"expires_at": now + timedelta(minutes=DELETE_OTP_EXPIRY_MINUTES),
		"attempts": 0,
		"last_sent_at": now,
	}
	if row is None:
		session.add(Challenge(user_id=user.id, purpose=DELETE_OTP_PURPOSE, **values))
	else:
		for field, value in values.items():
			setattr(row, field, value)
	session.commit()
	return str(user.email), otp


def confirm_deletion_with_code(session: Session, email: str, otp: str) -> dict[str, Any]:
	"""Verify a deletion OTP and execute permanent parent account deletion."""
	from app.core.security import verify_password
	from app.services.auth_service import _dummy_password_hash

	if not has_model("AuthOtpChallenge"):
		raise APIError(503, "deletion_unavailable", "Account deletion verification is not configured")

	User = get_model("User")
	Challenge = get_model("AuthOtpChallenge")
	normalized = email.strip().lower()
	user = (
		session.query(User)
		.filter(User.email == normalized, User.role == "parent", User.is_active.is_(True))
		.with_for_update()
		.one_or_none()
	)
	row = (
		session.query(Challenge)
		.filter(
			Challenge.user_id == user.id,
			Challenge.purpose == DELETE_OTP_PURPOSE,
			Challenge.consumed_at.is_(None),
		)
		.with_for_update()
		.one_or_none()
		if user is not None
		else None
	)
	now = datetime.now(timezone.utc)
	if row is None or row.expires_at <= now or row.attempts >= DELETE_OTP_MAX_ATTEMPTS:
		verify_password(otp, _dummy_password_hash())
		raise APIError(400, "invalid_deletion_code", "The verification code is invalid or has expired.")
	if not verify_password(otp, row.otp_hash):
		row.attempts += 1
		if row.attempts >= DELETE_OTP_MAX_ATTEMPTS:
			row.consumed_at = now
		session.commit()
		raise APIError(400, "invalid_deletion_code", "The verification code is invalid or has expired.")

	row.consumed_at = now
	session.flush()
	return delete_parent_account(session, user.id)
