"""Daily quiz: one quiz per child per family-local day, rotated through the published library.

How a day's quiz is chosen (``rank_candidates``, deterministic for a given child, day and history):

1. Eligibility is exactly the child quiz list's (``quiz_service._eligible_filters``): published, in the child's
   language (English only when that language has nothing for them), the child's age inside the quiz's age range, at
   least one question. A quiz that cannot be started again (``allow_retry`` off and already taken) is left out.
2. Freshness: unpassed quizzes never served to this child come first. While any unpassed never-served quiz remains,
   already-served unpassed quizzes come next and passed quizzes come last. Once every unpassed quiz has been
   served at least once, any never-served passed quizzes become eligible next, and once the whole eligible pool has
   been served, quizzes repeat least-recently-served first. So nothing repeats until the eligible pool is used up.
3. Within the same freshness, the child's own language comes first (the pool normally holds one language).
4. Then a subject different from the previous day's, and finally a stable per-child shuffle (a hash of child and
   quiz ids), so different children walk the library in different orders.

Storage is ``daily_quiz_assignments`` (migration 0035) with ``UNIQUE (child_id, local_date)``; inserts use
``ON CONFLICT DO NOTHING``, so the request path and the hourly ``daily-quizzes-refresh`` job can both run, any number of
times, concurrently, without ever creating a second quiz for the same day. If today's quiz stops being eligible
(unpublished, the child's age moved past it, or the child changed language) the row is locked and pointed at a new
pick, once, however many requests notice at the same time. Attempts, rewards and earlier days are never touched.

The daily quiz is taken through the normal attempt endpoints. Rewards remain the existing one-time grant per (child,
quiz), so assigning or re-serving a quiz can never pay twice.
"""

from __future__ import annotations

import hashlib
import logging
from dataclasses import dataclass
from datetime import date, datetime, timezone
from typing import Callable, Iterable
from uuid import UUID

from sqlalchemy import func
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.orm import Session

from app.db.base import get_model, has_model
from app.services import quiz_service
from app.services.timezone_service import local_today
from app.utils import utc_naive

logger = logging.getLogger(__name__)


class DailyQuizUnavailable(RuntimeError):
	"""Migration 0035 (``daily_quiz_assignments``) has not been applied to this database."""


@dataclass(frozen=True)
class Candidate:
	id: UUID
	subject: str
	language_code: str


def _stable_order(child_id, quiz_id) -> str:
	return hashlib.sha256(f"{child_id}:{quiz_id}".encode()).hexdigest()


def rank_candidates(
	candidates: Iterable[Candidate],
	*,
	child_id,
	preferred_language: str,
	last_served: dict,
	passed: set,
	previous_subject: str | None,
) -> list[Candidate]:
	"""Order eligible quizzes best-first for one child's next day (pure; see the module docstring)."""
	pool = list(candidates)
	any_unserved_unpassed = any(
		candidate.id not in passed and last_served.get(candidate.id) is None for candidate in pool
	)

	def key(candidate: Candidate):
		served_on = last_served.get(candidate.id)
		is_passed = candidate.id in passed
		if any_unserved_unpassed:
			if is_passed:
				freshness = 2
			elif served_on is not None:
				freshness = 1
			else:
				freshness = 0
		else:
			freshness = 0 if served_on is None else 1
		return (
			freshness,
			served_on or date.min,
			0 if candidate.language_code == preferred_language else 1,
			1 if previous_subject is not None and candidate.subject == previous_subject else 0,
			_stable_order(child_id, candidate.id),
		)

	return sorted(pool, key=key)


def _require_table() -> None:
	if not has_model("DailyQuizAssignment"):
		raise DailyQuizUnavailable("daily_quiz_assignments does not exist; apply migration 0035 first")


def _eligible_candidates(session: Session, child) -> list[Candidate]:
	Quiz = get_model("Quiz")
	QuizQuestion = get_model("QuizQuestion")
	QuizAttempt = get_model("QuizAttempt")
	filters = quiz_service._eligible_filters(session, child)
	if filters is None:
		return []  # no usable date of birth: the quiz list is empty too
	with_questions = session.query(QuizQuestion.quiz_id).distinct()
	rows = session.query(Quiz.id, Quiz.subject, Quiz.language_code, Quiz.allow_retry).filter(
		*filters, Quiz.id.in_(with_questions)
	)
	rows = rows.all()
	no_retry = [row.id for row in rows if not row.allow_retry]
	taken = set()
	if no_retry:
		taken = {
			quiz_id
			for (quiz_id,) in session.query(QuizAttempt.quiz_id)
			.filter(
				QuizAttempt.child_id == child.id,
				QuizAttempt.quiz_id.in_(no_retry),
				QuizAttempt.status == "submitted",
			)
			.distinct()
		}
	return [Candidate(row.id, row.subject, row.language_code) for row in rows if row.id not in taken]


def _history(session: Session, child, before: date) -> tuple[dict, set, str | None]:
	"""(last day each quiz was served before ``before``, quizzes passed, subject of the most recent day)."""
	Assignment = get_model("DailyQuizAssignment")
	QuizAttempt = get_model("QuizAttempt")
	Quiz = get_model("Quiz")
	last_served = dict(
		session.query(Assignment.quiz_id, func.max(Assignment.local_date))
		.filter(Assignment.child_id == child.id, Assignment.local_date < before)
		.group_by(Assignment.quiz_id)
		.all()
	)
	passed = {
		quiz_id
		for (quiz_id,) in session.query(QuizAttempt.quiz_id)
		.filter(
			QuizAttempt.child_id == child.id,
			QuizAttempt.status == "submitted",
			QuizAttempt.passed.is_(True),
		)
		.distinct()
	}
	previous_subject = (
		session.query(Quiz.subject)
		.join(Assignment, Assignment.quiz_id == Quiz.id)
		.filter(Assignment.child_id == child.id, Assignment.local_date < before)
		.order_by(Assignment.local_date.desc())
		.limit(1)
		.scalar()
	)
	return last_served, passed, previous_subject


