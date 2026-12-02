"""One-time, child-scoped parent permission for the video and Shorts feeds.

This replaces asking a parent about every single video. A child asks once; a
parent approves (both feeds on) or rejects; afterwards a parent can turn each
feed on or off independently at any time. The permission is stored on the
server (``child_feed_permissions``, one row per child), so it survives restarts
and is the same on every device.

Feed permission is **not** content approval. It is checked *in addition to*
every existing rule: publication, moderation/YouTube visibility, rating, age,
language, active category and the daily video-time allowance. Nothing that those
rules refuse becomes visible or playable because a feed is enabled, and the
allowance is untouched (this module never reads or writes video time).

Fail closed: a child with no row, or a server where migration 0033 has not run,
has both feeds disabled.

Mission videos are deliberately not gated here: a parent attaches them to a
mission explicitly, which is itself the parent's decision about that video.
"""

from __future__ import annotations

import logging
from datetime import datetime, timedelta, timezone
from typing import Literal
from uuid import UUID

from fastapi import HTTPException
from sqlalchemy.orm import Session

from app.core.exceptions import APIError
from app.db.base import get_model, has_model
from app.services import notification_service
from app.services.video_classification import video_format
from app.utils import utc_naive

logger = logging.getLogger(__name__)

MODEL = "ChildFeedPermission"
FeedKind = Literal["videos", "shorts"]
FeedStatus = Literal["enabled", "disabled", "pending"]
RequestStatus = Literal["none", "pending", "approved", "rejected"]
Decision = Literal["approve", "reject"]

# After a parent rejects a request or turns a feed off, the child must wait this
# long before asking again, so a "no" is not answered with a stream of requests.
REQUEST_COOLDOWN = timedelta(hours=24)

FEED_ACCESS_REQUIRED = {
	"videos": "video_feed_access_required",
	"shorts": "shorts_feed_access_required",
}


def available() -> bool:
	return has_model(MODEL)


def _now() -> datetime:
	return utc_naive(datetime.now(timezone.utc))


def _row(session: Session, child_id: UUID, *, for_update: bool = False):
	if not available():
		return None
	Permission = get_model(MODEL)
	query = session.query(Permission).filter(Permission.child_id == child_id)
	if for_update:
		query = query.with_for_update()
	return query.one_or_none()


def feed_kind_of(video) -> FeedKind:
	"""Which feed a catalogue video belongs to. ``unknown`` durations are listed
	with regular videos, so they need video access, matching the feeds."""
	return "shorts" if video_format(video.video_source, video.duration_seconds) == "short" else "videos"


def _enabled(row, kind: FeedKind) -> bool:
	if row is None:
		return False
	return bool(row.shorts_enabled if kind == "shorts" else row.videos_enabled)


def _cooldown_until(row) -> datetime | None:
	if row is None:
		return None
	moments = [row.revoked_at]
	if row.request_status == "rejected":
		moments.append(row.decided_at)
	latest = max((moment for moment in moments if moment is not None), default=None)
	return latest + REQUEST_COOLDOWN if latest is not None else None


def _public(child_id: UUID, row, now: datetime | None = None) -> dict:
	now = now or _now()
	request_status: RequestStatus = row.request_status if row is not None else "none"
	pending = request_status == "pending"

	def status(kind: FeedKind) -> FeedStatus:
		if _enabled(row, kind):
			return "enabled"
		return "pending" if pending else "disabled"

	both_enabled = _enabled(row, "videos") and _enabled(row, "shorts")
	cooldown = _cooldown_until(row)
	in_cooldown = cooldown is not None and cooldown > now
	return {
		"child_id": child_id,
		"available": available(),
		"videos_enabled": _enabled(row, "videos"),
		"shorts_enabled": _enabled(row, "shorts"),
		"videos_status": status("videos"),
		"shorts_status": status("shorts"),
		"request_status": request_status,
		"requested_at": getattr(row, "requested_at", None),
		"decided_at": getattr(row, "decided_at", None),
		"decided_by": getattr(row, "decided_by", None),
		"revoked_at": getattr(row, "revoked_at", None),
		"updated_at": getattr(row, "updated_at", None),
		"can_request": available() and not both_enabled and not pending and not in_cooldown,
		"request_available_at": cooldown if in_cooldown else None,
	}


# --- Reads used by the feeds and playback --------------------------------------------


def allowed_kinds(session: Session, child_id: UUID) -> set[FeedKind]:
	"""The feeds this child may see and play right now (one read)."""
	row = _row(session, child_id)
	return {kind for kind in ("videos", "shorts") if _enabled(row, kind)}


def feed_allowed(session: Session, child_id: UUID, kind: FeedKind) -> bool:
	return kind in allowed_kinds(session, child_id)


