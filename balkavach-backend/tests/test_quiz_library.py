"""The 501-quiz library: content validation, validator negatives, CLI, and batched idempotent seeding."""

from __future__ import annotations

import copy
from collections import Counter
from datetime import datetime, timezone
from uuid import uuid4

import pytest

from app import cli
from app.content.quizzes import QUIZ_PACK, quiz_uuid
from app.content.quizzes.library import EXPECTED_LIBRARY_TOTAL, LIBRARY_PACK, LIBRARY_PROBLEMS
from app.content.quizzes.library.topics import TOPICS
from app.db.base import get_model
from app.services.quiz_library_service import seed_quiz_library, summary_line, validate_library


def _validate(pack=LIBRARY_PACK, **kwargs):
	return validate_library(pack, structural_problems=kwargs.pop("problems", LIBRARY_PROBLEMS), **kwargs)


# -- the real library (no database) --------------------------------------------------------------


def test_library_is_complete_and_valid():
	report = _validate(expected_total=EXPECTED_LIBRARY_TOTAL)
	assert report["errors"] == []
	assert EXPECTED_LIBRARY_TOTAL == 501
	assert report["quizzes"] == 501
	assert report["questions"] == 5010
	assert report["topics"] == 167
	assert report["by_language"] == {"en": 167, "gu": 167, "hi": 167}
	assert report["by_difficulty"] == {"easy": 201, "medium": 201, "hard": 99}
	assert set(report["by_question_type"]) == {"single", "multiple", "true_false"}


def test_library_difficulty_shares_match_the_40_40_20_target():
	report = _validate()
	total = report["quizzes"]
	assert 0.38 <= report["by_difficulty"]["easy"] / total <= 0.42
	assert 0.38 <= report["by_difficulty"]["medium"] / total <= 0.42
	assert 0.18 <= report["by_difficulty"]["hard"] / total <= 0.22


def test_library_answer_positions_are_balanced():
	report = _validate()
	for language, positions in report["answer_positions"].items():
		total = sum(positions.values())
		assert max(positions.values()) / total <= 0.4, (language, positions)


def test_library_starts_with_the_original_pack_unchanged():
	assert LIBRARY_PACK[: len(QUIZ_PACK)] == QUIZ_PACK


def test_library_slugs_and_ids_are_unique_and_deterministic():
	slugs = [entry["slug"] for entry in LIBRARY_PACK]
	assert len(set(slugs)) == len(slugs) == 501
	assert len({quiz_uuid(slug) for slug in slugs}) == 501
	assert quiz_uuid("en-colours-around-us-easy") == quiz_uuid("EN-Colours-Around-Us-Easy ")


def test_every_age_has_quizzes_in_every_language():
	"""The daily rotation needs a pool for every child from 4 to 15 in each language.

	At least 14 eligible quizzes means no child sees the same daily quiz twice within two
	weeks. The smallest pools are at the edges of the range (age 4: 21, age 15: 29 per language).
	"""
	for language in ("en", "hi", "gu"):
		for age in range(4, 16):
			pool = [
				entry
				for entry in LIBRARY_PACK
				if entry["quiz"]["language_code"] == language and entry["quiz"]["age_min"] <= age <= entry["quiz"]["age_max"]
			]
			assert len(pool) >= 14, (language, age, len(pool))


def test_topic_plan_covers_the_requested_subjects():
	subjects = Counter(topic.subject for topic in TOPICS)
	for subject in (
		"general", "math", "science", "english", "hindi", "gujarati", "logic", "nature",
		"animals", "geography", "history", "technology", "health", "safety", "culture",
	):
		assert subjects[subject] >= 2, subject


# -- validator negatives (no database) -----------------------------------------------------------


def _topic_entries(key: str) -> list[dict]:
	return copy.deepcopy([entry for entry in LIBRARY_PACK if entry["slug"].split("-", 1)[1] == key])


