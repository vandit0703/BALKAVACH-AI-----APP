"""Validation and batched, idempotent seeding of the full quiz library (``seed-quizzes --pack library``).

Built on the original pack's code (``quiz_seed_service``): every entry is first validated by ``QuizWrite`` exactly as
before, ids are the same UUID5s (``quiz_uuid``), and rows are compared and written with the same helpers. On top of
that this module adds the library-wide checks (counts, translations, duplicates) and safer writing:

* Nothing is written unless the whole library validates.
* Quizzes are written in batches, one transaction per batch. A failing batch is rolled back completely and the run
  stops; earlier batches stay committed and a rerun skips them (each quiz is matched by its deterministic id).
* A quiz that already exists is never deleted. It is left exactly as it is when children have attempted it and its
  questions differ (attempts, answers and reward grants are untouched), or when an administrator has created,
  edited, published or unpublished it in the admin panel (any ``quiz.*`` audit record).
* Quizzes are created unpublished unless ``publish=True``.
"""

from __future__ import annotations

import re
import unicodedata
from collections import Counter, defaultdict
from datetime import datetime, timezone
from typing import Callable, Iterable

from sqlalchemy.orm import Session

from app.content.quizzes import quiz_uuid
from app.content.quizzes.library._build import TRUE_FALSE_LABELS
from app.db.base import get_model
from app.schemas.quiz import QuizWrite
from app.services.quiz_seed_service import (
	_METADATA_FIELDS,
	_metadata_matches,
	_questions_match,
	validate_quiz_pack,
)
from app.services.quiz_service import replace_questions
from app.utils import utc_naive

LANGUAGES = ("en", "hi", "gu")
QUESTIONS_PER_QUIZ = 10
# A translation must keep everything that decides difficulty and reward identical to the English version.
_PARITY_FIELDS = (
	"subject",
	"difficulty",
	"age_min",
	"age_max",
	"pass_percent",
	"star_reward",
	"xp_reward",
	"allow_retry",
)
# Unicode blocks: the Hindi and Gujarati versions must actually be written in their scripts.
_SCRIPT = {"hi": ("ऀ", "ॿ"), "gu": ("઀", "૿")}
_DIFFICULTY_TARGET = {"easy": (0.35, 0.45), "medium": (0.35, 0.45), "hard": (0.15, 0.25)}
_ADMIN_ACTIONS = ("quiz.created", "quiz.updated", "quiz.published", "quiz.unpublished")
DEFAULT_BATCH_SIZE = 50


def _now() -> datetime:
	return utc_naive(datetime.now(timezone.utc))


def _normalized(text: str) -> str:
	"""Case-, space- and punctuation-insensitive form used to detect the same question asked twice."""
	# Drop punctuation only. Maths symbols (+, ×, ÷, =, ₹) and Indic vowel signs are
	# kept, so "9 × 6" and "9 + 6", or words differing only in a matra, stay distinct.
	text = unicodedata.normalize("NFC", text).casefold()
	text = "".join(ch for ch in text if not unicodedata.category(ch).startswith("P"))
	return re.sub(r"\s+", " ", text).strip()


def _has_script(text: str, language: str) -> bool:
	low, high = _SCRIPT[language]
	return any(low <= char <= high for char in text)


def _correct_indices(question) -> tuple[int, ...]:
	return tuple(i for i, option in enumerate(question.options) if option.is_correct)


def _age_band(quiz: QuizWrite) -> str:
	return f"{quiz.age_min}-{quiz.age_max}"


# -- validation ----------------------------------------------------------------------------------


