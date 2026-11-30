"""Bounded retry policy, terminal failure, isolation and CLI behaviour of deletion cleanup jobs.

Job rows are inserted directly (``account_deletion_jobs`` has no foreign keys) with a fake storage
provider, so these tests exercise only the retry machinery. Tests without the ``api`` fixture need
no database.
"""

from __future__ import annotations

import contextlib
import logging
from datetime import datetime, timedelta, timezone
from types import SimpleNamespace
from uuid import UUID, uuid4

import pytest

from app import cli
from app.core.config import settings
from app.core.exceptions import APIError
from app.db.base import get_model
from app.integrations import storage as storage_mod
from app.services import account_deletion_service as svc


class _S3Error(Exception):
	"""Mimics botocore.ClientError's ``response`` shape without importing boto."""

	def __init__(self, code: str) -> None:
		super().__init__(f"An error occurred ({code})")
		self.response = {"Error": {"Code": code}}


class FakeStore:
	"""Records deletes; ``failures[key]`` is a list of exceptions raised on successive calls."""

	def __init__(self, failures: dict[str, list[BaseException]] | None = None) -> None:
		self.failures = {key: list(errors) for key, errors in (failures or {}).items()}
		self.deleted: list[str] = []
		self.calls: list[str] = []

	def delete(self, key: str) -> None:
		self.calls.append(key)
		queue = self.failures.get(key)
		if queue:
			error = queue.pop(0) if len(queue) > 1 else queue[0]
			if error is not None:
				raise error
		self.deleted.append(key)


def _now() -> datetime:
	return datetime.now(timezone.utc).replace(tzinfo=None)


def _job(api, keys: list[str], *, status: str = "pending_storage", attempts: int = 0, age_seconds: int = 0) -> UUID:
	Job = get_model("AccountDeletionJob")
	stamp = _now() - timedelta(seconds=age_seconds)
	job = Job(
		id=uuid4(),
		target_type="parent_account",
		target_id=uuid4(),
		requested_by_user_id=uuid4(),
		status=status,
		pending_storage_keys=list(keys),
		deleted_storage_keys=[],
		summary={"photos_queued": len(keys)},
		attempts=attempts,
		created_at=stamp,
		updated_at=stamp,
	)
	api.session.add(job)
	api.session.commit()
	return job.id


def _load(api, job_id: UUID):
	api.session.expire_all()
	return api.session.query(get_model("AccountDeletionJob")).filter_by(id=job_id).one()


def _use(monkeypatch, store) -> None:
	monkeypatch.setattr(svc, "get_storage_provider", lambda: store)


def _factory(api):
	return lambda: contextlib.nullcontext(api.session)


# ---------------------------------------------------------------- pure (no database)


def test_retry_delay_schedule_is_bounded_and_first_retry_is_immediate():
	cfg = SimpleNamespace(deletion_retry_base_delay_seconds=300, deletion_retry_max_delay_seconds=21_600)
	assert [svc.retry_delay_seconds(n, cfg) for n in range(0, 11)] == [
		0,
		0,
		300,
		600,
		1200,
		2400,
		4800,
		9600,
		19_200,
		21_600,
		21_600,
	]
	assert svc.retry_delay_seconds(10_000, cfg) == 21_600


def test_storage_errors_are_classified():
	assert svc.classify_storage_error(RuntimeError("S3 503 SlowDown")) == "retry"
	assert svc.classify_storage_error(TimeoutError()) == "retry"
	assert svc.classify_storage_error(_S3Error("InternalError")) == "retry"
	assert svc.classify_storage_error(_S3Error("AccessDenied")) == "fatal"
	assert svc.classify_storage_error(_S3Error("NoSuchBucket")) == "fatal"
	assert svc.classify_storage_error(ValueError("Invalid storage key")) == "fatal"
	assert svc.classify_storage_error(_S3Error("NoSuchKey")) == "gone"


@pytest.mark.parametrize(
	"argv",
	[
		["deletion-retry", "--limit", "0"],
		["deletion-retry", "--limit", "501"],
		["deletion-retry", "--limit", "abc"],
		["deletion-requeue", "not-a-uuid"],
		["deletion-requeue"],
		["deletion-report", "--limit", "0"],
	],
)
def test_invalid_cli_arguments_exit_2(argv):
	with pytest.raises(SystemExit) as raised:
		cli.main(argv)
	assert raised.value.code == 2


def test_cli_exits_2_without_touching_jobs_when_storage_is_not_configured(monkeypatch, capsys):
	def broken():
		raise APIError(503, "storage_unavailable", "Photo storage is not configured")

	monkeypatch.setattr(storage_mod, "get_storage_provider", broken)

	def no_db():
		raise AssertionError("the database must not be opened when storage is misconfigured")

	assert cli._deletion_retry(no_db, 50) == 2
	assert "no job was attempted" in capsys.readouterr().err


# ---------------------------------------------------------------- database-backed


