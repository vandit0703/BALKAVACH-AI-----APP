"""Safe, offline expansion for the Panda entertainment catalogue."""

from __future__ import annotations

from dataclasses import dataclass
import hashlib
import logging
import re
import threading
from datetime import datetime, timezone
import unicodedata
from difflib import SequenceMatcher

from app.content.panda_entertainment import EntertainmentItem

logger = logging.getLogger(__name__)

EXPANSION_THRESHOLD = 10
_EXPANSION_LOCK = threading.RLock()
_INSERTED_IDS: set[str] = set()

_DEVANAGARI = re.compile(r"[ऀ-ॿ]")
_GUJARATI = re.compile(r"[઀-૿]")
_UNSAFE = re.compile(r"\b(kill|suicide|bomb|weapon|password|sex|drugs?)\b|हत्य|खून|આત્મહત્યા|બોમ્બ", re.I)
_LATIN_LONG = re.compile(r"[A-Za-z]{5,}")


@dataclass(frozen=True)
class ExpansionCandidate:
	category: str
	subcategory: str
	en: str
	hi: str
	gu: str
	age_min: int
	age_max: int
	difficulty: str
	answer: str | None
	follow_up: str
	source: str


_CURATED_CANDIDATES: tuple[ExpansionCandidate, ...] = (
	ExpansionCandidate("jokes", "animal", "Animal joke: Why did the owl bring a notebook? It wanted to write down its night ideas!", "जानवरों का मज़ाक: उल्लू ने नोटबुक क्यों लाई? वह रात के अच्छे विचार लिखना चाहता था!", "પ્રાણીનો જોક: ઘુવડ નોટબુક કેમ લાવ્યું? રાત્રિના સરસ વિચારો લખવા માંગતું હતું!", 4, 15, "easy", None, "Would you like another joke?", "Curated offline BalKavach safe joke."),
	ExpansionCandidate("jokes", "school", "School joke: Why did the eraser sit near the pencil? It wanted to correct its friend!", "स्कूल मज़ाक: रबड़ पेंसिल के पास क्यों बैठी? वह अपने दोस्त की गलतियाँ सुधारना चाहती थी!", "શાળાનો જોક: રબર પેન્સિલ પાસે કેમ બેઠી? પોતાના મિત્રની ભૂલો સુધારવા માંગતી હતી!", 4, 15, "easy", None, "Would you like another joke?", "Curated offline BalKavach safe joke."),
	ExpansionCandidate("facts", "science", "Fact: A prism can separate white light into several colours.", "तथ्य: प्रिज़्म सफ़ेद प्रकाश को कई रंगों में बाँट सकता है।", "હકીકત: પ્રિઝમ સફેદ પ્રકાશને અનેક રંગોમાં અલગ કરી શકે છે.", 4, 15, "easy", None, "Would you like another fact?", "Curated offline educational fact."),
	ExpansionCandidate("facts", "nature", "Fact: Worm tunnels help air and water move through soil.", "तथ्य: केंचुए की सुरंगें मिट्टी में हवा और पानी पहुँचाने में मदद करती हैं।", "હકીકત: કেঁચરાની બોરો માટીમાં હવા અને પાણી ખસેડવા મદદ કરે છે.", 4, 15, "easy", None, "Would you like another fact?", "Curated offline educational fact."),
	ExpansionCandidate("riddles", "easy", "Riddle: I open without hands and help you enter a room. What am I?", "पहेली: मैं हाथों के बिना खुलता हूँ और कमरे में जाने में मदद करता हूँ। मैं क्या हूँ?", "કોયડો: હું હાથ વગર ખુલી શકું છું અને ઓરડામાં જવા મદદ કરું છું. હું શું છું?", 4, 15, "easy", "A door", "Would you like another riddle?", "Curated offline child-safe riddle."),
	ExpansionCandidate("stories", "kindness", "Mina's Kindness Story: Mina sees a bird helping a tired friend and makes a warm nest together.", "मिना की दयालु कहानी: मिना एक थके पक्षी को मदद करते हुए देखती है और मिलकर गर्म घोंसला बनाती है।", "મીનાની દયાની વાર્તા: મીના થાકેલા પક્ષીને મદદ કરતાં જુએ છે અને મળીને ગરમ ગંદોલ બનાવે છે.", 4, 15, "easy", None, "What would you do next?", "Curated offline child-safe story."),
	ExpansionCandidate("games", "memory", "Memory challenge: Name banana, mango and apple backwards.", "याद करने का खेल: केला, आम और सेब को उलटे क्रम में नाम बताओ।", "યાદ કરવાની રમત: કેળા, કેરી અને સફરજનના નામ ઊલટા ક્રમમાં કહો.", 4, 15, "easy", "apple mango banana", "Can you say them in forward order?", "Curated offline memory game."),
	ExpansionCandidate("quizzes", "science", "True or false: A magnet can attract iron.", "सही या गलत: चुम्बक लोहे को आकर्षित कर सकता है।", "સત્ય કે અસત્ય: ચુંબક લોહાને आकर्षિત કરી શકે છે.", 4, 15, "easy", "True", "Choose true or false.", "Curated offline educational quiz."),
)


