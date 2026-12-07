"""Question factories for the quiz library batches.

They produce exactly the question dicts the original pack produces (``en_quizzes._single`` etc.), so every library
entry validates against ``app.schemas.quiz.QuizWrite`` and seeds through the same code path. True/false labels use
the same words as the original packs in each language.
"""

from __future__ import annotations

TRUE_FALSE_LABELS: dict[str, tuple[str, str]] = {
	"en": ("True", "False"),
	"hi": ("सही", "गलत"),
	"gu": ("સાચું", "ખોટું"),
}


def S(prompt: str, options: list[str], correct_index: int, explanation: str) -> dict:
	"""Single-answer question: exactly one correct option."""
	return {
		"prompt": prompt,
		"question_type": "single",
		"explanation": explanation,
		"options": [{"text": text, "is_correct": i == correct_index} for i, text in enumerate(options)],
	}


def M(prompt: str, options: list[str], correct_indices: set[int], explanation: str) -> dict:
	"""Multiple-answer question: at least one correct and at least one incorrect option."""
	return {
		"prompt": prompt,
		"question_type": "multiple",
		"explanation": explanation,
		"options": [{"text": text, "is_correct": i in correct_indices} for i, text in enumerate(options)],
	}


def tf(language: str):
	"""A true/false factory using the original pack's labels for ``language``."""
	true_label, false_label = TRUE_FALSE_LABELS[language]

	def T(prompt: str, answer: bool, explanation: str) -> dict:
		return {
			"prompt": prompt,
			"question_type": "true_false",
			"explanation": explanation,
			"options": [
				{"text": true_label, "is_correct": answer},
				{"text": false_label, "is_correct": not answer},
			],
		}

	return T