def validate_library(
	pack: Iterable[dict],
	*,
	expected_total: int | None = None,
	structural_problems: Iterable[str] = (),
) -> dict:
	"""Validate the whole library without touching the database.

	Errors block seeding. Warnings (distribution and answer-position balance) are reported for review only.
	"""
	valid, errors = validate_quiz_pack(pack)
	errors = [*structural_problems, *errors]
	warnings: list[str] = []

	seen_prompts: dict[str, dict[str, str]] = {language: {} for language in LANGUAGES}
	seen_titles: dict[str, dict[str, str]] = {language: {} for language in LANGUAGES}
	groups: dict[str, dict[str, QuizWrite]] = defaultdict(dict)
	by_language: Counter = Counter()
	by_difficulty: Counter = Counter()
	by_subject: Counter = Counter()
	by_age_band: Counter = Counter()
	by_type: Counter = Counter()
	answer_positions: dict[str, Counter] = {language: Counter() for language in LANGUAGES}
	question_total = 0

	for slug, quiz in valid:
		language = quiz.language_code
		if not slug.startswith(f"{language}-"):
			errors.append(f"{slug}: slug must start with its language code '{language}-'")
		if not slug.endswith(f"-{quiz.difficulty}"):
			errors.append(f"{slug}: slug must end with its difficulty '-{quiz.difficulty}'")
		if len(quiz.questions) != QUESTIONS_PER_QUIZ:
			errors.append(f"{slug}: has {len(quiz.questions)} questions, expected {QUESTIONS_PER_QUIZ}")
		if not (quiz.description or "").strip():
			errors.append(f"{slug}: description is missing")

		title_key = _normalized(quiz.title)
		if title_key in seen_titles[language]:
			errors.append(f"{slug}: same title as {seen_titles[language][title_key]}")
		seen_titles[language].setdefault(title_key, slug)

		if language in _SCRIPT and not _has_script(quiz.title, language):
			errors.append(f"{slug}: title is not written in the {language} script")

		single_positions = []
		true_label, false_label = TRUE_FALSE_LABELS[language]
		for position, question in enumerate(quiz.questions, start=1):
			where = f"{slug} q{position}"
			question_total += 1
			by_type[question.question_type] += 1
			explanation = (question.explanation or "").strip()
			if not explanation:
				errors.append(f"{where}: explanation is missing")
			elif _normalized(explanation) == _normalized(question.prompt):
				errors.append(f"{where}: explanation only repeats the question")
			if language in _SCRIPT:
				if not _has_script(question.prompt, language):
					errors.append(f"{where}: question is not written in the {language} script")
				if explanation and not _has_script(explanation, language):
					errors.append(f"{where}: explanation is not written in the {language} script")
			if question.question_type == "true_false":
				labels = [option.text for option in question.options]
				if labels != [true_label, false_label]:
					errors.append(f"{where}: true/false options must be {true_label!r}, {false_label!r}")
			if question.question_type == "single":
				single_positions.append(_correct_indices(question)[0])
				answer_positions[language][_correct_indices(question)[0]] += 1

			prompt_key = _normalized(question.prompt)
			if prompt_key in seen_prompts[language]:
				errors.append(f"{where}: duplicate question (also {seen_prompts[language][prompt_key]})")
			else:
				seen_prompts[language][prompt_key] = where

		if len(single_positions) >= 4 and len(set(single_positions)) == 1:
			warnings.append(f"{slug}: every single-answer question has its answer in position {single_positions[0] + 1}")

		groups[slug.split("-", 1)[1] if "-" in slug else slug][language] = quiz
		by_language[language] += 1
		by_difficulty[quiz.difficulty] += 1
		by_subject[quiz.subject] += 1
		by_age_band[_age_band(quiz)] += 1

	_check_translations(groups, errors)

	total = len(valid)
	if expected_total is not None and total != expected_total:
		errors.append(f"library has {total} valid quizzes, expected {expected_total}")
	if len(set(by_language[language] for language in LANGUAGES)) > 1:
		errors.append(f"languages are unbalanced: {dict(by_language)}")
	if total:
		for difficulty, (low, high) in _DIFFICULTY_TARGET.items():
			share = by_difficulty[difficulty] / total
			if not low <= share <= high:
				warnings.append(f"{difficulty} is {share:.0%} of the library (target {low:.0%}-{high:.0%})")
	for language, positions in answer_positions.items():
		count = sum(positions.values())
		if count and max(positions.values()) / count > 0.4:
			position, hits = positions.most_common(1)[0]
			warnings.append(
				f"{language}: {hits / count:.0%} of single-answer questions have the answer in position {position + 1}"
			)

	return {
		"quizzes": total,
		"questions": question_total,
		"topics": len(groups),
		"by_language": dict(sorted(by_language.items())),
		"by_difficulty": {key: by_difficulty[key] for key in ("easy", "medium", "hard")},
		"by_subject": dict(sorted(by_subject.items())),
		"by_age_band": dict(sorted(by_age_band.items(), key=lambda item: tuple(map(int, item[0].split("-"))))),
		"by_question_type": dict(sorted(by_type.items())),
		"answer_positions": {language: dict(sorted(counter.items())) for language, counter in answer_positions.items()},
		"errors": errors,
		"warnings": warnings,
		"valid": valid,
	}