def stable_content_id(candidate: ExpansionCandidate) -> str:
	payload = "\u001f".join((candidate.category, candidate.subcategory, candidate.en, candidate.hi, candidate.gu))
	return f"expanded-{candidate.category}-{hashlib.sha256(payload.encode('utf-8')).hexdigest()[:20]}"


def normalize_content(text: str) -> str:
	text = unicodedata.normalize("NFKC", text or "").casefold()
	text = re.sub(r"[^\w\sऀ-ॿ઀-૿]", " ", text)
	text = re.sub(r"\b(joke|fact|riddle|story|game|challenge|quiz|tathy|tatthya)\b", " ", text)
	text = re.sub(r"\d+", " ", text)
	return re.sub(r"\s+", " ", text).strip()


def _validation_failure(candidate: ExpansionCandidate, existing: tuple[EntertainmentItem, ...]) -> str | None:
	for locale, text, script in (("hi", candidate.hi, _DEVANAGARI), ("gu", candidate.gu, _GUJARATI)):
		if not script.search(text):
			return f"missing_native_script:{locale}"
		if _LATIN_LONG.search(text):
			return f"embedded_long_latin:{locale}"
	for text in (candidate.en, candidate.hi, candidate.gu):
		if not text or not text.strip():
			return "required_field_missing"
		if _UNSAFE.search(text):
			return "unsafe_content"
	if candidate.age_min < 4 or candidate.age_max > 15 or candidate.age_min > candidate.age_max:
		return "invalid_age_suitability"
	candidate_values = tuple(normalize_content(value) for value in (candidate.en, candidate.hi, candidate.gu))
	for item in existing:
		item_values = tuple(normalize_content(value) for value in (item.en, item.hi, item.gu))
		for candidate_value, item_value in zip(candidate_values, item_values):
			if candidate_value == item_value:
				return "exact_duplicate"
			if candidate_value and item_value and SequenceMatcher(None, candidate_value, item_value).ratio() >= 0.88:
				return "near_duplicate"
	return None


def needs_expansion(category: str, age_years: int | None, recent_ids: tuple[str, ...], eligible_count: int, eligible_ids: tuple[str, ...] = ()) -> bool:
	recent = set(recent_ids)
	if eligible_ids:
		remaining = sum(1 for content_id in eligible_ids if content_id not in recent)
	else:
		remaining = max(0, eligible_count - len(recent))
	return remaining <= EXPANSION_THRESHOLD


def _candidate_item(candidate: ExpansionCandidate) -> EntertainmentItem:
	return EntertainmentItem(
		id=stable_content_id(candidate),
		category=candidate.category,
		subcategory=candidate.subcategory,
		en=candidate.en,
		hi=candidate.hi,
		gu=candidate.gu,
		age_min=candidate.age_min,
		age_max=candidate.age_max,
		difficulty=candidate.difficulty,
		answer=candidate.answer,
		follow_up=candidate.follow_up,
		source=candidate.source,
	)


def expand_catalogue(existing: tuple[EntertainmentItem, ...], category: str, count: int = 2, session=None) -> tuple[EntertainmentItem, ...]:
	"""Validate and approve a few offline candidates without external providers."""
	approved: list[EntertainmentItem] = []
	with _EXPANSION_LOCK:
		for candidate in _CURATED_CANDIDATES:
			if candidate.category != category:
				continue
			candidate_id = stable_content_id(candidate)
			if candidate_id in _INSERTED_IDS:
				continue
			failure = _validation_failure(candidate, existing + tuple(approved))
			if failure:
				if session is not None:
					persist_rejected(session, candidate, failure)
				logger.warning("Panda expansion rejected candidate_id=%s category=%s reason=%s", candidate_id, category, failure)
				continue
			if session is not None and not persist_approved(session, candidate):
				logger.warning("Panda expansion persistence deferred candidate_id=%s category=%s", candidate_id, category)
				continue
			_INSERTED_IDS.add(candidate_id)
			approved.append(_candidate_item(candidate))
			logger.info("Panda expansion approved candidate_id=%s category=%s source=offline_curated", candidate_id, category)
			if len(approved) >= count:
				break
	return tuple(approved)


