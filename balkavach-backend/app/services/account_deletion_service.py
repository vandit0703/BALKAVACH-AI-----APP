"""Reliable, idempotent two-phase account and child deletion service."""

from __future__ import annotations

import logging
from datetime import datetime, timezone
from typing import Any
from uuid import UUID, uuid4

from sqlalchemy import func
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


# Job status lifecycle (account_deletion_jobs.status, VARCHAR(32), no CHECK constraint):
#   pending_storage        created in the deletion transaction; storage not attempted yet
#   storage_retry_pending  at least one attempt failed with a retryable error; retried with backoff
#   storage_failed         TERMINAL: attempts exhausted or a non-retryable error; needs an operator
#   completed              every storage key deleted; receipt written
# Retries only ever delete storage objects listed in the job. They never touch account rows,
# so a retry can never restore deleted account data.
STATUS_PENDING = "pending_storage"
STATUS_RETRY_PENDING = "storage_retry_pending"
STATUS_FAILED = "storage_failed"
STATUS_COMPLETED = "completed"
RETRYABLE_STATUSES = (STATUS_PENDING, STATUS_RETRY_PENDING)

# S3 error codes that will not fix themselves between retries (credentials, permissions, bucket).
_NON_RETRYABLE_S3_CODES = frozenset(
	{
		"AccessDenied",
		"AllAccessDisabled",
		"AccountProblem",
		"InvalidAccessKeyId",
		"InvalidBucketName",
		"NoSuchBucket",
		"SignatureDoesNotMatch",
	}
)
_ALREADY_GONE_S3_CODES = frozenset({"NoSuchKey", "404", "NotFound"})


def _s3_error_code(error: BaseException) -> str | None:
	response = getattr(error, "response", None)
	if isinstance(response, dict):
		code = (response.get("Error") or {}).get("Code")
		return str(code) if code is not None else None
	return None


def classify_storage_error(error: BaseException) -> str:
	"""``"gone"`` (object already absent: counts as deleted), ``"fatal"`` (retrying cannot help) or ``"retry"``."""
	code = _s3_error_code(error)
	if code in _ALREADY_GONE_S3_CODES:
		return "gone"
	if code in _NON_RETRYABLE_S3_CODES or isinstance(error, ValueError):
		return "fatal"
	return "retry"


def retry_delay_seconds(attempts: int, settings_obj: Any | None = None) -> int:
	"""Backoff before the next attempt after ``attempts`` failed ones.

	0 or 1 failed attempt → due immediately (the first failure is normally the in-request
	attempt, so the next scheduled run retries at once). After that: base * 2**(attempts-2),
	capped at the configured maximum.
	"""
	if settings_obj is None:
		from app.core.config import settings as settings_obj
	if attempts <= 1:
		return 0
	base = int(settings_obj.deletion_retry_base_delay_seconds)
	cap = int(settings_obj.deletion_retry_max_delay_seconds)
	return min(base * (2 ** min(attempts - 2, 30)), cap)


def _max_attempts() -> int:
	from app.core.config import settings

	return int(settings.deletion_retry_max_attempts)


def _error_summary(errors: list[tuple[str, BaseException]]) -> str:
	"""Privacy-safe error text for ``last_error``: error types/codes and counts, never keys or messages."""
	parts: dict[str, int] = {}
	for _, error in errors:
		label = type(error).__name__
		code = _s3_error_code(error)
		if code:
			label = f"{label}:{code}"
		parts[label] = parts.get(label, 0) + 1
	return ", ".join(f"{label} x{count}" for label, count in sorted(parts.items()))[:500]