def _check_translations(groups: dict[str, dict[str, QuizWrite]], errors: list[str]) -> None:
	"""Every topic exists in en, hi and gu, and each translation asks the same questions with the same answer key."""
	for group, versions in sorted(groups.items()):
		missing = [language for language in LANGUAGES if language not in versions]
		if missing:
			errors.append(f"{group}: missing translation(s): {', '.join(missing)}")
		english = versions.get("en")
		if english is None:
			continue
		for language in ("hi", "gu"):
			other = versions.get(language)
			if other is None:
				continue
			where = f"{language}-{group}"
			for field in _PARITY_FIELDS:
				if getattr(other, field) != getattr(english, field):
					errors.append(f"{where}: {field} differs from the English version")
			if len(other.questions) != len(english.questions):
				continue  # already reported as a question-count error
			for position, (mine, theirs) in enumerate(zip(other.questions, english.questions), start=1):
				if mine.question_type != theirs.question_type:
					errors.append(f"{where} q{position}: question type differs from the English version")
				elif len(mine.options) != len(theirs.options):
					errors.append(f"{where} q{position}: option count differs from the English version")
				elif _correct_indices(mine) != _correct_indices(theirs):
					errors.append(f"{where} q{position}: answer key differs from the English version")
				if _normalized(mine.prompt) == _normalized(theirs.prompt):
					errors.append(f"{where} q{position}: question is not translated")


# -- seeding -------------------------------------------------------------------------------------


def _admin_managed_ids(session: Session, ids: list) -> set:
	"""Quizzes an administrator has created, edited, published or unpublished: the seeder leaves these alone."""
	if not ids:
		return set()
	AuditLog = get_model("AuditLog")
	return {
		entity_id
		for (entity_id,) in session.query(AuditLog.entity_id)
		.filter(
			AuditLog.entity_type == "quiz",
			AuditLog.entity_id.in_(ids),
			AuditLog.action.in_(_ADMIN_ACTIONS),
		)
		.distinct()
	}


def _apply_one(session: Session, slug: str, desired: QuizWrite, *, apply: bool, publish: bool, admin_managed: set, now) -> str:
	Quiz = get_model("Quiz")
	QuizAttempt = get_model("QuizAttempt")
	qid = quiz_uuid(slug)
	existing = session.query(Quiz).filter(Quiz.id == qid).one_or_none()
	if existing is None:
		if apply:
			session.add(
				Quiz(
					id=qid,
					**{field: getattr(desired, field) for field in _METADATA_FIELDS},
					is_published=publish,
					revision=1,
					created_at=now,
					updated_at=now,
				)
			)
			session.flush()
			replace_questions(session, qid, desired.questions)
		return "created"

	if qid in admin_managed:
		return "kept_admin_managed"

	meta_ok = _metadata_matches(existing, desired)
	questions_ok = _questions_match(session, qid, desired.questions)
	needs_publish = bool(publish and not existing.is_published)
	if meta_ok and questions_ok and not needs_publish:
		return "unchanged"

	has_attempts = session.query(QuizAttempt.id).filter(QuizAttempt.quiz_id == qid).first() is not None
	if has_attempts and not questions_ok:
		return "kept_has_attempts"  # children's attempts, answers and rewards stay exactly as they are

	if apply:
		if not meta_ok:
			for field in _METADATA_FIELDS:
				setattr(existing, field, getattr(desired, field))
		if not questions_ok:
			replace_questions(session, qid, desired.questions)
			existing.revision = int(existing.revision or 1) + 1
		if needs_publish:
			existing.is_published = True
		existing.updated_at = now
	return "updated"


