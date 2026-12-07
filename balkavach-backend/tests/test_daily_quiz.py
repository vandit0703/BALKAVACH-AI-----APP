"""Daily quiz rotation: pure ranking rules, the migration, and the PostgreSQL flows (endpoint, refresh job)."""

from __future__ import annotations

import importlib.util
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from uuid import UUID, uuid4

import pytest

from app import cli
from app.content.quizzes import quiz_uuid
from app.content.quizzes.library import LIBRARY_PACK
from app.db.base import get_model
from app.services.daily_quiz_service import Candidate, rank_candidates

# -- ranking (pure) ------------------------------------------------------------------------------

CHILD = UUID("11111111-1111-1111-1111-111111111111")


def _candidates(n: int, language: str = "hi", subject: str = "math") -> list[Candidate]:
	return [Candidate(UUID(int=i + 1), subject, language) for i in range(n)]


def _rank(candidates, **kwargs):
	defaults = dict(child_id=CHILD, preferred_language="hi", last_served={}, passed=set(), previous_subject=None)
	return rank_candidates(candidates, **{**defaults, **kwargs})


def test_fresh_quizzes_come_before_any_repeat():
	pool = _candidates(5)
	served = {pool[0].id: date(2026, 1, 1), pool[1].id: date(2026, 1, 2), pool[2].id: date(2026, 1, 3)}
	ranked = _rank(pool, last_served=served)
	assert {c.id for c in ranked[:2]} == {pool[3].id, pool[4].id}


def test_when_the_pool_is_used_up_the_least_recently_served_comes_back_first():
	pool = _candidates(3)
	served = {pool[0].id: date(2026, 1, 3), pool[1].id: date(2026, 1, 1), pool[2].id: date(2026, 1, 2)}
	assert [c.id for c in _rank(pool, last_served=served)] == [pool[1].id, pool[2].id, pool[0].id]


def test_passed_quizzes_come_last_even_if_never_served():
	pool = _candidates(3)
	served = {pool[1].id: date(2026, 1, 1)}
	ranked = _rank(pool, last_served=served, passed={pool[0].id})
	assert ranked[-1].id == pool[0].id
	assert ranked[0].id == pool[2].id


def test_own_language_before_english_at_equal_freshness():
	pool = [*_candidates(3, language="en"), Candidate(UUID(int=99), "math", "hi")]
	assert _rank(pool)[0].id == UUID(int=99)
	# ...but a fresh English quiz beats repeating a Hindi one.
	served = {UUID(int=99): date(2026, 1, 1)}
	assert _rank(pool, last_served=served)[0].language_code == "en"


def test_prefers_a_different_subject_from_yesterday():
	pool = [*_candidates(4, subject="math"), Candidate(UUID(int=50), "science", "hi")]
	assert _rank(pool, previous_subject="math")[0].id == UUID(int=50)


def test_ranking_is_deterministic_and_differs_between_children():
	pool = _candidates(30)
	assert _rank(pool) == _rank(list(reversed(pool)))
	other = _rank(pool, child_id=UUID("22222222-2222-2222-2222-222222222222"))
	assert [c.id for c in other] != [c.id for c in _rank(pool)]


def test_empty_pool_ranks_to_nothing():
	assert _rank([]) == []


def _simulate_days(pool: list[Candidate], *, days: int, passed: set, preferred_language: str = "hi") -> list[UUID]:
	last_served: dict[UUID, date] = {}
	previous_subject: str | None = None
	picked: list[UUID] = []
	for day in range(days):
		today = date(2026, 1, 1) + timedelta(days=day)
		choice = rank_candidates(
			pool,
			child_id=CHILD,
			preferred_language=preferred_language,
			last_served=last_served,
			passed=passed,
			previous_subject=previous_subject,
		)[0]
		picked.append(choice.id)
		last_served[choice.id] = today
		previous_subject = choice.subject
	return picked


def test_five_passed_sixteen_unpassed_serves_unpassed_first_then_passed_then_rotates():
	pool = _candidates(21, language="en")
	passed = {c.id for c in pool[:5]}
	seq = _simulate_days(pool, days=40, passed=passed, preferred_language="en")
	assert len(set(seq[:16])) == 16
	assert not (passed & set(seq[:16]))
	assert set(seq[16:21]) == passed
	assert len(set(seq[:21])) == 21
	assert seq[21:40] == seq[:19]


