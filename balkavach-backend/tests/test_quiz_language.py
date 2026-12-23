"""A child gets quizzes in the language saved on their own account; English only when that language has none.

Isolated PostgreSQL test database only (``TEST_DATABASE_URL``; skipped without it, see ``tests/conftest.py``).
"""

from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, date, datetime, timedelta
from threading import Barrier
from uuid import uuid4

import pytest
from sqlalchemy import func
from sqlalchemy.orm import sessionmaker

from app.db.base import get_model, has_model
from app.services.ledger_service import star_balance, xp_total
from tests.harness import PASSWORD, default_child_birth_date
from tests.test_api_quizzes import (
	correct_answers,
	make_quiz,
	ready_child,
	start,
	submit,
)

TEXT = {
	"en": {"title": "Fruit quiz", "description": "About fruit", "prompt": "Which is a fruit?", "right": "Mango", "wrong": "Chair", "why": "Mango is a fruit."},
	"hi": {"title": "फल प्रश्नोत्तरी", "description": "फलों के बारे में", "prompt": "फल कौन सा है?", "right": "आम", "wrong": "कुर्सी", "why": "आम एक फल है।"},
	"gu": {"title": "ફળ ક્વિઝ", "description": "ફળો વિશે", "prompt": "ફળ કયું છે?", "right": "કેરી", "wrong": "ખુરશી", "why": "કેરી એક ફળ છે."},
}


def _quiz(api, admin, language, **overrides):
	text = TEXT[language]
	fields = {
		"title": text["title"],
		"description": text["description"],
		"language_code": language,
		"star_reward": 5,
		"xp_reward": 10,
		"questions": [
			{
				"prompt": text["prompt"],
				"question_type": "single",
				"explanation": text["why"],
				"options": [{"text": text["right"], "is_correct": True}, {"text": text["wrong"]}],
			}
		],
	}
	return make_quiz(api, admin, **{**fields, **overrides})


@pytest.fixture
def quizzes(api):
	"""One published quiz per language, and nothing else published."""
	Quiz = get_model("Quiz")
	api.session.query(Quiz).update({Quiz.is_published: False})
	api.session.commit()
	admin = api.make_admin()
	return {"admin": admin, **{language: _quiz(api, admin, language) for language in TEXT}}


@pytest.fixture
def daily(quizzes):
	if not has_model("DailyQuizAssignment"):
		pytest.skip("apply migration 0035 to the test database to run the daily quiz tests")
	return quizzes


def _languages(api, token) -> list[str]:
	return sorted(quiz["language_code"] for quiz in api.get("/quizzes", token).json())


def _choose(api, token, language) -> None:
	"""What the app sends when somebody picks a language."""
	response = api.patch("/settings/me", token, {"language_code": language})
	assert response.status_code == 200, response.text


def _daily(api, token) -> dict:
	response = api.get("/quizzes/daily", token)
	assert response.status_code == 200, response.text
	return response.json()["quiz"]


def _assignments(api, child_id) -> list:
	Assignment = get_model("DailyQuizAssignment")
	api.session.expire_all()
	return api.session.query(Assignment).filter(Assignment.child_id == child_id).order_by(Assignment.local_date).all()


def _unpublish(api, quizzes, language) -> None:
	response = api.patch(f"/admin/quizzes/{quizzes[language]['id']}/published", quizzes["admin"]["token"], {"is_published": False})
	assert response.status_code == 200, response.text


# -- the quiz list ---------------------------------------------------------------------------------


@pytest.mark.parametrize("language", ["en", "hi", "gu"])
def test_a_child_sees_only_quizzes_in_their_language(api, quizzes, language):
	child = ready_child(api, language=language)["child"]
	assert _languages(api, child["token"]) == [language]


@pytest.mark.parametrize("language", ["hi", "gu"])
def test_english_is_used_only_when_the_language_has_nothing_eligible(api, quizzes, language):
	child = ready_child(api, language=language)["child"]
	_unpublish(api, quizzes, language)
	assert _languages(api, child["token"]) == ["en"]
	# A quiz for another age is not eligible, so it does not end the fallback...
	_quiz(api, quizzes["admin"], language, age_min=13, age_max=15)
	assert _languages(api, child["token"]) == ["en"]
	# ...but the first one the child can take does.
	_quiz(api, quizzes["admin"], language, age_min=7, age_max=9)
	assert _languages(api, child["token"]) == [language]


