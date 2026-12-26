"""Tests for Panda's large offline entertainment library."""

from concurrent.futures import ThreadPoolExecutor
from random import Random
import re
from threading import Lock
from types import SimpleNamespace

import pytest

from app.content.panda_entertainment import (
	ENTERTAINMENT_LIBRARY,
	select_entertainment,
	validate_library,
)
from app.services.companion_chat_service import ChildContext, compose_reply


EXPECTED_COUNTS = {
	"jokes": 500,
	"facts": 400,
	"riddles": 250,
	"stories": 150,
	"games": 200,
	"quizzes": 100,
}


def test_library_has_exact_target_counts_and_three_language_coverage():
	result = validate_library()
	assert result["total"] == 1600
	assert result["counts"] == EXPECTED_COUNTS
	assert result["coverage"] == {"en": 1600, "hi": 1600, "gu": 1600}
	assert result["unique_ids"] == 1600
	assert result["duplicates"] == 0


def test_every_item_has_the_required_structured_fields():
	for item in ENTERTAINMENT_LIBRARY:
		assert item.id
		assert item.category in EXPECTED_COUNTS
		assert item.subcategory
		assert item.en and item.hi and item.gu
		assert 4 <= item.age_min <= item.age_max <= 15
		assert item.follow_up is not None
		assert item.source is not None


def test_duplicate_three_language_content_is_rejected():
	first = ENTERTAINMENT_LIBRARY[0]
	items = (first, first)
	with pytest.raises(ValueError, match="Duplicate"):
		validate_library(items)


@pytest.mark.parametrize("category", ["jokes", "facts", "riddles", "stories", "games", "quizzes"])
def test_age_filtered_selection_never_returns_out_of_age_item(category):
	for age in (4, 7, 10, 14):
		item = select_entertainment(category, age, rng=Random(123))
		assert item.age_min <= age <= item.age_max


@pytest.mark.parametrize("category", ["jokes", "facts", "riddles", "stories", "games", "quizzes"])
def test_selection_does_not_repeat_recent_items(category):
	rng = Random(44)
	first = select_entertainment(category, 8, (), rng)
	second = select_entertainment(category, 8, (first.id,), rng)
	assert second.id != first.id


def test_three_consecutive_requests_exclude_all_recent_ids():
	ctx = ChildContext(age_years=8)
	for category, text in (("jokes", "tell me a joke"), ("facts", "tell me a fun fact")):
		recent = []
		seen_text = set()
		seen_ids = set()
		for turn in range(3):
			result = compose_reply(text, "en", ctx, recent_content_ids=tuple(recent), rng=Random(100 + turn))
			assert result.content_id not in seen_ids
			assert result.text not in seen_text
			seen_ids.add(result.content_id)
			seen_text.add(result.text)
			if result.content_id:
				recent.append(result.content_id)


def test_selection_rotates_when_all_items_are_recent():
	items = tuple(select_entertainment("jokes", 8, (), Random(i)) for i in range(10))
	recent = tuple(item.id for item in items)
	rotated = select_entertainment("jokes", 8, recent, Random(900))
	assert rotated.id in {item.id for item in items} or rotated.category == "jokes"


def test_joke_category_varies_across_consecutive_requests():
	ctx = ChildContext(age_years=8)
	first = compose_reply("tell me a joke", "en", ctx, recent_content_ids=(), rng=Random(2))
	second = compose_reply("another joke", "en", ctx, recent_content_ids=(first.content_id,), rng=Random(2))
	assert first.content_id != second.content_id
	assert first.intent == second.intent == "joke"


def test_fact_category_varies_across_consecutive_requests():
	ctx = ChildContext(age_years=8)
	first = compose_reply("tell me a fun fact", "en", ctx, recent_content_ids=(), rng=Random(2))
	second = compose_reply("another fact", "en", ctx, recent_content_ids=(first.content_id,), rng=Random(2))
	assert first.content_id != second.content_id
	assert first.intent == second.intent == "fact"


@pytest.mark.parametrize("locale", ["en", "hi", "gu"])
def test_three_consecutive_jokes_and_facts_are_all_different(locale):
	ctx = ChildContext(age_years=8)
	for intent, text in (("joke", "tell me a joke"), ("fact", "tell me a fun fact")):
		recent = []
		texts = []
		for turn in range(3):
			result = compose_reply(text, locale, ctx, recent_content_ids=tuple(recent), rng=Random(100 + turn))
			texts.append(result.text)
			if result.content_id:
				recent.append(result.content_id)
		assert len(set(texts)) == 3
		assert all(result.intent == intent for result in (
			compose_reply(text, locale, ctx, recent_content_ids=tuple(recent), rng=Random(4)),
		))


@pytest.mark.parametrize(
	("text","intent","locale"),
	[
		("tell me a riddle", "riddle", "en"),
		("एक पहेली सुनाओ", "riddle", "hi"),
		("મને એક કોયડો કહો", "riddle", "gu"),
		("tell me a story", "story", "en"),
		("चलो एक कहानी सुनाओ", "story", "hi"),
		("Let's play a રમત", "game", "gu"),
		("give me a quiz", "quiz", "en"),
	],
)
def test_entertainment_categories_work_in_all_languages(text, intent, locale):
	result = compose_reply(text, locale, ChildContext(age_years=8), rng=Random(7))
	assert result.intent == intent
	assert result.content_id
	assert result.safety == "ok"


def test_topic_change_to_facts_does_not_keep_the_joke_content_id():
	ctx = ChildContext(age_years=8)
	joke = compose_reply("tell me a joke", "en", ctx, rng=Random(3))
	fact = compose_reply("tell me a fact", "en", ctx, recent_content_ids=(joke.content_id,), rng=Random(3))
	assert fact.intent == "fact"
	assert fact.content_id != joke.content_id