def persist_rejected(session, candidate: ExpansionCandidate, reason: str) -> bool:
	"""Record a rejected candidate without exposing it or inserting an entry."""
	try:
		from app.db.base import get_model, has_model
		if not has_model("PandaEntertainmentExpansionAudit"):
			return False
		Audit = get_model("PandaEntertainmentExpansionAudit")
		session.add(Audit(
			candidate_id=stable_content_id(candidate),
			category=candidate.category,
			source=candidate.source,
			validation_status="rejected",
			approval_status="rejected",
			rejection_reason=reason,
		))
		session.commit()
		return True
	except Exception:
		session.rollback()
		logger.warning("Panda expansion rejection audit failed candidate_category=%s", candidate.category)
		return False


def load_approved(session, category: str) -> tuple[EntertainmentItem, ...]:
	"""Load only approved, validated expansion rows for this category."""
	try:
		from app.db.base import get_model, has_model
		if not has_model("PandaEntertainmentEntry"):
			return ()
		Entry = get_model("PandaEntertainmentEntry")
		rows = (
			session.query(Entry)
				.filter(
					Entry.category == category,
					Entry.validation_status == "validated",
					Entry.approval_status == "approved",
				)
				.all()
		)
		return tuple(
			EntertainmentItem(
				id=row.id,
				category=row.category,
				subcategory=row.subcategory,
				en=row.en,
				hi=row.hi,
				gu=row.gu,
				age_min=row.age_min,
				age_max=row.age_max,
				difficulty=row.difficulty,
				answer=row.answer,
				follow_up=row.follow_up,
				source=row.source,
			)
			for row in rows
		)
	except Exception:
		logger.warning("Panda approved expansion unavailable category=%s", category)
		return ()


def persist_approved(session, candidate: ExpansionCandidate) -> bool:
	"""Persist a validated candidate and audit record, guarded by stable ID."""
	try:
		from app.db.base import get_model, has_model
		if not has_model("PandaEntertainmentEntry"):
			return False
		Entry = get_model("PandaEntertainmentEntry")
		Audit = get_model("PandaEntertainmentExpansionAudit") if has_model("PandaEntertainmentExpansionAudit") else None
		candidate_id = stable_content_id(candidate)
		from app.content.panda_entertainment import ENTERTAINMENT_LIBRARY
		db_rows = session.query(Entry).filter(Entry.category == candidate.category).all()
		existing = tuple(
			EntertainmentItem(
				id=row.id, category=row.category, subcategory=row.subcategory,
				en=row.en, hi=row.hi, gu=row.gu,
				age_min=row.age_min, age_max=row.age_max,
				difficulty=row.difficulty, answer=row.answer,
				follow_up=row.follow_up, source=row.source,
			)
			for row in db_rows
		)
		failure = _validation_failure(candidate, tuple(ENTERTAINMENT_LIBRARY) + existing)
		if failure:
			persist_rejected(session, candidate, failure)
			return False
		if session.query(Entry).filter(Entry.id == candidate_id).first() is not None:
			return True
		now = datetime.now(timezone.utc)
		session.add(Entry(
			id=candidate_id,
			category=candidate.category,
			subcategory=candidate.subcategory,
			en=candidate.en,
			hi=candidate.hi,
			gu=candidate.gu,
			age_min=candidate.age_min,
			age_max=candidate.age_max,
			difficulty=candidate.difficulty,
			answer=candidate.answer,
			follow_up=candidate.follow_up,
			source=candidate.source,
			validation_status="validated",
			approval_status="approved",
			approved_at=now,
		))
		if Audit is not None:
			session.add(Audit(
				candidate_id=candidate_id,
				category=candidate.category,
				source=candidate.source,
				validation_status="validated",
				approval_status="approved",
				rejection_reason=None,
			))
		session.commit()
		return True
	except Exception:
		session.rollback()
		logger.warning("Panda approved expansion persist failed candidate_category=%s", candidate.category)
		return False
