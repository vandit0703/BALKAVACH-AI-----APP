"""Panda conversation endpoint (child only, read-only, nothing persisted)."""

from collections import OrderedDict
import logging
from threading import Lock
from time import monotonic

from fastapi import APIRouter, Depends
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.dependencies import require_child
from app.core.exceptions import APIError
from app.core.rate_limit import FixedWindowLimiter, enforce
from app.db.base import get_model
from app.db.session import get_db
from app.schemas.companion import (
	CompanionChatReply,
	CompanionChatRequest,
	CompanionVoiceConsentPublic,
	PandaChatAccessPublic,
)
from app.services import panda_chat_access_service as panda_chat_access
from app.services import panda_voice_consent_service as panda_voice
from app.services import panda_access_service as panda_access
from app.services.companion_chat_service import (
	ChildContext,
	compose_reply,
	detect_intent,
	normalize_locale,
	detect_locale,
	safe_first_name,
)

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/companion", tags=["companion"])

# 20 turns a minute per child is far above a real conversation and stops loops.
CHAT_RATE_LIMIT = 20
CHAT_RATE_WINDOW_SECONDS = 60
chat_limiter = FixedWindowLimiter()


class _TurnCache:
	"""Replies to recent turn ids, so a duplicate request is answered once."""

	def __init__(self, ttl_seconds: float = 120, capacity: int = 5000) -> None:
		self._items: OrderedDict[tuple[str, str, str, str], tuple[float, CompanionChatReply]] = OrderedDict()
		self._ttl = ttl_seconds
		self._capacity = capacity
		self._lock = Lock()

	def get(self, key: tuple[str, str, str, str]) -> CompanionChatReply | None:
		with self._lock:
			hit = self._items.get(key)
			if hit is None or monotonic() - hit[0] > self._ttl:
				self._items.pop(key, None)
				return None
			return hit[1]

	def put(self, key: tuple[str, str, str, str], reply: CompanionChatReply) -> None:
		with self._lock:
			self._items[key] = (monotonic(), reply)
			self._items.move_to_end(key)
			while len(self._items) > self._capacity:
				self._items.popitem(last=False)


turn_cache = _TurnCache()


def _lock_entertainment_rotation(session: Session, child_id: str, conversation_id: str, category: str) -> None:
	"""Serialize one child/conversation/category across API processes in PostgreSQL."""
	try:
		bind = getattr(session, "bind", None)
		if bind is not None and getattr(bind, "dialect", None) is not None:
			if bind.dialect.name != "postgresql":
				return
		else:
			return
		key = f"panda:{child_id}:{conversation_id}:{category}"
		session.execute(text("SELECT pg_advisory_xact_lock(hashtext(:key))"), {"key": key})
	except Exception:
		logger.warning("Panda cross-process entertainment lock unavailable")


class _ConversationContentHistory:
	"""Recent entertainment IDs, isolated by child and conversation."""

	def __init__(self, capacity: int = 50) -> None:
		self._items: dict[tuple[str, str, str], list[str]] = {}
		self._capacity = capacity
		self._lock = Lock()

	def get(self, child_id: str, conversation_id: str, category: str) -> tuple[str, ...]:
		with self._lock:
			return tuple(self._items.get((child_id, conversation_id, category), ()))

	def add(self, child_id: str, conversation_id: str, category: str, content_id: str | None) -> None:
		if not content_id:
			return
		key = (child_id, conversation_id, category)
		with self._lock:
			items = self._items.setdefault(key, [])
			if content_id in items:
				items.remove(content_id)
			items.append(content_id)
			if len(items) > self._capacity:
				del items[:len(items) - self._capacity]

	def compose_with_history(
		self,
		child_id: str,
		conversation_id: str,
		category: str,
		compose,
	):
		"""Atomically read a category history, compose, and record its result."""
		key = (child_id, conversation_id, category)
		with self._lock:
			recent = tuple(self._items.get(key, ()))
			reply = compose(recent)
			content_id = getattr(reply, "content_id", None)
			if content_id:
				items = self._items.setdefault(key, [])
				if content_id in items:
					items.remove(content_id)
				items.append(content_id)
				if len(items) > self._capacity:
					del items[:len(items) - self._capacity]
			return reply


content_history = _ConversationContentHistory()