def test_all_quizzes_passed_serves_all_before_repeating():
	pool = _candidates(21, language="en")
	passed = {c.id for c in pool}
	seq = _simulate_days(pool, days=42, passed=passed, preferred_language="en")
	assert len(set(seq[:21])) == 21
	assert seq[21:42] == seq[:21]


def test_no_quizzes_passed_serves_all_before_repeating():
	pool = _candidates(21, language="en")
	seq = _simulate_days(pool, days=42, passed=set(), preferred_language="en")
	assert len(set(seq[:21])) == 21
	assert seq[21:42] == seq[:21]


def test_repeat_pool_does_not_starve_secondary_language():
	hi = [Candidate(UUID(int=i + 1), "math", "hi") for i in range(5)]
	en = [Candidate(UUID(int=100 + i), "math", "en") for i in range(10)]
	seq = _simulate_days(hi + en, days=30, passed=set(), preferred_language="hi")
	hi_ids = {c.id for c in hi}
	assert all(qid in hi_ids for qid in seq[:5])
	assert len(set(seq[:15])) == 15
	assert len(set(seq[15:30])) == 15


# -- migration (static) --------------------------------------------------------------------------


def test_migration_0035_is_additive_and_unique_per_child_and_day():
	path = Path(__file__).resolve().parents[1] / "alembic" / "versions" / "0035_daily_quiz_assignments.py"
	spec = importlib.util.spec_from_file_location("migration_0035", path)
	module = importlib.util.module_from_spec(spec)
	spec.loader.exec_module(module)
	assert module.revision == "0035_daily_quiz_assignments"
	assert module.down_revision == "0034_notification_attribution"
	source = path.read_text(encoding="utf-8")
	assert 'UniqueConstraint("child_id", "local_date", name="uq_daily_quiz_assignments_child_date")' in source
	assert "op.drop_table(\"daily_quiz_assignments\")" in source
	upgrade_source = source.split("def upgrade")[1].split("def downgrade")[0]
	for destructive in ("drop_", "alter_column", "execute("):
		assert destructive not in upgrade_source


def test_cli_registers_the_refresh_command():
	with pytest.raises(SystemExit) as exit_info:
		cli.main(["daily-quizzes-refresh", "--help"])
	assert exit_info.value.code == 0


# -- PostgreSQL integration (skipped without TEST_DATABASE_URL and migration 0035) ---------------


@pytest.fixture
def daily_api(api):
	from app.db.base import has_model
	from app.services.quiz_library_service import seed_quiz_library

	if not has_model("DailyQuizAssignment"):
		pytest.skip("apply migration 0035 to the test database to run the daily quiz integration tests")
	report = seed_quiz_library(api.session, LIBRARY_PACK, apply=True, publish=True)
	assert report["failed_batch"] is None and not report["validation"]["errors"]
	return api


def _family_child(api, *, language="en", age_years=8, timezone_name=None, parent=None, family=None):
	from tests.harness import PASSWORD

	if parent is None:
		parent = api.register_parent()
		family = api.create_family(parent["token"])
		assert api.accept_consent(parent["token"], family["id"]).status_code == 201
	if timezone_name:
		res = api.patch(f"/settings/families/{family['id']}", parent["token"], {"mission_settings": {"timezone": timezone_name}})
		assert res.status_code == 200, res.text
	dob = (date.today() - timedelta(days=age_years * 365 + 30)).isoformat()
	res = api.post(
		f"/families/{family['id']}/children",
		parent["token"],
		{
			"display_name": "Kid",
			"username": f"kid_{uuid4().hex[:8]}",
			"password": PASSWORD,
			"date_of_birth": dob,
			"preferred_language": language,
		},
	)
	assert res.status_code == 201, res.text
	child_id = res.json()["id"]
	session = api.post(f"/auth/children/{child_id}/session", parent["token"])
	assert session.status_code == 200, session.text
	child = api.session.query(get_model("ChildProfile")).filter(get_model("ChildProfile").id == child_id).one()
	return {"id": child_id, "token": session.json()["access_token"], "row": child, "parent": parent, "family": family}