def test_validator_detects_duplicate_questions():
	entries = _topic_entries("colours-around-us-easy")
	en = entries[0]["quiz"]["questions"]
	en[1] = {**en[1], "prompt": en[0]["prompt"].upper() + "  "}
	errors = _validate(entries, problems=())["errors"]
	assert any("duplicate question" in error for error in errors)


def test_validator_detects_a_translation_with_a_different_answer_key():
	entries = _topic_entries("colours-around-us-easy")
	hindi = next(entry for entry in entries if entry["slug"].startswith("hi-"))
	options = hindi["quiz"]["questions"][0]["options"]
	options[0]["is_correct"], options[1]["is_correct"] = options[1]["is_correct"], options[0]["is_correct"]
	errors = _validate(entries, problems=())["errors"]
	assert "hi-colours-around-us-easy q1: answer key differs from the English version" in errors


def test_validator_detects_missing_and_untranslated_versions():
	entries = _topic_entries("colours-around-us-easy")
	gujarati_removed = [entry for entry in entries if not entry["slug"].startswith("gu-")]
	assert "colours-around-us-easy: missing translation(s): gu" in _validate(gujarati_removed, problems=())["errors"]

	english = next(entry for entry in entries if entry["slug"].startswith("en-"))
	hindi = next(entry for entry in entries if entry["slug"].startswith("hi-"))
	hindi["quiz"]["questions"][2]["prompt"] = english["quiz"]["questions"][2]["prompt"]
	errors = _validate(entries, problems=())["errors"]
	assert any(error.startswith("hi-colours-around-us-easy q3") for error in errors)


def test_validator_detects_wrong_counts_labels_and_parity():
	entries = _topic_entries("shapes-around-us-easy")
	english = next(entry for entry in entries if entry["slug"].startswith("en-"))
	english["quiz"]["questions"].pop()
	gujarati = next(entry for entry in entries if entry["slug"].startswith("gu-"))
	gujarati["quiz"]["age_max"] = 12
	tf_question = next(q for q in gujarati["quiz"]["questions"] if q["question_type"] == "true_false")
	tf_question["options"][0]["text"] = "હા"
	errors = _validate(entries, problems=())["errors"]
	assert "en-shapes-around-us-easy: has 9 questions, expected 10" in errors
	assert "gu-shapes-around-us-easy: age_max differs from the English version" in errors
	assert any("true/false options must be" in error for error in errors)


def test_validator_reports_structural_problems_and_expected_total():
	report = _validate(LIBRARY_PACK[:3], problems=["en-x: not in topics.TOPICS (en_99)"], expected_total=501)
	assert "en-x: not in topics.TOPICS (en_99)" in report["errors"]
	assert "library has 3 valid quizzes, expected 501" in report["errors"]


def test_invalid_library_is_never_written():
	bad = copy.deepcopy(list(LIBRARY_PACK[:3]))
	bad[0]["quiz"]["questions"] = bad[0]["quiz"]["questions"][:4]
	report = seed_quiz_library(None, bad, apply=True)
	assert report["validation"]["errors"]
	assert report["created"] == [] and report["applied"] is False
	assert summary_line(report).endswith(f"invalid={len(report['validation']['errors'])}")


# -- CLI (no database) ---------------------------------------------------------------------------


def test_cli_library_dry_run_reports_the_full_library(capsys):
	assert cli.main(["seed-quizzes", "--pack", "library", "--dry-run"]) == 0
	out = capsys.readouterr().out
	assert "Library: 501 quizzes, 5010 questions, 167 topics (expected 501 quizzes)" in out
	assert "by_language: en=167, gu=167, hi=167" in out
	assert "created=501, updated=0, skipped=0, invalid=0" in out


def test_cli_core_pack_is_still_the_default(capsys):
	assert cli.main(["seed-quizzes", "--dry-run"]) == 0
	assert "created=30, updated=0, skipped=0, invalid=0" in capsys.readouterr().out