def load_child_context(session: Session, child) -> tuple[ChildContext, str]:
	"""Read-only snapshot of what Panda may mention. Each part is optional: a
	failure leaves that part unknown rather than failing the conversation."""
	first_name = safe_first_name(getattr(child, "display_name", None))
	language = "en"
	try:
		User = get_model("User")
		language = session.query(User.preferred_language).filter(User.id == child.user_id).scalar() or "en"
	except Exception:  # noqa: BLE001 - optional context
		logger.warning("Companion: preferred language unavailable")

	video: dict = {}
	try:
		from app.services.video_entitlement_service import get_child_video_allowance_today

		video = get_child_video_allowance_today(session, child.id, child.family_id)
	except Exception:  # noqa: BLE001
		logger.warning("Companion: video allowance unavailable")
		session.rollback()

	mission_title = mission_status = None
	mission_data_available = None
	try:
		Assignment = get_model("DailyMissionAssignment")
		row = (
			session.query(Assignment)
			.filter(
				Assignment.child_id == child.id,
				Assignment.is_current.is_(True),
				Assignment.status.in_(["selected", "in_progress", "pending_parent_approval", "approved", "rejected"]),
			)
			.order_by(Assignment.local_date.desc())
			.first()
		)
		mission_data_available = True
		if row is not None:
			mission_title = (row.snapshot or {}).get("title")
			mission_status = row.status
	except Exception:  # noqa: BLE001
		logger.warning("Companion: active mission unavailable")
		mission_data_available = False
		session.rollback()

	streak_days = None
	streak_data_available = None
	try:
		from app.services.streak_service import compute_streak_state

		streak_days = int(compute_streak_state(session, child.id, child.family_id).get("current_streak") or 0)
		streak_data_available = True
	except Exception:  # noqa: BLE001
		logger.warning("Companion: streak unavailable")
		streak_data_available = False
		session.rollback()

	stars = total_xp = None
	try:
		from app.services.ledger_service import star_balance, xp_total

		stars = star_balance(session, child.id)
		total_xp = xp_total(session, child.id)
	except Exception:  # noqa: BLE001
		logger.warning("Companion: reward balance unavailable")
		session.rollback()

	age_years = None
	if getattr(child, "date_of_birth", None) is not None:
		try:
			from app.services.video_service import child_age

			age_years = child_age(child)
		except Exception:  # noqa: BLE001
			logger.warning("Companion: child age unavailable")

	ctx = ChildContext(
		first_name=first_name,
		video_remaining_seconds=video.get("remaining_seconds"),
		video_exhausted=video.get("is_exhausted"),
		video_earned_today_seconds=video.get("total_earned_today_seconds"),
		mission_title=mission_title if isinstance(mission_title, str) else None,
		mission_status=mission_status,
		mission_data_available=mission_data_available,
		streak_days=streak_days,
		streak_data_available=streak_data_available,
		star_balance=stars,
		total_xp=total_xp,
		age_years=age_years,
	)
	return ctx, language


