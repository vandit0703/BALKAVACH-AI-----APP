"""The full quiz library: the original 30-quiz pack plus the expansion topics in en, hi and gu (501 quizzes).

Content lives in batch modules named ``{language}_{nn}.py`` (``en_01.py``, ``hi_01.py``, ``gu_01.py`` ...). Each
defines ``CONTENT = {topic_key: (title, description, [questions])}``; the shared, language-neutral settings of every
topic (subject, difficulty, ages, rewards) come from ``topics.TOPICS``. Entries are built in the original pack's exact
shape -- ``{"slug": ..., "quiz": {...QuizWrite fields...}}`` -- so the same validation and seeding code applies and
the slug still derives the deterministic UUID5 id (``app.content.quizzes.quiz_uuid``).

Structural problems found while assembling (a topic missing from ``TOPICS``, a topic written twice in one language)
are not raised here: they are collected in ``LIBRARY_PROBLEMS`` and reported by the validator, so a broken batch
fails ``seed-quizzes --pack library --dry-run`` with a readable message instead of an import error.
"""

from __future__ import annotations

import importlib
import pkgutil

from app.content.quizzes import QUIZ_PACK
from app.content.quizzes.library.topics import LANGUAGES, TOPICS, TOPICS_BY_KEY, Topic


def _load_content() -> tuple[dict[str, dict[str, tuple]], list[str]]:
	content: dict[str, dict[str, tuple]] = {language: {} for language in LANGUAGES}
	problems: list[str] = []
	for info in sorted(pkgutil.iter_modules(__path__), key=lambda module: module.name):
		language, _, rest = info.name.partition("_")
		if language not in LANGUAGES or not rest.isdigit():
			continue
		module = importlib.import_module(f"{__name__}.{info.name}")
		for key, value in module.CONTENT.items():
			if key in content[language]:
				problems.append(f"{language}-{key}: topic written twice ({info.name})")
				continue
			if key not in TOPICS_BY_KEY:
				problems.append(f"{language}-{key}: not in topics.TOPICS ({info.name})")
				continue
			content[language][key] = value
	return content, problems


def _entry(topic: Topic, language: str, title: str, description: str, questions: list[dict]) -> dict:
	return {
		"slug": topic.slug(language),
		"quiz": {
			"title": title,
			"description": description,
			"subject": topic.subject,
			"difficulty": topic.difficulty,
			"language_code": language,
			"age_min": topic.age_min,
			"age_max": topic.age_max,
			"pass_percent": topic.pass_percent,
			"star_reward": topic.star_reward,
			"xp_reward": topic.xp_reward,
			"allow_retry": True,
			"questions": list(questions),
		},
	}


CONTENT, LIBRARY_PROBLEMS = _load_content()

EXPANSION_PACK: tuple[dict, ...] = tuple(
	_entry(topic, language, *CONTENT[language][topic.key])
	for topic in TOPICS
	for language in LANGUAGES
	if topic.key in CONTENT[language]
)

# The original 30 come first and are byte-for-byte the existing pack (same slugs, same ids, same content).
LIBRARY_PACK: tuple[dict, ...] = (*QUIZ_PACK, *EXPANSION_PACK)

# 10 original topics + 157 expansion topics, each in en/hi/gu.
EXPECTED_LIBRARY_TOTAL = len(QUIZ_PACK) + len(TOPICS) * len(LANGUAGES)