def test_an_english_child_never_gets_another_language(api, quizzes):
	child = ready_child(api, language="en")["child"]
	_unpublish(api, quizzes, "en")
	assert _languages(api, child["token"]) == []


@pytest.mark.parametrize("stored", ["hi-IN", "HI", "hi_IN"])
def test_a_regional_language_tag_still_means_that_language(api, quizzes, stored):
	child = ready_child(api, language=stored)["child"]
	assert _languages(api, child["token"]) == ["hi"]


@pytest.mark.parametrize("stored", ["", "xx"])
def test_an_unusable_language_means_english(api, quizzes, stored):
	child = ready_child(api, language=stored)["child"]
	assert _languages(api, child["token"]) == ["en"]


@pytest.mark.parametrize("language", ["hi", "gu"])
def test_every_quiz_text_is_in_the_childs_language(api, quizzes, language):
	text = TEXT[language]
	child = ready_child(api, language=language)["child"]
	quiz_id = quizzes[language]["id"]

	detail = api.get(f"/quizzes/{quiz_id}", child["token"]).json()
	assert (detail["title"], detail["description"]) == (text["title"], text["description"])

	started = start(api, child, quiz_id)
	assert started["title"] == text["title"]
	assert started["questions"][0]["prompt"] == text["prompt"]
	assert [option["text"] for option in started["questions"][0]["options"]] == [text["right"], text["wrong"]]

	result = submit(api, child, started["attempt_id"], correct_answers(quizzes[language])).json()
	assert result["quiz_title"] == text["title"]
	assert result["review"][0]["explanation"] == text["why"]
	assert [option["text"] for option in result["review"][0]["options"]] == [text["right"], text["wrong"]]


# -- whose language, and does it last ----------------------------------------------------------------


def test_each_child_keeps_their_own_language(api, quizzes):
	parent = api.register_parent()
	family = api.create_family(parent["token"])
	assert api.accept_consent(parent["token"], family["id"]).status_code in (200, 201)
	children = {}
	for language in ("en", "hi", "gu"):
		username = f"kid-{uuid4().hex[:10]}"
		created = api.post(
			f"/families/{family['id']}/children",
			parent["token"],
			{
				"display_name": language,
				"username": username,
				"password": PASSWORD,
				"date_of_birth": default_child_birth_date(),
				"preferred_language": language,
			},
		)
		assert created.status_code == 201, created.text
		login = api.post("/auth/login", json={"username": username, "password": PASSWORD}).json()
		children[language] = {"username": username, "token": login["access_token"]}

	# The parent changing their own language changes nothing for the children.
	_choose(api, parent["token"], "gu")
	for language, child in children.items():
		assert _languages(api, child["token"]) == [language]

	# One child changing theirs leaves the others alone, and it is still there after signing in again.
	_choose(api, children["en"]["token"], "hi")
	assert _languages(api, children["en"]["token"]) == ["hi"]
	assert _languages(api, children["gu"]["token"]) == ["gu"]
	again = api.post("/auth/login", json={"username": children["en"]["username"], "password": PASSWORD}).json()
	assert again["user"]["preferred_language"] == "hi"
	assert _languages(api, again["access_token"]) == ["hi"]


def test_an_attempt_started_before_the_change_can_still_be_finished(api, quizzes):
	child = ready_child(api, language="en")["child"]
	started = start(api, child, quizzes["en"]["id"])
	_choose(api, child["token"], "hi")

	assert api.get(f"/quizzes/{quizzes['en']['id']}", child["token"]).status_code == 404
	result = submit(api, child, started["attempt_id"], correct_answers(quizzes["en"]))
	assert result.status_code == 200, result.text
	assert result.json()["stars_awarded"] == 5
	# It cannot be started again in the old language, so the app must not offer it.
	assert result.json()["can_retry"] is False
	assert [item["quiz_id"] for item in api.get("/quizzes/history", child["token"]).json()] == [quizzes["en"]["id"]]


# -- the daily quiz ----------------------------------------------------------------------------------