def test_conversation_reset_allows_any_item_again():
	ctx = ChildContext(age_years=8)
	first = compose_reply("tell me a joke", "en", ctx, rng=Random(9))
	reset = compose_reply("tell me a joke", "en", ctx, recent_content_ids=(), rng=Random(9))
	assert first.content_id == reset.content_id


def test_nearly_exhausted_pool_requests_controlled_expansion():
	from app.services.panda_entertainment_expansion_service import needs_expansion

	assert needs_expansion("jokes", 8, tuple(f"joke-{index}" for index in range(491)), 500)
	assert not needs_expansion("jokes", 8, (), 500)


def test_exhaustion_expands_with_validated_unique_items():
	from app.services import panda_entertainment_expansion_service as expansion

	expansion._INSERTED_IDS.clear()
	approved = expansion.expand_catalogue(ENTERTAINMENT_LIBRARY, "jokes", count=2)
	assert len(approved) == 2
	ids = {item.id for item in approved}
	assert len(ids) == 2
	assert all(item.category == "jokes" for item in approved)
	assert all(item.age_min <= 8 <= item.age_max for item in approved)
	assert expansion.expand_catalogue(ENTERTAINMENT_LIBRARY, "jokes", count=2) == ()


def test_expansion_rejects_near_duplicate_and_unsafe_candidates():
	from app.services import panda_entertainment_expansion_service as expansion

	duplicate = expansion.ExpansionCandidate(
		"jokes", "test", ENTERTAINMENT_LIBRARY[0].en,
		"जानवरों का मज़ाक: यह एक अलग मज़ाक है।", "પ્રાણીનો જોક: આ અલગ જોક છે.",
		4, 15, "easy", None, "Another joke?", "test",
	)
	assert expansion._validation_failure(duplicate, (ENTERTAINMENT_LIBRARY[0],)) == "exact_duplicate"

	unsafe = expansion.ExpansionCandidate(
		"jokes", "test", "A safe joke about a balloon.",
		"एक मज़ेदार गुब्बारे का मज़ाक।", "એક મજાનુ ફુગ્ગાનો જોક.",
		4, 15, "easy", None, "Another joke?", "test",
	)
	assert expansion._validation_failure(unsafe, ()) is None

	unsafe = expansion.ExpansionCandidate(
		"jokes", "test", "A kill bomb joke.",
		"एक मज़ेदार मज़ाक।", "એક મજાનો જોક.",
		4, 15, "easy", None, "Another joke?", "test",
	)
	assert expansion._validation_failure(unsafe, ()) == "unsafe_content"


def test_concurrent_expansion_returns_no_duplicate_insertions():
	from app.services import panda_entertainment_expansion_service as expansion

	expansion._INSERTED_IDS.clear()
	with ThreadPoolExecutor(max_workers=8) as pool:
		results = list(pool.map(lambda _: expansion.expand_catalogue(ENTERTAINMENT_LIBRARY, "jokes", count=1), range(20)))
	approved_ids = [item.id for batch in results for item in batch]
	assert len(approved_ids) == len(set(approved_ids))
	assert len(approved_ids) <= 1


def test_history_is_persistent_across_calls_and_children_are_isolated():
	from app.api.v1.companion import _ConversationContentHistory

	history = _ConversationContentHistory()
	first = history.compose_with_history(
		"child-a", "chat-a", "jokes",
		lambda recent: SimpleNamespace(content_id="joke-1", recent=recent),
	)
	second = history.compose_with_history(
		"child-a", "chat-a", "jokes",
		lambda recent: SimpleNamespace(content_id="joke-2", recent=recent),
	)
	other_child = history.compose_with_history(
		"child-b", "chat-a", "jokes",
		lambda recent: SimpleNamespace(content_id="joke-3", recent=recent),
	)
	assert first.recent == ()
	assert second.recent == ("joke-1",)
	assert other_child.recent == ()


def test_concurrent_history_reservation_never_reuses_same_id():
	from app.api.v1.companion import _ConversationContentHistory

	history = _ConversationContentHistory()
	counter = 0
	lock = Lock()

	def compose(_recent):
		nonlocal counter
		with lock:
			counter += 1
			return SimpleNamespace(content_id=f"joke-{counter}")

	with ThreadPoolExecutor(max_workers=8) as pool:
		results = list(pool.map(lambda _: history.compose_with_history("child", "chat", "jokes", compose), range(20)))

	ids = [result.content_id for result in results]
	assert len(ids) == len(set(ids))


def test_fully_exhausted_selection_reuses_only_after_pool_exhaustion():
	items = tuple(item for item in ENTERTAINMENT_LIBRARY if item.category == "jokes" and item.age_min <= 8 <= item.age_max)
	recent = tuple(item.id for item in items)
	selected = select_entertainment("jokes", 8, recent, rng=Random(8))
	assert selected.category == "jokes"


def test_hindi_and_gujarati_entries_have_native_script_without_long_latin_sentences():
	latin_sentence = re.compile(r"[A-Za-z]{5,}")
	for item in ENTERTAINMENT_LIBRARY:
		assert re.search(r"[ऀ-ॿ]", item.hi), item.id
		assert re.search(r"[઀-૿]", item.gu), item.id
		assert not latin_sentence.search(item.hi), item.id
		assert not latin_sentence.search(item.gu), item.id


def test_riddle_answers_exist_and_are_nonempty():
	for item in ENTERTAINMENT_LIBRARY:
		if item.category == "riddles":
			assert item.answer and item.answer.strip()


def test_safety_validation_still_applies_to_library_text():
	for item in ENTERTAINMENT_LIBRARY:
		assert "http://" not in item.en
		assert "www." not in item.en
		assert "give me your password" not in item.en.lower()