def test_cli_rejects_unsafe_flag_combinations():
	for argv in (
		["seed-quizzes", "--pack", "library", "--publish"],
		["seed-quizzes", "--pack", "library", "--compare-db", "--apply"],
		["seed-quizzes", "--compare-db"],
		["seed-quizzes", "--pack", "library", "--batch-size", "0"],
	):
		with pytest.raises(SystemExit):
			cli.main(argv)


# -- PostgreSQL integration (skipped without TEST_DATABASE_URL) ----------------------------------


def _counts(session):
	return {
		name: session.query(get_model(name)).count()
		for name in ("Quiz", "QuizQuestion", "QuizOption", "QuizAttempt", "QuizAttemptAnswer", "QuizRewardGrant")
	}


def _seeded_ids():
	return [quiz_uuid(entry["slug"]) for entry in LIBRARY_PACK]


def test_postgres_library_seed_is_idempotent_and_unpublished_by_default(isolated_test_session):
	session = isolated_test_session
	Quiz = get_model("Quiz")
	manual = Quiz(
		title="Manual Parent Quiz", subject="general", difficulty="easy", language_code="en", age_min=4, age_max=15,
		pass_percent=60, star_reward=5, xp_reward=10, allow_retry=True, is_published=True, revision=1,
	)
	session.add(manual)
	session.commit()
	before = session.query(Quiz).count()

	# Dry run against the database: reports, writes nothing.
	dry = seed_quiz_library(session, LIBRARY_PACK, apply=False, expected_total=501)
	assert len(dry["created"]) == 501 and dry["applied"] is False
	assert session.query(Quiz).count() == before

	first = seed_quiz_library(session, LIBRARY_PACK, apply=True, batch_size=100, expected_total=501)
	assert first["failed_batch"] is None and first["batches_committed"] == 6
	assert len(first["created"]) == 501
	assert session.query(Quiz).count() == before + 501
	seeded = session.query(Quiz).filter(Quiz.id.in_(_seeded_ids())).all()
	assert len(seeded) == 501 and not any(quiz.is_published for quiz in seeded)
	assert all(quiz.revision == 1 for quiz in seeded)
	QuizQuestion = get_model("QuizQuestion")
	assert session.query(QuizQuestion).filter(QuizQuestion.quiz_id.in_(_seeded_ids())).count() == 5010

	second = seed_quiz_library(session, LIBRARY_PACK, apply=True, expected_total=501)
	assert len(second["unchanged"]) == 501 and not second["created"] and not second["updated"]
	assert session.query(Quiz).count() == before + 501

	published = seed_quiz_library(session, LIBRARY_PACK, apply=True, publish=True, expected_total=501)
	assert len(published["updated"]) == 501
	assert session.query(Quiz).filter(Quiz.id.in_(_seeded_ids()), Quiz.is_published.is_(True)).count() == 501
	assert all(quiz.revision == 1 for quiz in session.query(Quiz).filter(Quiz.id.in_(_seeded_ids())))
	assert session.query(Quiz).filter(Quiz.id == manual.id).one().title == "Manual Parent Quiz"


def test_postgres_library_on_top_of_seeded_core_pack(isolated_test_session):
	from app.services.quiz_seed_service import seed_quizzes

	session = isolated_test_session
	assert seed_quizzes(session, QUIZ_PACK, apply=True)["created"] == 30
	report = seed_quiz_library(session, LIBRARY_PACK, apply=True, expected_total=501)
	assert len(report["unchanged"]) == 30 and len(report["created"]) == 471