def _assignments(api, child_id):
	Assignment = get_model("DailyQuizAssignment")
	return api.session.query(Assignment).filter(Assignment.child_id == child_id).order_by(Assignment.local_date).all()


def test_postgres_first_selection_and_same_day_repeat(daily_api):
	kid = _family_child(daily_api, language="hi", age_years=6)
	first = daily_api.get("/quizzes/daily", kid["token"])
	assert first.status_code == 200, first.text
	body = first.json()
	assert body["quiz"] is not None
	assert body["quiz"]["language_code"] == "hi"  # own language first
	assert body["quiz"]["age_min"] <= 6 <= body["quiz"]["age_max"]
	again = daily_api.get("/quizzes/daily", kid["token"]).json()
	assert again == body
	assert len(_assignments(daily_api, kid["id"])) == 1


def test_postgres_next_days_rotate_without_repeats(daily_api):
	from app.services.daily_quiz_service import ensure_daily_quiz

	kid = _family_child(daily_api, language="gu", age_years=9)
	start = datetime(2026, 3, 1, 12, tzinfo=timezone.utc)
	seen = []
	for day in range(20):
		local_date, row, outcome = ensure_daily_quiz(daily_api.session, kid["row"], start + timedelta(days=day))
		assert outcome == "created" and local_date == (start + timedelta(days=day)).date()
		seen.append(row.quiz_id)
	daily_api.session.commit()
	assert len(set(seen)) == 20  # the pool is far bigger than 20, so nothing repeated
	subjects = [daily_api.session.get(get_model("Quiz"), quiz_id).subject for quiz_id in seen]
	assert all(a != b for a, b in zip(subjects, subjects[1:]))  # never the same subject two days running


def test_postgres_family_timezone_decides_the_day(daily_api):
	from app.services.daily_quiz_service import ensure_daily_quiz

	india = _family_child(daily_api, age_years=8, timezone_name="Asia/Kolkata")
	utc_kid = _family_child(daily_api, age_years=8)
	moment = datetime(2026, 3, 1, 20, 0, tzinfo=timezone.utc)  # 01:30 on 2 March in India, still 1 March in UTC
	assert ensure_daily_quiz(daily_api.session, india["row"], moment)[0] == date(2026, 3, 2)
	assert ensure_daily_quiz(daily_api.session, utc_kid["row"], moment)[0] == date(2026, 3, 1)


def test_postgres_children_are_independent(daily_api):
	first = _family_child(daily_api, age_years=8)
	sibling = _family_child(daily_api, age_years=8, parent=first["parent"], family=first["family"])
	a = daily_api.get("/quizzes/daily", first["token"]).json()
	b = daily_api.get("/quizzes/daily", sibling["token"]).json()
	assert a["quiz"] and b["quiz"]
	assert len(_assignments(daily_api, first["id"])) == len(_assignments(daily_api, sibling["id"])) == 1


def test_postgres_daily_quiz_reward_is_granted_once(daily_api):
	QuizOption = get_model("QuizOption")
	QuizRewardGrant = get_model("QuizRewardGrant")
	kid = _family_child(daily_api, age_years=8)
	quiz = daily_api.get("/quizzes/daily", kid["token"]).json()["quiz"]

	def take():
		attempt = daily_api.post(f"/quizzes/{quiz['id']}/attempts", kid["token"]).json()
		answers = [
			{
				"question_id": q["id"],
				"option_ids": [
					str(o.id)
					for o in daily_api.session.query(QuizOption).filter(QuizOption.question_id == q["id"], QuizOption.is_correct.is_(True))
				],
			}
			for q in attempt["questions"]
		]
		return daily_api.post(f"/quizzes/attempts/{attempt['attempt_id']}/submit", kid["token"], {"answers": answers}).json()

	assert take()["stars_awarded"] == quiz["star_reward"]
	assert take()["stars_awarded"] == 0  # retake on the same day: no second reward
	from app.services.daily_quiz_service import refresh_all

	refresh_all(daily_api.session)
	refresh_all(daily_api.session)
	assert daily_api.session.query(QuizRewardGrant).filter(QuizRewardGrant.child_id == kid["id"]).count() == 1
	assert len(_assignments(daily_api, kid["id"])) == 1