@pytest.mark.parametrize("language", ["hi", "gu"])
def test_todays_quiz_follows_a_language_change(api, daily, language):
	child = ready_child(api, language="en")["child"]
	assert _daily(api, child["token"])["id"] == daily["en"]["id"]
	before = _assignments(api, child["id"])[0].id

	_choose(api, child["token"], language)
	for _ in range(3):
		assert _daily(api, child["token"])["id"] == daily[language]["id"]
	rows = _assignments(api, child["id"])
	assert [(row.id, str(row.quiz_id)) for row in rows] == [(before, daily[language]["id"])]


def test_changing_language_keeps_attempts_rewards_and_earlier_days(api, daily):
	Assignment, Grant = get_model("DailyQuizAssignment"), get_model("QuizRewardGrant")
	ctx = ready_child(api, language="en")
	child = ctx["child"]
	today = datetime.now(UTC).date()
	api.session.add(
		Assignment(
			child_id=child["id"],
			family_id=ctx["family"]["id"],
			local_date=today - timedelta(days=1),
			quiz_id=daily["en"]["id"],
			created_at=datetime(2026, 1, 1),
		)
	)
	api.session.commit()
	quiz = _daily(api, child["token"])
	started = start(api, child, quiz["id"])
	assert submit(api, child, started["attempt_id"], correct_answers(daily["en"])).json()["stars_awarded"] == 5
	history = api.get("/quizzes/history", child["token"]).json()

	def ledger():
		grants = api.session.query(Grant.quiz_id, Grant.stars, Grant.xp).filter(Grant.child_id == child["id"]).all()
		return star_balance(api.session, child["id"]), xp_total(api.session, child["id"]), grants

	paid = ledger()
	_choose(api, child["token"], "hi")
	assert _daily(api, child["token"])["id"] == daily["hi"]["id"]
	assert _daily(api, child["token"])["id"] == daily["hi"]["id"]

	assert ledger() == paid
	assert api.get("/quizzes/history", child["token"]).json() == history
	assert [(row.local_date, str(row.quiz_id)) for row in _assignments(api, child["id"])] == [
		(today - timedelta(days=1), daily["en"]["id"]),
		(today, daily["hi"]["id"]),
	]


def test_the_daily_quiz_falls_back_to_english_and_recovers(api, daily):
	child = ready_child(api, language="gu")["child"]
	_unpublish(api, daily, "gu")
	assert _daily(api, child["token"])["language_code"] == "en"
	_quiz(api, daily["admin"], "gu")
	assert _daily(api, child["token"])["language_code"] == "gu"
	assert len(_assignments(api, child["id"])) == 1


def test_reassignment_uses_the_familys_own_day(api, daily):
	from app.services.daily_quiz_service import ensure_daily_quiz

	ctx = ready_child(api, language="en")
	child = api.session.query(get_model("ChildProfile")).filter_by(id=ctx["child"]["id"]).one()
	saved = api.patch(
		f"/settings/families/{ctx['family']['id']}",
		ctx["parent"]["token"],
		{"mission_settings": {"timezone": "Asia/Kolkata"}},
	)
	assert saved.status_code == 200, saved.text
	evening = datetime(2026, 3, 1, 18, 0, tzinfo=UTC)  # 23:30 on 1 March in India
	assert ensure_daily_quiz(api.session, child, evening)[2] == "created"
	api.session.commit()
	_choose(api, ctx["child"]["token"], "hi")
	# 01:30 on 2 March in India, still 1 March in UTC: a new day, not a change to yesterday's quiz.
	assert ensure_daily_quiz(api.session, child, evening + timedelta(hours=2))[::2] == (date(2026, 3, 2), "created")
	api.session.commit()
	assert [(row.local_date, str(row.quiz_id)) for row in _assignments(api, child.id)] == [
		(date(2026, 3, 1), daily["en"]["id"]),
		(date(2026, 3, 2), daily["hi"]["id"]),
	]


# -- real concurrency (separate committed connections; cleaned up afterwards) ------------------------