def video_allowed(session: Session, child_id: UUID, video) -> bool:
	"""Whether ``video``'s feed is enabled. The video is classified only when
	exactly one feed is on (with both or neither the answer does not depend on it)."""
	allowed = allowed_kinds(session, child_id)
	if not allowed:
		return False
	if len(allowed) == 2:
		return True
	return feed_kind_of(video) in allowed


def require_feed_access(session: Session, child, video) -> None:
	"""403 unless a parent has enabled the feed this video belongs to.

	Call it after the existing eligibility checks; it never replaces them. Any
	403 from a progress report or ticket heartbeat stops playback in the app, so
	turning a feed off also ends a session that is already playing."""
	if not video_allowed(session, child.id, video):
		kind = feed_kind_of(video)
		raise APIError(
			403,
			FEED_ACCESS_REQUIRED[kind],
			"A parent has not enabled this feed for you.",
			details={"feed": kind},
		)


# --- Child -----------------------------------------------------------------------------


def child_state(session: Session, child_id: UUID) -> dict:
	return _public(child_id, _row(session, child_id))


def _lock_active_child(session: Session, child_id: UUID):
	ChildProfile = get_model("ChildProfile")
	query = session.query(ChildProfile).filter(ChildProfile.id == child_id)
	if hasattr(ChildProfile, "is_active"):
		query = query.filter(ChildProfile.is_active.is_(True))
	child = query.with_for_update().one_or_none()
	if child is None:
		raise HTTPException(status_code=404, detail="Child profile not found")
	return child


def request_access(session: Session, child) -> dict:
	"""The child's one-time request. Idempotent: while a request is pending, or
	both feeds are already on, nothing changes and no parent is notified again.
	A child can never enable a feed through this call."""
	if not available():
		raise APIError(503, "feed_permission_unavailable", "Video access requests are not available yet.")
	locked_child = _lock_active_child(session, child.id)
	Permission = get_model(MODEL)
	row = _row(session, locked_child.id, for_update=True)
	now = _now()
	state = _public(locked_child.id, row, now)
	if state["request_status"] == "pending" or (state["videos_enabled"] and state["shorts_enabled"]):
		return state
	if not state["can_request"]:
		raise APIError(
			429,
			"feed_access_request_cooldown",
			"Please wait before asking again.",
			details={"request_available_at": state["request_available_at"].isoformat() + "Z"},
		)
	if row is None:
		row = Permission(
			child_id=locked_child.id,
			videos_enabled=False,
			shorts_enabled=False,
			updated_at=now,
		)
		session.add(row)
	row.request_status = "pending"
	row.requested_at = now
	row.decided_at = None
	row.decided_by = None
	for parent_id in notification_service.family_parent_ids(session, locked_child.family_id):
		notification_service.create_notification(
			session,
			parent_id,
			"child_feed_access_requested",
			"Video access request",
			f"{locked_child.display_name} asked for access to videos and Shorts.",
			family_id=locked_child.family_id,
			child_id=locked_child.id,
			idempotency_key=f"feed_req:{locked_child.id}:{int(now.timestamp())}",
			now=now,
		)
	session.commit()
	return _public(locked_child.id, row, now)


# --- Parent ----------------------------------------------------------------------------


def _record_audit(session: Session, actor_id: UUID, action: str, child_id: UUID, details: dict) -> None:
	if not has_model("AuditLog"):
		return
	from app.services.admin_service import record_audit

	record_audit(session, actor_id, action, "child_feed_permission", child_id, details)


def _require_parent_family(session: Session, family_id: UUID, parent_id: UUID) -> None:
	FamilyMember = get_model("FamilyMember")
	member = session.query(FamilyMember.id).filter(
		FamilyMember.family_id == family_id,
		FamilyMember.user_id == parent_id,
		FamilyMember.is_active.is_(True),
	).first()
	if member is None:
		raise HTTPException(status_code=404, detail="Family not found")


def _require_parent_child(session: Session, family_id: UUID, child_id: UUID, parent_id: UUID):
	"""The child, only if it belongs to ``family_id`` and the caller is an active
	member of that family. Anything else is a 404 so other families' children
	cannot even be probed."""
	FamilyMember = get_model("FamilyMember")
	ChildProfile = get_model("ChildProfile")
	member = session.query(FamilyMember.id).filter(
		FamilyMember.family_id == family_id,
		FamilyMember.user_id == parent_id,
		FamilyMember.is_active.is_(True),
	).first()
	query = session.query(ChildProfile).filter(
		ChildProfile.id == child_id,
		ChildProfile.family_id == family_id,
	)
	if hasattr(ChildProfile, "is_active"):
		query = query.filter(ChildProfile.is_active.is_(True))
	child = query.one_or_none()
	if member is None or child is None:
		raise HTTPException(status_code=404, detail="Child profile not found")
	return child


def parent_state(session: Session, family_id: UUID, child_id: UUID, parent_id: UUID) -> dict:
	child = _require_parent_child(session, family_id, child_id, parent_id)
	return child_state(session, child.id)