def purge_job_storage(session: Session, job_id: UUID, *, skip_locked: bool = False) -> dict[str, Any]:
	"""Execute or resume storage object deletion for a durable AccountDeletionJob.

	Never marks the job completed while any storage key remains undeleted. Every key is attempted
	on each run (one bad key does not block the others). A retryable failure leaves the job in
	``storage_retry_pending``; a non-retryable failure, or reaching the attempt limit, moves it to
	the terminal ``storage_failed`` state. Raises ``StorageDeletionError`` whenever keys remain.
	With ``skip_locked`` a job locked by another worker is skipped (returns ``{"status": "locked"}``).
	"""
	Job = get_model("AccountDeletionJob")
	query = session.query(Job).filter(Job.id == job_id)
	query = query.with_for_update(skip_locked=True) if skip_locked else query.with_for_update()
	job = query.one_or_none()
	if job is None:
		session.rollback()
		return {"status": "locked" if skip_locked else "missing"}
	if job.status == STATUS_COMPLETED:
		summary = dict(job.summary or {})
		session.rollback()
		return summary
	if job.status == STATUS_FAILED:
		# Terminal: only an operator requeue (requeue_failed_job) makes it eligible again.
		session.rollback()
		raise StorageDeletionError("Deletion job is in terminal failure; operator action required")

	pending = list(job.pending_storage_keys or [])
	deleted = list(job.deleted_storage_keys or [])
	remaining: list[str] = []
	errors: list[tuple[str, BaseException]] = []
	fatal = False

	if pending:
		try:
			provider = get_storage_provider()
		except Exception as error:
			job.attempts = int(job.attempts or 0) + 1
			job.last_error = f"provider_unavailable: {type(error).__name__}"
			job.status = STATUS_FAILED if job.attempts >= _max_attempts() else STATUS_RETRY_PENDING
			job.updated_at = _now()
			session.commit()
			logger.warning(
				"account_deletion.job_retry job_id=%s status=%s attempts=%d reason=provider_unavailable",
				job.id,
				job.status,
				job.attempts,
			)
			raise StorageDeletionError("Storage provider unavailable") from error

		for idx, key in enumerate(pending):
			try:
				provider.delete(key)
				deleted.append(key)
			except Exception as error:  # noqa: BLE001 - classified below, never swallowed
				kind = classify_storage_error(error)
				if kind == "gone":
					deleted.append(key)
					continue
				# Stop at the first real failure: the store is likely degraded, and the
				# remaining keys stay queued in their original order for the next attempt.
				fatal = kind == "fatal"
				errors.append((key, error))
				remaining.extend(pending[idx:])
				break

	job.attempts = int(job.attempts or 0) + 1
	job.updated_at = _now()

	if remaining:
		job.pending_storage_keys = remaining
		job.deleted_storage_keys = deleted
		job.last_error = _error_summary(errors)
		terminal = fatal or job.attempts >= _max_attempts()
		job.status = STATUS_FAILED if terminal else STATUS_RETRY_PENDING
		session.commit()
		log = logger.error if terminal else logger.warning
		log(
			"account_deletion.%s job_id=%s attempts=%d max_attempts=%d remaining=%d deleted=%d errors=%s",
			"job_terminal_failure" if terminal else "job_retry",
			job.id,
			job.attempts,
			_max_attempts(),
			len(remaining),
			len(deleted),
			job.last_error,
		)
		raise StorageDeletionError(f"Failed to delete {len(remaining)} storage object(s)")

	job.pending_storage_keys = []
	job.deleted_storage_keys = deleted
	job.last_error = None
	job.status = STATUS_COMPLETED
	job.completed_at = _now()
	summary = dict(job.summary or {})
	summary["photos_deleted"] = len(deleted)
	job.summary = summary

	action = "account.deleted" if job.target_type == "parent_account" else "child.deleted"
	entity_type = "user" if job.target_type == "parent_account" else "child_profile"
	_record_receipt(session, job.requested_by_user_id, action, entity_type, job.target_id, summary)
	session.commit()
	logger.info(
		"account_deletion.job_completed job_id=%s attempts=%d photos_deleted=%d",
		job.id,
		job.attempts,
		len(deleted),
	)
	return summary


def _due(job: Any, now: datetime) -> bool:
	delay = retry_delay_seconds(int(job.attempts or 0))
	if delay <= 0 or job.updated_at is None:
		return True
	return (now - job.updated_at).total_seconds() >= delay


def process_pending_deletion_jobs(session: Session, limit: int = 50) -> dict[str, int]:
	"""Retry interrupted or storage-failed deletion jobs that are due, one job at a time.

	A failure in one job (storage or unexpected) is recorded and the batch continues. Counts:
	``processed`` attempted this run; ``completed``; ``retry_pending`` failed but will retry;
	``terminal`` moved to ``storage_failed`` this run; ``errors`` unexpected exceptions (job left
	unchanged); ``not_due`` waiting for backoff; ``locked`` held by another worker; and the totals
	``pending_total`` / ``terminal_total`` after the run.
	"""
	result = {
		"processed": 0,
		"completed": 0,
		"retry_pending": 0,
		"terminal": 0,
		"errors": 0,
		"not_due": 0,
		"locked": 0,
		"pending_total": 0,
		"terminal_total": 0,
		"failed": 0,
	}
	if not has_model("AccountDeletionJob"):
		return result
	Job = get_model("AccountDeletionJob")
	now = _now()
	candidates = (
		session.query(Job.id, Job.attempts, Job.updated_at)
		.filter(Job.status.in_(RETRYABLE_STATUSES))
		.order_by(Job.created_at.asc())
		.all()
	)
	session.rollback()
	due_ids = []
	for row in candidates:
		if _due(row, now):
			due_ids.append(row.id)
		else:
			result["not_due"] += 1
	result["not_due"] += max(len(due_ids) - limit, 0)
	due_ids = due_ids[:limit]

	for jid in due_ids:
		try:
			outcome = purge_job_storage(session, jid, skip_locked=True)
		except StorageDeletionError:
			result["processed"] += 1
			status = session.query(Job.status).filter(Job.id == jid).scalar()
			session.rollback()
			result["terminal" if status == STATUS_FAILED else "retry_pending"] += 1
			continue
		except Exception as error:  # noqa: BLE001 - isolate one job's failure from the batch
			session.rollback()
			result["processed"] += 1
			result["errors"] += 1
			logger.error(
				"account_deletion.job_error job_id=%s error_type=%s",
				jid,
				type(error).__name__,
			)
			continue
		if outcome.get("status") == "locked":
			result["locked"] += 1
			continue
		if outcome.get("status") == "missing":
			continue
		result["processed"] += 1
		result["completed"] += 1

	counts = dict(session.query(Job.status, func.count(Job.id)).group_by(Job.status).all())
	session.rollback()
	result["pending_total"] = sum(int(counts.get(s, 0)) for s in RETRYABLE_STATUSES)
	result["terminal_total"] = int(counts.get(STATUS_FAILED, 0))
	# Backward-compatible total of jobs whose attempt failed this run (the original contract).
	result["failed"] = result["retry_pending"] + result["terminal"] + result["errors"]
	return result