def test_transient_failure_then_success(api, monkeypatch):
	store = FakeStore({"proofs/b.png": [RuntimeError("S3 503 SlowDown"), None]})
	_use(monkeypatch, store)
	job_id = _job(api, ["proofs/a.png", "proofs/b.png"])

	first = svc.process_pending_deletion_jobs(api.session)
	assert (first["processed"], first["retry_pending"], first["completed"]) == (1, 1, 0)
	job = _load(api, job_id)
	assert job.status == "storage_retry_pending"
	assert job.attempts == 1
	assert job.pending_storage_keys == ["proofs/b.png"]
	assert job.deleted_storage_keys == ["proofs/a.png"]

	second = svc.process_pending_deletion_jobs(api.session)
	assert (second["processed"], second["completed"], second["pending_total"]) == (1, 1, 0)
	job = _load(api, job_id)
	assert job.status == "completed"
	assert job.pending_storage_keys == []
	assert sorted(job.deleted_storage_keys) == ["proofs/a.png", "proofs/b.png"]
	assert job.summary["photos_deleted"] == 2


def test_max_attempts_moves_job_to_terminal_and_keeps_keys(api, monkeypatch):
	monkeypatch.setattr(settings, "deletion_retry_max_attempts", 3)
	monkeypatch.setattr(settings, "deletion_retry_base_delay_seconds", 0)
	store = FakeStore({"proofs/x.png": [RuntimeError("connection reset")]})
	_use(monkeypatch, store)
	job_id = _job(api, ["proofs/x.png"])

	outcomes = [svc.process_pending_deletion_jobs(api.session) for _ in range(3)]
	assert [o["retry_pending"] for o in outcomes] == [1, 1, 0]
	assert outcomes[-1]["terminal"] == 1
	job = _load(api, job_id)
	assert job.status == "storage_failed"
	assert job.attempts == 3
	assert job.pending_storage_keys == ["proofs/x.png"]
	assert job.completed_at is None

	# Terminal jobs are never picked up again automatically.
	calls = len(store.calls)
	after = svc.process_pending_deletion_jobs(api.session)
	assert after["processed"] == 0
	assert after["terminal_total"] == 1
	assert len(store.calls) == calls
	assert _load(api, job_id).status == "storage_failed"


def test_non_retryable_error_is_terminal_at_once_and_error_text_is_privacy_safe(api, monkeypatch, caplog):
	store = FakeStore({"families/f1/child-secret.png": [_S3Error("AccessDenied")]})
	_use(monkeypatch, store)
	job_id = _job(api, ["families/f1/child-secret.png"])

	with caplog.at_level(logging.INFO, logger="app.services.account_deletion_service"):
		result = svc.process_pending_deletion_jobs(api.session)
	assert result["terminal"] == 1
	job = _load(api, job_id)
	assert job.status == "storage_failed"
	assert job.attempts == 1
	assert "AccessDenied" in job.last_error
	assert "child-secret" not in job.last_error
	assert "child-secret" not in caplog.text
	assert "account_deletion.job_terminal_failure" in caplog.text


def test_object_already_missing_counts_as_deleted(api, monkeypatch):
	store = FakeStore({"proofs/gone.png": [_S3Error("NoSuchKey")]})
	_use(monkeypatch, store)
	job_id = _job(api, ["proofs/gone.png", "proofs/here.png"])

	result = svc.process_pending_deletion_jobs(api.session)
	assert result["completed"] == 1
	assert _load(api, job_id).status == "completed"


def test_one_failing_job_does_not_stop_the_batch(api, monkeypatch):
	store = FakeStore({"proofs/bad.png": [RuntimeError("S3 500")]})
	_use(monkeypatch, store)
	bad = _job(api, ["proofs/bad.png"], age_seconds=30)
	broken = _job(api, ["proofs/receipt.png"], age_seconds=20)
	good = _job(api, ["proofs/good.png"], age_seconds=10)

	broken_target = _load(api, broken).target_id
	api.session.rollback()
	real_receipt = svc._record_receipt

	def receipt(session, actor_id, action, entity_type, entity_id, summary):
		if entity_id == broken_target:
			raise KeyError("unexpected bug while writing the receipt")
		return real_receipt(session, actor_id, action, entity_type, entity_id, summary)

	monkeypatch.setattr(svc, "_record_receipt", receipt)

	result = svc.process_pending_deletion_jobs(api.session)
	assert result["processed"] == 3
	assert result["retry_pending"] == 1
	assert result["errors"] == 1
	assert result["completed"] == 1
	assert _load(api, bad).status == "storage_retry_pending"
	assert _load(api, broken).status == "pending_storage"  # rolled back, retried on the next run
	assert _load(api, good).status == "completed"


def test_repeated_execution_is_idempotent(api, monkeypatch):
	store = FakeStore()
	_use(monkeypatch, store)
	job_id = _job(api, ["proofs/one.png"])

	assert svc.process_pending_deletion_jobs(api.session)["completed"] == 1
	summary = dict(_load(api, job_id).summary)
	calls = len(store.calls)
	for _ in range(3):
		again = svc.process_pending_deletion_jobs(api.session)
		assert again["processed"] == 0
	assert len(store.calls) == calls
	job = _load(api, job_id)
	assert job.status == "completed"
	assert dict(job.summary) == summary
	# Direct re-purge of a completed job is a no-op that returns the stored summary.
	assert svc.purge_job_storage(api.session, job_id) == summary