def _pick(session: Session, child, local_date: date, candidates: list[Candidate]) -> Candidate | None:
	if not candidates:
		return None
	last_served, passed, previous_subject = _history(session, child, local_date)
	ranked = rank_candidates(
		candidates,
		child_id=child.id,
		preferred_language=candidates[0].language_code,  # eligible quizzes are all in one language
		last_served=last_served,
		passed=passed,
		previous_subject=previous_subject,
	)
	return ranked[0]


def ensure_daily_quiz(session: Session, child, now_utc: datetime | None = None) -> tuple[date, object | None, str]:
	"""Today's assignment for ``child``, creating it if needed. Flushes; the caller commits.

	Returns ``(local_date, assignment_or_None, outcome)``; outcome is one of ``existing``, ``created``,
	``reassigned`` or ``none_eligible`` (no published quiz fits the child's age and language today).
	"""
	_require_table()
	Assignment = get_model("DailyQuizAssignment")
	now_utc = now_utc or datetime.now(timezone.utc)
	local_date = local_today(session, child.family_id, now_utc)
	row = (
		session.query(Assignment)
		.filter(Assignment.child_id == child.id, Assignment.local_date == local_date)
		.one_or_none()
	)
	candidates = _eligible_candidates(session, child)
	if row is not None and row.quiz_id in {candidate.id for candidate in candidates}:
		return local_date, row, "existing"
	if row is not None:
		# Another request may be replacing the same row: wait for it, then look again before changing anything.
		row = session.query(Assignment).filter(Assignment.id == row.id).with_for_update().populate_existing().one()
		candidates = _eligible_candidates(session, child)
		if row.quiz_id in {candidate.id for candidate in candidates}:
			return local_date, row, "existing"

	pick = _pick(session, child, local_date, candidates)
	if pick is None:
		if row is not None:
			logger.warning("daily quiz: child=%s quiz=%s is no longer eligible and nothing replaces it", child.id, row.quiz_id)
		return local_date, None, "none_eligible"

	if row is not None:
		logger.info("daily quiz: child=%s quiz=%s no longer eligible on %s; reassigned to %s", child.id, row.quiz_id, local_date, pick.id)
		row.quiz_id = pick.id
		session.flush()
		return local_date, row, "reassigned"

	inserted = session.execute(
		pg_insert(Assignment)
		.values(
			child_id=child.id,
			family_id=child.family_id,
			local_date=local_date,
			quiz_id=pick.id,
			created_at=utc_naive(now_utc),
		)
		.on_conflict_do_nothing(constraint="uq_daily_quiz_assignments_child_date")
		.returning(Assignment.id)
	).scalar_one_or_none()
	row = (
		session.query(Assignment)
		.filter(Assignment.child_id == child.id, Assignment.local_date == local_date)
		.one()
	)
	return local_date, row, "created" if inserted is not None else "existing"


def daily_quiz_for_child(session: Session, child, now_utc: datetime | None = None) -> dict:
	"""The child endpoint: today's quiz as the normal quiz-list item (same fields), or ``None``."""
	local_date, row, outcome = ensure_daily_quiz(session, child, now_utc)
	if outcome in ("created", "reassigned"):
		session.commit()
	quiz = quiz_service.get_quiz_summary(session, child, row.quiz_id) if row is not None else None
	return {"local_date": local_date, "quiz": quiz}


def refresh_all(
	session: Session,
	*,
	limit: int | None = None,
	now_utc: datetime | None = None,
	commit_every: int = 100,
	log: Callable[[str], None] = lambda message: None,
) -> dict:
	"""Make sure every active child has today's quiz (each in their family's own day). Idempotent.

	Each child runs in its own savepoint: one failure is rolled back and counted without losing the others.
	"""
	_require_table()
	ChildProfile = get_model("ChildProfile")
	User = get_model("User")
	now_utc = now_utc or datetime.now(timezone.utc)
	query = (
		session.query(ChildProfile)
		.join(User, User.id == ChildProfile.user_id)
		.filter(ChildProfile.is_active.is_(True), User.is_active.is_(True))
		.order_by(ChildProfile.id)
	)
	if limit is not None:
		query = query.limit(limit)
	counts = {"children": 0, "created": 0, "existing": 0, "reassigned": 0, "none_eligible": 0, "failed": 0}
	for child in query.all():
		counts["children"] += 1
		try:
			with session.begin_nested():
				_, _, outcome = ensure_daily_quiz(session, child, now_utc)
			counts[outcome] += 1
		except Exception as error:  # noqa: BLE001 - one child's failure must not stop the others
			counts["failed"] += 1
			logger.exception("daily quiz refresh failed for child=%s", child.id)
			log(f"child {child.id}: FAILED ({type(error).__name__}); rolled back")
		if counts["children"] % commit_every == 0:
			session.commit()
	session.commit()
	if counts["none_eligible"]:
		logger.warning("daily quiz: %s child(ren) have no eligible published quiz today", counts["none_eligible"])
	return counts