@pytest.fixture
def world(isolated_test_engine):
	"""A committed English child with an English quiz assigned on 1 July 2026, and a Hindi quiz to move to."""
	if not has_model("DailyQuizAssignment"):
		pytest.skip("apply migration 0035 to the test database to run the daily quiz tests")
	factory = sessionmaker(bind=isolated_test_engine, expire_on_commit=False, autoflush=False)
	User, Family, Child = get_model("User"), get_model("Family"), get_model("ChildProfile")
	Quiz, Question, Option = get_model("Quiz"), get_model("QuizQuestion"), get_model("QuizOption")
	Assignment = get_model("DailyQuizAssignment")
	ids = {}
	with factory() as session:
		user = User(full_name="Race Kid", role="child", preferred_language="en", email=f"{uuid4().hex}@example.com")
		session.add(user)
		session.flush()
		family = Family(family_name="Race", created_by=user.id)
		session.add(family)
		session.flush()
		child = Child(user_id=user.id, family_id=family.id, display_name="Kid", date_of_birth=date.fromisoformat(default_child_birth_date()))
		session.add(child)
		for language in ("en", "hi"):
			quiz = Quiz(
				title=f"Race {language}", subject="general", difficulty="easy", language_code=language, age_min=4, age_max=15,
				pass_percent=60, star_reward=5, xp_reward=10, allow_retry=True, is_published=True, revision=1,
			)
			session.add(quiz)
			session.flush()
			question = Question(quiz_id=quiz.id, position=1, prompt="1+1?", question_type="single")
			session.add(question)
			session.flush()
			session.add(Option(question_id=question.id, position=1, text="2", is_correct=True))
			ids[language] = quiz.id
		session.add(
			Assignment(child_id=child.id, family_id=family.id, local_date=date(2026, 7, 1), quiz_id=ids["en"], created_at=datetime(2026, 7, 1))
		)
		session.commit()
		ids.update(user=user.id, family=family.id, child=child.id)
	try:
		yield factory, ids
	finally:
		with factory() as session:
			quiz_ids = [ids["en"], ids["hi"]]
			session.query(Assignment).filter(Assignment.child_id == ids["child"]).delete(synchronize_session=False)
			questions = session.query(Question.id).filter(Question.quiz_id.in_(quiz_ids))
			session.query(Option).filter(Option.question_id.in_(questions)).delete(synchronize_session=False)
			session.query(Question).filter(Question.quiz_id.in_(quiz_ids)).delete(synchronize_session=False)
			session.query(Quiz).filter(Quiz.id.in_(quiz_ids)).delete(synchronize_session=False)
			session.query(Child).filter(Child.id == ids["child"]).delete(synchronize_session=False)
			session.query(Family).filter(Family.id == ids["family"]).delete(synchronize_session=False)
			session.query(User).filter(User.id == ids["user"]).delete(synchronize_session=False)
			session.commit()


NOON = datetime(2026, 7, 1, 12, tzinfo=UTC)


def _set_language(factory, ids, language) -> None:
	User = get_model("User")
	with factory() as session:
		session.query(User).filter(User.id == ids["user"]).update({User.preferred_language: language})
		session.commit()


def test_concurrent_requests_after_a_change_reassign_once(world):
	from app.services.daily_quiz_service import ensure_daily_quiz

	factory, ids = world
	Child, Assignment = get_model("ChildProfile"), get_model("DailyQuizAssignment")
	_set_language(factory, ids, "hi")
	barrier = Barrier(8)

	def go(_):
		with factory() as session:
			child = session.get(Child, ids["child"])
			barrier.wait()
			_, row, outcome = ensure_daily_quiz(session, child, NOON)
			session.commit()
			return outcome, row.quiz_id

	with ThreadPoolExecutor(8) as pool:
		results = list(pool.map(go, range(8)))
	assert {quiz_id for _, quiz_id in results} == {ids["hi"]}
	assert sorted(outcome for outcome, _ in results) == ["existing"] * 7 + ["reassigned"]
	with factory() as session:
		assert session.query(func.count(Assignment.id)).filter(Assignment.child_id == ids["child"]).scalar() == 1


def test_a_change_saved_by_another_request_is_seen_at_once(world):
	from app.services.daily_quiz_service import ensure_daily_quiz

	factory, ids = world
	with factory() as session:
		child = session.get(get_model("ChildProfile"), ids["child"])
		session.get(get_model("User"), ids["user"])  # loaded by authentication before the change is saved
		_set_language(factory, ids, "hi")
		_, row, outcome = ensure_daily_quiz(session, child, NOON)
		session.commit()
	assert (outcome, row.quiz_id) == ("reassigned", ids["hi"])