def list_pending(session: Session, family_id: UUID, parent_id: UUID) -> list[dict]:
	"""Pending video-access requests for children in ``family_id``."""
	_require_parent_family(session, family_id, parent_id)
	if not available():
		return []
	Permission = get_model(MODEL)
	ChildProfile = get_model("ChildProfile")
	query = (
		session.query(ChildProfile, Permission)
		.join(Permission, Permission.child_id == ChildProfile.id)
		.filter(
			ChildProfile.family_id == family_id,
			Permission.request_status == "pending",
		)
	)
	if hasattr(ChildProfile, "is_active"):
		query = query.filter(ChildProfile.is_active.is_(True))
	rows = query.order_by(Permission.requested_at.desc()).all()
	items = []
	for child, row in rows:
		state = _public(child.id, row)
		items.append({
			"child_id": child.id,
			"child_name": child.display_name,
			"request_status": state["request_status"],
			"requested_at": state["requested_at"],
			"videos_status": state["videos_status"],
			"shorts_status": state["shorts_status"],
		})
	return items


def _locked_row_for_parent(session: Session, child):
	if not available():
		raise APIError(503, "feed_permission_unavailable", "Video access settings are not available yet.")
	# Lock the child first (as request_access does): two parents, or a double tap,
	# on a child with no row yet then queue here instead of both inserting.
	_lock_active_child(session, child.id)
	Permission = get_model(MODEL)
	row = _row(session, child.id, for_update=True)
	if row is None:
		row = Permission(child_id=child.id, videos_enabled=False, shorts_enabled=False, request_status="none")
		session.add(row)
	return row


def _apply(session: Session, row, child, parent_id: UUID, videos: bool, shorts: bool, now: datetime) -> None:
	turned_off = (bool(row.videos_enabled) and not videos) or (bool(row.shorts_enabled) and not shorts)
	row.videos_enabled = videos
	row.shorts_enabled = shorts
	row.updated_at = now
	row.updated_by = parent_id
	if turned_off:
		row.revoked_at = now
		_end_active_ticket(session, child.id)


def _end_active_ticket(session: Session, child_id: UUID) -> None:
	"""End a play ticket that is running now. Without tickets, the next progress
	report is refused instead (``require_feed_access``), which stops the player."""
	from app.services.charging_path import play_tickets_active

	if not play_tickets_active():
		return
	from app.services.play_ticket_service import PlayTicketRepository, revoke_child_tickets

	revoke_child_tickets(session, PlayTicketRepository(session), child_id, "feed_access_revoked")


def set_access(
	session: Session,
	family_id: UUID,
	child_id: UUID,
	parent_id: UUID,
	*,
	videos_enabled: bool,
	shorts_enabled: bool,
) -> dict:
	"""A parent turns each feed on or off. A pending request is settled by it:
	approved if anything is on, otherwise rejected."""
	child = _require_parent_child(session, family_id, child_id, parent_id)
	row = _locked_row_for_parent(session, child)
	now = _now()
	turned_off = (bool(row.videos_enabled) and not videos_enabled) or (bool(row.shorts_enabled) and not shorts_enabled)
	_apply(session, row, child, parent_id, videos_enabled, shorts_enabled, now)
	if row.request_status == "pending":
		row.request_status = "approved" if (videos_enabled or shorts_enabled) else "rejected"
		row.decided_at = now
		row.decided_by = parent_id
	_record_audit(
		session,
		parent_id,
		"feed_permission.revoked" if turned_off else "feed_permission.updated",
		child.id,
		{"videos_enabled": videos_enabled, "shorts_enabled": shorts_enabled},
	)
	session.commit()
	logger.info(
		"Feed permission for child %s set by parent %s: videos=%s shorts=%s",
		child.id, parent_id, videos_enabled, shorts_enabled,
	)
	return _public(child.id, row, now)


def decide(
	session: Session,
	family_id: UUID,
	child_id: UUID,
	parent_id: UUID,
	decision: Decision,
) -> dict:
	"""Answer the child's pending request. Approve turns both feeds on; reject
	leaves whatever the parent had already enabled exactly as it was."""
	child = _require_parent_child(session, family_id, child_id, parent_id)
	row = _locked_row_for_parent(session, child)
	target = "approved" if decision == "approve" else "rejected"
	if row.request_status == target and row.decided_by is not None:
		return _public(child.id, row)
	if row.request_status != "pending":
		raise APIError(409, "feed_access_request_not_pending", "There is no pending video access request.")
	now = _now()
	if decision == "approve":
		_apply(session, row, child, parent_id, True, True, now)
	row.request_status = target
	row.decided_at = now
	row.decided_by = parent_id
	_record_audit(
		session,
		parent_id,
		f"feed_permission.{target}",
		child.id,
		{"videos_enabled": bool(row.videos_enabled), "shorts_enabled": bool(row.shorts_enabled)},
	)
	session.commit()
	return _public(child.id, row, now)