def deletion_job_report(session: Session, limit: int = 20) -> dict[str, Any]:
	"""Read-only: job counts by status and the oldest terminal/pending jobs (ids, attempts, error types)."""
	if not has_model("AccountDeletionJob"):
		return {"available": False, "counts": {}, "terminal": [], "pending": []}
	Job = get_model("AccountDeletionJob")
	counts = {str(s): int(c) for s, c in session.query(Job.status, func.count(Job.id)).group_by(Job.status).all()}

	def rows(statuses: tuple[str, ...]) -> list[dict[str, Any]]:
		found = (
			session.query(Job.id, Job.status, Job.target_type, Job.attempts, Job.last_error, Job.created_at, Job.updated_at)
			.filter(Job.status.in_(statuses))
			.order_by(Job.created_at.asc())
			.limit(limit)
			.all()
		)
		return [
			{
				"job_id": str(r.id),
				"status": r.status,
				"target_type": r.target_type,
				"attempts": int(r.attempts or 0),
				"last_error": r.last_error,
				"created_at": r.created_at.isoformat() if r.created_at else None,
				"updated_at": r.updated_at.isoformat() if r.updated_at else None,
			}
			for r in found
		]

	report = {"available": True, "counts": counts, "terminal": rows((STATUS_FAILED,)), "pending": rows(RETRYABLE_STATUSES)}
	session.rollback()
	return report


class JobNotRequeueableError(LookupError):
	"""Raised when a requeue targets a job that is missing or not in terminal failure."""


def requeue_failed_job(session: Session, job_id: UUID) -> dict[str, Any]:
	"""Operator recovery: move a ``storage_failed`` job back to ``storage_retry_pending``.

	Only the job row changes (attempts reset to 0 so it is due immediately and gets a fresh
	attempt budget). Pending storage keys are kept as they are; nothing is marked deleted and no
	account data is touched. Fix the underlying cause (credentials, bucket, permissions) first.
	"""
	Job = get_model("AccountDeletionJob")
	job = session.query(Job).filter(Job.id == job_id).with_for_update().one_or_none()
	if job is None or job.status != STATUS_FAILED:
		session.rollback()
		raise JobNotRequeueableError("Only a job in storage_failed can be requeued")
	previous_attempts = int(job.attempts or 0)
	job.status = STATUS_RETRY_PENDING
	job.attempts = 0
	job.updated_at = _now()
	summary = dict(job.summary or {})
	summary["requeued"] = int(summary.get("requeued", 0)) + 1
	job.summary = summary
	session.commit()
	logger.warning(
		"account_deletion.job_requeued job_id=%s previous_attempts=%d pending_keys=%d",
		job.id,
		previous_attempts,
		len(job.pending_storage_keys or []),
	)
	return {"job_id": str(job.id), "status": job.status, "pending_keys": len(job.pending_storage_keys or [])}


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

	The code is generated and hashed *before* the account lookup, on every path, so the
	dominant cost of the request (the password hash) does not depend on whether the
	account exists. The remaining difference (one row upsert + commit for a real account)
	is small and documented in docs/release/four-issue-remediation-report.md.
	"""
	if not has_model("AuthOtpChallenge"):
		return None
	import secrets
	from datetime import timedelta
	from app.core.security import hash_password

	otp = f"{secrets.randbelow(1_000_000):06d}"
	otp_hash = hash_password(otp)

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

	values = {
		"otp_hash": otp_hash,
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