def test_postgres_unpublished_quiz_is_replaced_and_never_served(daily_api):
	Quiz = get_model("Quiz")
	kid = _family_child(daily_api, age_years=8)
	first = daily_api.get("/quizzes/daily", kid["token"]).json()["quiz"]
	daily_api.session.query(Quiz).filter(Quiz.id == first["id"]).update({Quiz.is_published: False})
	daily_api.session.commit()
	replaced = daily_api.get("/quizzes/daily", kid["token"]).json()["quiz"]
	assert replaced["id"] != first["id"]
	rows = _assignments(daily_api, kid["id"])
	assert len(rows) == 1 and str(rows[0].quiz_id) == replaced["id"]


def test_postgres_empty_pool_returns_no_quiz(daily_api):
	Quiz = get_model("Quiz")
	kid = _family_child(daily_api, age_years=8)
	daily_api.session.query(Quiz).update({Quiz.is_published: False})
	daily_api.session.commit()
	res = daily_api.get("/quizzes/daily", kid["token"])
	assert res.status_code == 200 and res.json()["quiz"] is None
	assert _assignments(daily_api, kid["id"]) == []


def test_postgres_refresh_job_is_idempotent(daily_api):
	from app.services.daily_quiz_service import refresh_all

	kids = [_family_child(daily_api, age_years=age) for age in (5, 9, 13)]
	moment = datetime(2026, 4, 10, 9, tzinfo=timezone.utc)
	first = refresh_all(daily_api.session, now_utc=moment)
	assert first["failed"] == 0 and first["created"] >= 3
	second = refresh_all(daily_api.session, now_utc=moment)
	assert second["created"] == 0 and second["existing"] == first["created"] + first["existing"]
	for kid in kids:
		assert len(_assignments(daily_api, kid["id"])) == 1
	assert quiz_uuid(LIBRARY_PACK[0]["slug"])  # the library ids are the deterministic ones


def _mark_passed(session, child_id, quiz_ids):
	QuizAttempt = get_model("QuizAttempt")
	now = datetime(2026, 2, 1, 12, 0, 0)
	for qid in quiz_ids:
		session.add(
			QuizAttempt(
				quiz_id=qid,
				child_id=child_id,
				status="submitted",
				quiz_revision=1,
				pass_percent=60,
				star_reward=5,
				xp_reward=10,
				started_at=now,
				submitted_at=now,
				total_questions=10,
				correct_count=10,
				score_percent=100,
				passed=True,
				stars_awarded=5,
				xp_awarded=10,
			)
		)
	session.commit()


def test_postgres_five_passed_sixteen_unpassed_rotation(daily_api):
	from app.services.daily_quiz_service import _eligible_candidates, ensure_daily_quiz

	kid = _family_child(daily_api, language="en", age_years=4)
	pool = sorted((c.id for c in _eligible_candidates(daily_api.session, kid["row"])), key=str)
	assert len(pool) == 21
	passed = set(pool[:5])
	_mark_passed(daily_api.session, kid["id"], passed)

	start = datetime(2026, 5, 1, 12, tzinfo=timezone.utc)
	seq = []
	for day in range(40):
		_, row, outcome = ensure_daily_quiz(daily_api.session, kid["row"], start + timedelta(days=day))
		assert outcome == "created"
		seq.append(row.quiz_id)
	daily_api.session.commit()

	assert len(set(seq[:16])) == 16
	assert not (passed & set(seq[:16]))
	assert set(seq[16:21]) == passed
	assert len(set(seq[:21])) == 21
	assert len(set(seq[21:40])) == 19
	assert len(_assignments(daily_api, kid["id"])) == 40