def test_postgres_failed_batch_is_rolled_back_and_rerun_completes(isolated_test_session, monkeypatch):
	import app.services.quiz_library_service as service

	session = isolated_test_session
	Quiz = get_model("Quiz")
	before = session.query(Quiz).count()
	original = service.replace_questions
	calls = 0

	def flaky(db, quiz_id, questions):
		nonlocal calls
		calls += 1
		if calls == 75:  # inside batch 2 of 50
			raise RuntimeError("simulated database failure")
		return original(db, quiz_id, questions)

	monkeypatch.setattr(service, "replace_questions", flaky)
	failed = seed_quiz_library(session, LIBRARY_PACK, apply=True, batch_size=50, expected_total=501)
	assert failed["failed_batch"] == 2 and failed["batches_committed"] == 1
	assert "simulated database failure" in failed["failure"]
	assert len(failed["created"]) == 50
	assert session.query(Quiz).count() == before + 50  # batch 2 left nothing behind

	monkeypatch.setattr(service, "replace_questions", original)
	rerun = seed_quiz_library(session, LIBRARY_PACK, apply=True, batch_size=50, expected_total=501)
	assert rerun["failed_batch"] is None
	assert len(rerun["unchanged"]) == 50 and len(rerun["created"]) == 451
	assert session.query(Quiz).count() == before + 501


def test_postgres_reseed_preserves_attempts_rewards_and_admin_edits(api):
	from app.services.admin_service import record_audit
	from tests.harness import PASSWORD

	session = api.session
	Quiz = get_model("Quiz")
	QuizAttempt = get_model("QuizAttempt")
	QuizRewardGrant = get_model("QuizRewardGrant")
	ChildProfile = get_model("ChildProfile")
	seed_quiz_library(session, LIBRARY_PACK, apply=True, publish=True, expected_total=501)

	# A real family and child, created through the API (a fresh test database has none).
	parent = api.register_parent()
	family = api.create_family(parent["token"])
	assert api.accept_consent(parent["token"], family["id"]).status_code == 201
	res = api.post(
		f"/families/{family['id']}/children",
		parent["token"],
		{"display_name": "Kid", "username": f"kid_{uuid4().hex[:8]}", "password": PASSWORD, "date_of_birth": "2018-01-15", "preferred_language": "en"},
	)
	assert res.status_code == 201, res.text
	child = session.query(ChildProfile).filter(ChildProfile.id == res.json()["id"]).one()
	attempted_slug = "en-farm-animals-easy"
	attempted_id = quiz_uuid(attempted_slug)
	now = datetime.now(timezone.utc).replace(tzinfo=None)
	attempt = QuizAttempt(
		quiz_id=attempted_id, child_id=child.id, status="submitted", quiz_revision=1, pass_percent=60,
		star_reward=5, xp_reward=10, started_at=now, submitted_at=now, total_questions=10, correct_count=10,
		score_percent=100, passed=True, stars_awarded=5, xp_awarded=10,
	)
	session.add(attempt)
	session.flush()
	session.add(QuizRewardGrant(child_id=child.id, quiz_id=attempted_id, attempt_id=attempt.id, stars=5, xp=10, created_at=now))
	admin_slug = "hi-farm-animals-easy"
	record_audit(session, None, "quiz.updated", "quiz", quiz_uuid(admin_slug), {"revision": 2})
	session.commit()
	before = _counts(session)

	changed = copy.deepcopy(list(LIBRARY_PACK))
	for entry in changed:
		if entry["slug"] in (attempted_slug, admin_slug):
			entry["quiz"]["questions"][0]["prompt"] += " (edited)"
			entry["quiz"]["title"] += " (edited)"
	report = seed_quiz_library(session, changed, apply=True, publish=True)
	assert report["kept_has_attempts"] == [attempted_slug]
	assert report["kept_admin_managed"] == [admin_slug]
	assert _counts(session)["QuizAttempt"] == before["QuizAttempt"]
	assert _counts(session)["QuizRewardGrant"] == before["QuizRewardGrant"]
	assert session.query(Quiz).filter(Quiz.id == quiz_uuid(admin_slug)).one().title.endswith("(edited)") is False
	assert session.query(Quiz).filter(Quiz.id == attempted_id).one().revision == 1