@router.post("/chat", response_model=CompanionChatReply)
def companion_chat(
	request: CompanionChatRequest,
	child=Depends(require_child),
	session: Session = Depends(get_db),
) -> CompanionChatReply:
	if not panda_access.enabled(session, child.id, "chat_enabled"):
		raise APIError(403, "panda_chat_disabled", "Panda is turned off for this profile. Ask your parent for help.")
	if not panda_chat_access.chat_allowed(session, child.id):
		raise APIError(
			403,
			"panda_chat_access_required",
			"Ask your parent to approve Panda chat first.",
		)
	if request.input == "text" and not panda_access.enabled(session, child.id, "text_enabled"):
		raise APIError(403, "panda_text_disabled", "Panda text chat is turned off for this profile. Ask your parent for help.")
	if request.input == "voice" and not panda_access.enabled(session, child.id, "voice_enabled"):
		raise APIError(403, "panda_voice_disabled", "Panda voice conversation is turned off for this profile. Ask your parent for help.")
	if request.input == "voice" and not panda_access.enabled(session, child.id, "speech_recognition_enabled"):
		raise APIError(403, "panda_speech_recognition_disabled", "Speech recognition is turned off for this profile. Ask your parent for help.")
	if request.input == "voice" and not panda_voice.voice_turn_allowed(session, child.id, request.speech):
		# Checked before the duplicate cache so a withdrawal applies at once.
		raise APIError(
			403,
			"panda_voice_consent_required",
			"A parent has not agreed to Talk to Panda using the microphone.",
		)
	ctx, preferred = load_child_context(session, child)
	conversation_id = request.conversation_id or "default"
	selected_locale = normalize_locale(request.locale or preferred)
	locale = detect_locale(request.text, selected_locale)
	key = (str(child.id), str(request.turn_id), conversation_id, locale)
	cached = turn_cache.get(key)
	if cached is not None:
		return cached

	enforce(chat_limiter, f"companion:{child.id}", limit=CHAT_RATE_LIMIT, window_seconds=CHAT_RATE_WINDOW_SECONDS)

	intent = detect_intent(request.text, request.context_intent)
	entertainment_category = {
		"joke": "jokes",
		"fact": "facts",
		"riddle": "riddles",
		"story": "stories",
		"game": "games",
		"quiz": "quizzes",
	}.get(intent)
	if entertainment_category:
		_lock_entertainment_rotation(session, str(child.id), conversation_id, entertainment_category)
	server_recent = content_history.get(str(child.id), conversation_id, entertainment_category) if entertainment_category else ()
	persistent_recent: tuple[str, ...] = ()
	if entertainment_category:
		try:
			from app.db.base import has_model, get_model
			if has_model("PandaEntertainmentHistory"):
				History = get_model("PandaEntertainmentHistory")
				rows = (
					session.query(History.content_id)
						.filter(
							History.child_id == child.id,
							History.conversation_id == conversation_id,
							History.category == entertainment_category,
						)
						.order_by(History.delivered_at.desc())
						.limit(50)
						.all()
				)
				persistent_recent = tuple(dict.fromkeys(str(row[0]) for row in rows))
		except Exception:
			logger.warning("Panda entertainment history persistence unavailable")
	combined_recent = tuple(dict.fromkeys((*request.recent_content_ids, *server_recent, *persistent_recent)))
	approved_extra = ()
	if entertainment_category:
		try:
			from app.content.panda_entertainment import items_by_category
			from app.services.panda_entertainment_expansion_service import (
				expand_catalogue,
				load_approved,
				needs_expansion,
			)
			approved_extra = load_approved(session, entertainment_category)
			eligible_items = tuple(
				item for item in items_by_category(entertainment_category) + approved_extra
				if ctx.age_years is None or item.age_min <= ctx.age_years <= item.age_max
			)
			eligible_count = len(eligible_items)
			eligible_ids = tuple(item.id for item in eligible_items)
			if needs_expansion(entertainment_category, ctx.age_years, combined_recent, eligible_count, eligible_ids):
				expanded = expand_catalogue(
					tuple(items_by_category(entertainment_category)) + approved_extra,
					entertainment_category,
					count=2,
					session=session,
				)
				approved_extra = tuple(dict((item.id, item) for item in (*approved_extra, *expanded)).values())
		except Exception:
			logger.warning("Panda content expansion unavailable category=%s", entertainment_category)
	try:
		def compose(recent: tuple[str, ...]):
			ids = tuple(dict.fromkeys((*request.recent_content_ids, *recent)))
			return compose_reply(
				request.text,
				locale,
				ctx,
				context_intent=request.context_intent,
				recent_content_ids=ids,
				extra_items=approved_extra,
			)

		if entertainment_category:
			reply = content_history.compose_with_history(
				str(child.id), conversation_id, entertainment_category, compose,
			)
		else:
			reply = compose(combined_recent)
	except Exception as error:
		logger.exception("Companion reply generation failed")
		raise APIError(
			503,
			"panda_service_unavailable",
			"Panda is taking a break. Please try again.",
		) from error
	# Intent and safety category only: the child's words are never logged.
	logger.info("Companion turn intent=%s safety=%s", reply.intent, reply.safety)
	category = {
		"joke": "jokes",
		"fact": "facts",
		"riddle": "riddles",
		"story": "stories",
		"game": "games",
		"quiz": "quizzes",
	}.get(reply.intent)
	if category:
		content_history.add(str(child.id), conversation_id, category, reply.content_id)
		if reply.content_id:
			try:
				from app.db.base import has_model, get_model
				if has_model("PandaEntertainmentHistory"):
					History = get_model("PandaEntertainmentHistory")
					existing = session.query(History).filter(
						History.child_id == child.id,
						History.conversation_id == conversation_id,
						History.category == category,
						History.content_id == reply.content_id,
					).first()
					if existing is None:
						row = History(
							child_id=child.id,
							conversation_id=conversation_id,
							category=category,
							content_id=reply.content_id,
						)
						session.add(row)
						session.commit()
			except Exception:
				session.rollback()
				logger.warning("Panda entertainment history persistence unavailable")

	public = CompanionChatReply(
		reply=reply.text,
		locale=locale,
		mood=reply.mood,
		intent=reply.intent,
		follow_up=reply.follow_up,
		safety=reply.safety,
		suggestions=reply.suggestions,
		content_id=getattr(reply, "content_id", None),
	)
	turn_cache.put(key, public)
	return public


@router.get("/access")
def companion_access(
	child=Depends(require_child),
	session: Session = Depends(get_db),
) -> dict:
	"""Read-only Panda feature flags for the authenticated child profile."""
	return panda_access.get_for_child(session, child.id)


@router.get("/voice-consent", response_model=CompanionVoiceConsentPublic)
def companion_voice_consent(
	child=Depends(require_child),
	session: Session = Depends(get_db),
) -> CompanionVoiceConsentPublic:
	"""Whether a parent agreed to the microphone for this child (child only, read-only)."""
	return CompanionVoiceConsentPublic(
		granted=panda_voice.is_granted(session, child.id),
		document_version=panda_voice.PANDA_VOICE_CONSENT_VERSION,
		refused=panda_voice.is_refused(session, child.id),
	)


@router.get("/chat-access", response_model=PandaChatAccessPublic)
def companion_chat_access(
	child=Depends(require_child),
	session: Session = Depends(get_db),
) -> PandaChatAccessPublic:
	"""The signed-in child's own Panda text-chat access state."""
	return PandaChatAccessPublic.model_validate(panda_chat_access.status(session, child.id))


@router.post("/chat-access/request", response_model=PandaChatAccessPublic)
def request_companion_chat_access(
	child=Depends(require_child),
	session: Session = Depends(get_db),
) -> PandaChatAccessPublic:
	"""Ask active parents in this child's family to approve Panda text chat."""
	return PandaChatAccessPublic.model_validate(panda_chat_access.request_access(session, child))