_OUTCOMES = ("created", "updated", "unchanged", "kept_has_attempts", "kept_admin_managed")


def seed_quiz_library(
	session: Session | None,
	pack: Iterable[dict],
	*,
	apply: bool = False,
	publish: bool = False,
	batch_size: int = DEFAULT_BATCH_SIZE,
	expected_total: int | None = None,
	structural_problems: Iterable[str] = (),
	log: Callable[[str], None] = lambda message: None,
) -> dict:
	"""Validate the library and, only with ``apply``, write it in batches (one transaction per batch).

	``session=None`` validates only. With a session and ``apply=False`` the database is read to report what *would*
	happen and everything is rolled back. Returns a report with counts, per-outcome slug lists and validation data.
	"""
	if batch_size < 1:
		raise ValueError("batch_size must be at least 1")
	validation = validate_library(pack, expected_total=expected_total, structural_problems=structural_problems)
	valid = validation.pop("valid")
	report: dict = {
		"validation": validation,
		"applied": False,
		"batches_total": 0,
		"batches_committed": 0,
		"failed_batch": None,
		"failure": None,
		**{outcome: [] for outcome in _OUTCOMES},
	}
	if validation["errors"]:
		if session is not None:
			session.rollback()
		return report
	if session is None:
		report["created"] = [slug for slug, _ in valid]
		return report

	batches = [valid[start : start + batch_size] for start in range(0, len(valid), batch_size)]
	report["batches_total"] = len(batches)
	now = _now()
	for number, batch in enumerate(batches, start=1):
		outcomes: dict[str, list[str]] = {outcome: [] for outcome in _OUTCOMES}
		try:
			admin_managed = _admin_managed_ids(session, [quiz_uuid(slug) for slug, _ in batch])
			for slug, desired in batch:
				outcome = _apply_one(
					session, slug, desired, apply=apply, publish=publish, admin_managed=admin_managed, now=now
				)
				outcomes[outcome].append(slug)
			if apply:
				session.commit()
				report["batches_committed"] += 1
		except Exception as error:  # noqa: BLE001 - reported, rolled back, and the run stops
			session.rollback()
			report["failed_batch"] = number
			report["failure"] = f"{type(error).__name__}: {error}"[:500]
			log(f"batch {number}/{len(batches)} FAILED and was rolled back: {report['failure']}")
			break
		for outcome, slugs in outcomes.items():
			report[outcome].extend(slugs)
		log(
			f"batch {number}/{len(batches)} {'committed' if apply else 'checked'}: "
			+ ", ".join(f"{outcome}={len(slugs)}" for outcome, slugs in outcomes.items())
		)
	if not apply:
		session.rollback()
	report["applied"] = apply and report["failed_batch"] is None
	return report


def summary_line(report: dict) -> str:
	"""``created=.., updated=.., skipped=.., invalid=..`` -- the same summary format as the core pack."""
	skipped = len(report["unchanged"]) + len(report["kept_has_attempts"]) + len(report["kept_admin_managed"])
	return (
		f"created={len(report['created'])}, updated={len(report['updated'])}, "
		f"skipped={skipped}, invalid={len(report['validation']['errors'])}"
	)