def test_jobs_wait_for_backoff(api, monkeypatch):
	monkeypatch.setattr(settings, "deletion_retry_base_delay_seconds", 300)
	store = FakeStore()
	_use(monkeypatch, store)
	waiting = _job(api, ["proofs/w.png"], status="storage_retry_pending", attempts=3, age_seconds=60)
	due = _job(api, ["proofs/d.png"], status="storage_retry_pending", attempts=3, age_seconds=601)

	result = svc.process_pending_deletion_jobs(api.session)
	assert result["not_due"] == 1
	assert result["completed"] == 1
	assert _load(api, waiting).status == "storage_retry_pending"
	assert _load(api, due).status == "completed"


def test_operator_requeue_of_terminal_job(api, monkeypatch):
	monkeypatch.setattr(settings, "deletion_retry_base_delay_seconds", 300)
	job_id = _job(api, ["proofs/r.png"], status="storage_failed", attempts=10)
	other = _job(api, ["proofs/o.png"], status="storage_retry_pending", attempts=1)

	with pytest.raises(svc.JobNotRequeueableError):
		svc.requeue_failed_job(api.session, other)
	with pytest.raises(svc.JobNotRequeueableError):
		svc.requeue_failed_job(api.session, uuid4())

	result = svc.requeue_failed_job(api.session, job_id)
	assert result["status"] == "storage_retry_pending"
	job = _load(api, job_id)
	assert (job.status, job.attempts, job.pending_storage_keys) == ("storage_retry_pending", 0, ["proofs/r.png"])
	assert job.summary["requeued"] == 1

	_use(monkeypatch, FakeStore())
	svc.process_pending_deletion_jobs(api.session)
	assert _load(api, job_id).status == "completed"


def test_cli_exit_codes(api, monkeypatch, capsys):
	monkeypatch.setattr(storage_mod, "get_storage_provider", lambda: FakeStore())
	factory = _factory(api)

	# Nothing to do -> 0
	assert cli._deletion_retry(factory, 50) == 0

	# Everything succeeds -> 0
	_use(monkeypatch, FakeStore())
	_job(api, ["proofs/ok.png"])
	assert cli._deletion_retry(factory, 50) == 0
	out = capsys.readouterr().out
	assert "completed=1" in out and "terminal_total=0" in out

	# A retryable failure this run -> 1
	_use(monkeypatch, FakeStore({"proofs/flaky.png": [RuntimeError("S3 503")]}))
	flaky = _job(api, ["proofs/flaky.png"])
	assert cli._deletion_retry(factory, 50) == 1
	assert "retry_pending=1" in capsys.readouterr().out

	# Recovered, but an older terminal job still exists -> 1 until an operator acts
	_use(monkeypatch, FakeStore())
	_job(api, ["proofs/stuck.png"], status="storage_failed", attempts=10)
	assert cli._deletion_retry(factory, 50) == 1
	assert _load(api, flaky).status == "completed"
	assert "terminal_total=1" in capsys.readouterr().out

	# Report is read-only JSON and flags terminal jobs with exit 1
	assert cli._deletion_report(factory, 20) == 1
	report = capsys.readouterr().out
	assert '"storage_failed": 1' in report
	assert "stuck.png" not in report  # keys are never printed


def test_in_request_fatal_storage_error_is_terminal_but_account_stays_deleted(api, monkeypatch):
	"""The in-request attempt classifies errors too; the API still answers deletion_incomplete,
	the account rows are gone and sessions are revoked."""
	from tests.harness import PASSWORD

	ctx = api.family_with_child()
	child_session = api.post(f"/auth/children/{ctx['child']['id']}/session", ctx["parent"]["token"]).json()
	upload = api.client.post(
		"/api/v1/uploads/task-proofs",
		headers={"Authorization": f"Bearer {child_session['access_token']}"},
		files={"file": ("proof.png", _png(), "image/png")},
	)
	assert upload.status_code == 201, upload.text

	class DeniedStore:
		def delete(self, key):
			raise _S3Error("AccessDenied")

	_use(monkeypatch, DeniedStore())
	res = api.client.request(
		"DELETE",
		"/api/v1/auth/account",
		headers={"Authorization": f"Bearer {ctx['parent']['token']}"},
		json={"password": PASSWORD},
	)
	assert res.status_code == 503
	assert res.json()["error"]["code"] == "deletion_incomplete"
	api.session.expire_all()
	Job = get_model("AccountDeletionJob")
	job = api.session.query(Job).filter(Job.target_id == UUID(ctx["parent"]["id"])).one()
	assert job.status == "storage_failed"
	assert len(job.pending_storage_keys) == 1
	assert api.get("/auth/me", ctx["parent"]["token"]).status_code == 401
	assert api.get("/auth/me", child_session["access_token"]).status_code == 401


def _png() -> bytes:
	import io

	from PIL import Image

	buf = io.BytesIO()
	Image.new("RGB", (8, 8), color=(10, 20, 30)).save(buf, format="PNG")
	return buf.getvalue()