def test_postgres_all_passed_and_none_passed_rotation(daily_api):
	from app.services.daily_quiz_service import _eligible_candidates, ensure_daily_quiz

	all_passed_kid = _family_child(daily_api, language="en", age_years=4)
	none_passed_kid = _family_child(daily_api, language="en", age_years=4)
	pool = [c.id for c in _eligible_candidates(daily_api.session, all_passed_kid["row"])]
	assert len(pool) == 21
	_mark_passed(daily_api.session, all_passed_kid["id"], pool)

	start = datetime(2026, 6, 1, 12, tzinfo=timezone.utc)
	for kid in (all_passed_kid, none_passed_kid):
		seq = []
		for day in range(25):
			_, row, outcome = ensure_daily_quiz(daily_api.session, kid["row"], start + timedelta(days=day))
			assert outcome == "created"
			seq.append(row.quiz_id)
		assert len(set(seq[:21])) == 21
		assert seq[21:25] == seq[:4]
		assert len(_assignments(daily_api, kid["id"])) == 25


def test_postgres_concurrent_ensure_daily_quiz_creates_one_assignment(isolated_test_engine):
	from concurrent.futures import ThreadPoolExecutor
	from threading import Barrier
	from sqlalchemy.orm import sessionmaker
	from app.db.base import has_model
	from app.services.daily_quiz_service import ensure_daily_quiz

	if not has_model("DailyQuizAssignment"):
		pytest.skip("apply migration 0035 to the test database to run the daily quiz integration tests")

	factory = sessionmaker(bind=isolated_test_engine, expire_on_commit=False, autoflush=False)
	User, Family, Child = get_model("User"), get_model("Family"), get_model("ChildProfile")
	Quiz, Question, Option = get_model("Quiz"), get_model("QuizQuestion"), get_model("QuizOption")
	Assignment = get_model("DailyQuizAssignment")

	with factory() as session:
		user = User(full_name="Daily Concurrent", role="child", preferred_language="en", email=f"{uuid4().hex}@example.com")
		session.add(user)
		session.flush()
		family = Family(family_name="DailyRace", created_by=user.id)
		session.add(family)
		session.flush()
		today = date.today()
		child = Child(
			user_id=user.id,
			family_id=family.id,
			display_name="RaceKid",
			date_of_birth=today.replace(year=today.year - 8),
			is_active=True,
		)
		session.add(child)
		quiz = Quiz(
			title=f"Daily Race {uuid4().hex[:6]}",
			subject="general",
			difficulty="easy",
			language_code="en",
			age_min=4,
			age_max=15,
			pass_percent=60,
			star_reward=5,
			xp_reward=10,
			allow_retry=True,
			is_published=True,
			revision=1,
		)
		session.add(quiz)
		session.flush()
		q = Question(quiz_id=quiz.id, position=1, prompt="1+1?", question_type="single")
		session.add(q)
		session.flush()
		session.add_all([
			Option(question_id=q.id, position=1, text="2", is_correct=True),
			Option(question_id=q.id, position=2, text="3", is_correct=False),
		])
		session.commit()
		ids = {"user": user.id, "family": family.id, "child": child.id, "quiz": quiz.id, "question": q.id}

	try:
		when = datetime(2026, 7, 1, 12, 0, tzinfo=timezone.utc)
		barrier = Barrier(8)

		def run_one(_):
			with factory() as s:
				c = s.get(Child, ids["child"])
				barrier.wait()
				_, _, outcome = ensure_daily_quiz(s, c, when)
				s.commit()
				return outcome

		with ThreadPoolExecutor(max_workers=8) as pool:
			outcomes = list(pool.map(run_one, range(8)))

		assert outcomes.count("created") == 1
		assert outcomes.count("existing") == 7
		with factory() as s:
			assert s.query(Assignment).filter(Assignment.child_id == ids["child"], Assignment.local_date == date(2026, 7, 1)).count() == 1
	finally:
		with factory() as s:
			s.query(Assignment).filter(Assignment.child_id == ids["child"]).delete(synchronize_session=False)
			s.query(Option).filter(Option.question_id == ids["question"]).delete(synchronize_session=False)
			s.query(Question).filter(Question.quiz_id == ids["quiz"]).delete(synchronize_session=False)
			s.query(Quiz).filter(Quiz.id == ids["quiz"]).delete(synchronize_session=False)
			s.query(Child).filter(Child.id == ids["child"]).delete(synchronize_session=False)
			s.query(Family).filter(Family.id == ids["family"]).delete(synchronize_session=False)
			s.query(User).filter(User.id == ids["user"]).delete(synchronize_session=False)
			s.commit()
