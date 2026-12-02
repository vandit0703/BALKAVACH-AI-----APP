from datetime import datetime, timedelta, timezone
from uuid import UUID

from fastapi import HTTPException
from sqlalchemy.orm import Session

from app.db.base import get_model, has_model
from app.services.push_service import stage_push
from app.utils import utc_aware, utc_naive

APPROVAL_NOTIFICATION_TYPES = {
	"task_submitted",
	"reward_requested",
	"child_feed_access_requested",
	"panda_chat_access_requested",
}


def category_of_notification(notification_type: str) -> str:
	if (
		notification_type.startswith("task_")
		or (notification_type.startswith("mission_") and "video" not in notification_type)
		or notification_type.startswith("daily_")
	):
		return "missions"
	if (
		notification_type.startswith("reward_")
		or notification_type.startswith("redemption_")
		or notification_type == "badge_unlocked"
	):
		return "rewards"
	if (
		notification_type.startswith("video_")
		or notification_type == "mission_video_time_granted"
		or notification_type == "child_feed_access_requested"
	):
		return "videos"
	if notification_type.startswith("streak_"):
		return "streaks"
	return "other"


def create_notification(
	session: Session,
	recipient_user_id: UUID,
	notification_type: str,
	title: str,
	message: str,
	*,
	task_id: UUID | None = None,
	submission_id: UUID | None = None,
	redemption_id: UUID | None = None,
	family_id: UUID | None = None,
	child_id: UUID | None = None,
	idempotency_key: str | None = None,
	now: datetime | None = None,
):
	"""Stage an in-app notification in the caller's transaction (the caller commits)."""
	Notification = get_model("Notification")
	has_idem = hasattr(Notification, "idempotency_key")
	if idempotency_key and has_idem:
		for pending in session.new:
			if (
				isinstance(pending, Notification)
				and pending.recipient_user_id == recipient_user_id
				and getattr(pending, "idempotency_key", None) == idempotency_key
			):
				return pending
		existing = (
			session.query(Notification)
			.filter(
				Notification.recipient_user_id == recipient_user_id,
				Notification.idempotency_key == idempotency_key,
			)
			.first()
		)
		if existing is not None:
			return existing

	kwargs = {
		"recipient_user_id": recipient_user_id,
		"notification_type": notification_type,
		"title": title,
		"message": message,
		"related_task_id": task_id,
		"related_submission_id": submission_id,
		"related_redemption_id": redemption_id,
		"is_read": False,
		"created_at": now or utc_naive(datetime.now(timezone.utc)),
	}
	if hasattr(Notification, "family_id") and family_id is not None:
		kwargs["family_id"] = family_id
	if hasattr(Notification, "child_id") and child_id is not None:
		kwargs["child_id"] = child_id
	if has_idem and idempotency_key is not None:
		kwargs["idempotency_key"] = idempotency_key

	notification = Notification(**kwargs)
	session.add(notification)
	stage_push(session, notification)
	return notification


def family_parent_ids(session: Session, family_id: UUID) -> list[UUID]:
	FamilyMember = get_model("FamilyMember")
	User = get_model("User")
	rows = (
		session.query(User.id)
		.join(FamilyMember, FamilyMember.user_id == User.id)
		.filter(
			FamilyMember.family_id == family_id,
			FamilyMember.is_active.is_(True),
			User.role == "parent",
			User.is_active.is_(True),
		)
		.all()
	)
	return [row[0] for row in rows]


def notify_task_assigned(session: Session, task) -> None:
	"""Tell the assigned child, or every active child of the family for an open mission."""
	ChildProfile = get_model("ChildProfile")
	query = session.query(ChildProfile.user_id).filter(
		ChildProfile.family_id == task.family_id,
		ChildProfile.is_active.is_(True),
	)
	if task.assigned_child_id is not None:
		query = query.filter(ChildProfile.id == task.assigned_child_id)
	for (user_id,) in query.all():
		create_notification(
			session,
			user_id,
			"task_assigned",
			"New mission",
			f"You have a new mission: {task.title}.",
			task_id=task.id,
		)


def _enrich_notifications(session: Session, notifications: list) -> list:
	if not notifications:
		return notifications
	Notification = get_model("Notification")
	child_ids = {
		getattr(n, "child_id", None)
		for n in notifications
		if getattr(n, "child_id", None) is not None
	}
	children_by_id = {}
	if child_ids and hasattr(Notification, "child_id") and has_model("ChildProfile"):
		ChildProfile = get_model("ChildProfile")
		for child in session.query(ChildProfile).filter(ChildProfile.id.in_(child_ids)).all():
			children_by_id[child.id] = child
	for n in notifications:
		cid = getattr(n, "child_id", None)
		child = children_by_id.get(cid)
		n.child_name = child.display_name if child is not None else None
		n.child_avatar_url = getattr(child, "avatar_url", None) if child is not None else None
		n.category = category_of_notification(n.notification_type)
	return notifications


def _matches_category(notification_type: str, category: str | None) -> bool:
	if not category or category == "all":
		return True
	if category == "approvals":
		return notification_type in APPROVAL_NOTIFICATION_TYPES
	if category == "activities":
		return notification_type not in APPROVAL_NOTIFICATION_TYPES
	return category_of_notification(notification_type) == category


def unread_count(session: Session, user_id: UUID, *, child_id: UUID | None = None) -> int:
	Notification = get_model("Notification")
	query = session.query(Notification.id).filter(
		Notification.recipient_user_id == user_id,
		Notification.is_read.is_(False),
	)
	if child_id is not None and hasattr(Notification, "child_id"):
		query = query.filter(Notification.child_id == child_id)
	return query.count()


def list_notifications(
	session: Session,
	user_id: UUID,
	limit: int,
	offset: int,
	*,
	unread_only: bool = False,
	child_id: UUID | None = None,
	category: str | None = None,
):
	Notification = get_model("Notification")
	query = session.query(Notification).filter(Notification.recipient_user_id == user_id)
	if unread_only:
		query = query.filter(Notification.is_read.is_(False))
	if child_id is not None and hasattr(Notification, "child_id"):
		query = query.filter(Notification.child_id == child_id)
	ordered = query.order_by(Notification.created_at.desc(), Notification.id)
	if not category or category == "all":
		rows = ordered.offset(offset).limit(limit).all()
	else:
		matched = [row for row in ordered.all() if _matches_category(row.notification_type, category)]
		rows = matched[offset : offset + limit]
	return _enrich_notifications(session, rows)


def get_notification(session: Session, user_id: UUID, notification_id: UUID):
	"""One of the caller's own notifications; 404 for anyone else's (no existence oracle)."""
	Notification = get_model("Notification")
	notification = (
		session.query(Notification)
		.filter(Notification.id == notification_id, Notification.recipient_user_id == user_id)
		.one_or_none()
	)
	if notification is None:
		raise HTTPException(status_code=404, detail="Notification not found")
	_enrich_notifications(session, [notification])
	return notification


def mark_notification_read(session: Session, user_id: UUID, notification_id: UUID):
	Notification = get_model("Notification")
	notification = session.query(Notification).filter(
		Notification.id == notification_id,
		Notification.recipient_user_id == user_id,
	).with_for_update().one_or_none()
	if notification is None:
		raise HTTPException(status_code=404, detail="Notification not found")
	if not notification.is_read:
		notification.is_read = True
		notification.read_at = utc_naive(datetime.now(timezone.utc))
		session.commit()
		session.refresh(notification)
	_enrich_notifications(session, [notification])
	return notification


def mark_all_notifications_read(
	session: Session,
	user_id: UUID,
	*,
	child_id: UUID | None = None,
	category: str | None = None,
) -> int:
	Notification = get_model("Notification")
	query = session.query(Notification).filter(
		Notification.recipient_user_id == user_id,
		Notification.is_read.is_(False),
	)
	if child_id is not None and hasattr(Notification, "child_id"):
		query = query.filter(Notification.child_id == child_id)
	rows = query.with_for_update().all()
	now = utc_naive(datetime.now(timezone.utc))
	count = 0
	for row in rows:
		if _matches_category(row.notification_type, category):
			row.is_read = True
			row.read_at = now
			count += 1
	if count:
		session.commit()
	return count


def list_family_child_activities(
	session: Session,
	family_id: UUID,
	parent_id: UUID,
	*,
	child_id: UUID | None = None,
	category: str | None = None,
	limit: int = 50,
	offset: int = 0,
) -> list[dict]:
	"""Family-scoped, parent-only chronological child activity history."""
	FamilyMember = get_model("FamilyMember")
	ChildProfile = get_model("ChildProfile")
	member = session.query(FamilyMember.id).filter(
		FamilyMember.family_id == family_id,
		FamilyMember.user_id == parent_id,
		FamilyMember.is_active.is_(True),
	).first()
	if member is None:
		raise HTTPException(status_code=404, detail="Family not found")

	child_query = session.query(ChildProfile).filter(ChildProfile.family_id == family_id)
	if hasattr(ChildProfile, "is_active"):
		child_query = child_query.filter(ChildProfile.is_active.is_(True))
	if child_id is not None:
		child_query = child_query.filter(ChildProfile.id == child_id)
	children = child_query.all()
	if child_id is not None and not children:
		raise HTTPException(status_code=404, detail="Child profile not found")
	if not children:
		return []

	children_by_id = {c.id: c for c in children}
	child_ids = list(children_by_id.keys())
	items: list[dict] = []

	def add_item(
		item_id: str,
		cid: UUID,
		cat: str,
		event_type: str,
		title: str,
		description: str,
		occurred_at: datetime | None,
		is_read: bool | None = None,
	) -> None:
		if occurred_at is None:
			return
		if category and category != "all" and cat != category:
			return
		child = children_by_id[cid]
		items.append({
			"id": item_id,
			"child_id": cid,
			"child_name": child.display_name,
			"child_avatar_url": getattr(child, "avatar_url", None),
			"category": cat,
			"event_type": event_type,
			"title": title,
			"description": description,
			"occurred_at": utc_aware(occurred_at),
			"is_read": is_read,
		})

	# 1. Mission submissions & decisions
	if has_model("TaskSubmission") and has_model("Task"):
		TaskSubmission = get_model("TaskSubmission")
		Task = get_model("Task")
		subs = (
			session.query(TaskSubmission, Task.title)
			.join(Task, Task.id == TaskSubmission.task_id)
			.filter(TaskSubmission.child_id.in_(child_ids))
			.order_by(TaskSubmission.submitted_at.desc())
			.limit(100)
			.all()
		)
		for sub, task_title in subs:
			child_name = children_by_id[sub.child_id].display_name
			add_item(
				f"sub:{sub.id}",
				sub.child_id,
				"missions",
				f"task_{sub.status}",
				f"Mission: {task_title}",
				f"{child_name} submitted {task_title} ({sub.status.replace('_', ' ')}).",
				sub.reviewed_at or sub.submitted_at,
			)

	# 2. Reward requests & decisions
	if has_model("RedemptionRequest"):
		RedemptionRequest = get_model("RedemptionRequest")
		Reward = get_model("Reward") if has_model("Reward") else None
		if Reward is not None:
			reds = (
				session.query(RedemptionRequest, Reward.name)
				.outerjoin(Reward, Reward.id == RedemptionRequest.reward_id)
				.filter(RedemptionRequest.child_id.in_(child_ids))
				.order_by(RedemptionRequest.requested_at.desc())
				.limit(100)
				.all()
			)
		else:
			reds = [
				(red, None)
				for red in session.query(RedemptionRequest)
				.filter(RedemptionRequest.child_id.in_(child_ids))
				.order_by(RedemptionRequest.requested_at.desc())
				.limit(100)
				.all()
			]
		for red, reward_title in reds:
			child_name = children_by_id[red.child_id].display_name
			reward_name = getattr(red, "reward_name_snapshot", None) or reward_title or "Reward"
			add_item(
				f"red:{red.id}",
				red.child_id,
				"rewards",
				f"reward_{red.status}",
				f"Reward: {reward_name}",
				f"{child_name} requested {reward_name} ({red.status.replace('_', ' ')}).",
				red.reviewed_at or red.requested_at,
			)

	# 3. Badges earned
	if has_model("ChildBadge") and has_model("Badge"):
		ChildBadge = get_model("ChildBadge")
		Badge = get_model("Badge")
		badges = (
			session.query(ChildBadge, Badge.name)
			.join(Badge, Badge.id == ChildBadge.badge_id)
			.filter(ChildBadge.child_id.in_(child_ids))
			.order_by(ChildBadge.unlocked_at.desc())
			.limit(50)
			.all()
		)
		for cb, badge_name in badges:
			child_name = children_by_id[cb.child_id].display_name
			add_item(
				f"badge:{cb.id}",
				cb.child_id,
				"rewards",
				"badge_unlocked",
				f"Badge earned: {badge_name}",
				f"{child_name} unlocked the {badge_name} badge.",
				cb.unlocked_at,
			)

	# 4. Feed permission requests & decisions
	if has_model("ChildFeedPermission"):
		ChildFeedPermission = get_model("ChildFeedPermission")
		perms = (
			session.query(ChildFeedPermission)
			.filter(ChildFeedPermission.child_id.in_(child_ids))
			.all()
		)
		for perm in perms:
			child_name = children_by_id[perm.child_id].display_name
			if perm.requested_at is not None:
				add_item(
					f"feed_req:{perm.child_id}:{int(perm.requested_at.timestamp())}",
					perm.child_id,
					"videos",
					"child_feed_access_requested",
					"Video & Shorts access requested",
					f"{child_name} asked for access to videos and Shorts.",
					perm.requested_at,
				)
			if perm.decided_at is not None:
				add_item(
					f"feed_dec:{perm.child_id}:{int(perm.decided_at.timestamp())}",
					perm.child_id,
					"permissions",
					f"feed_permission.{perm.request_status}",
					f"Video & Shorts access {perm.request_status}",
					f"Access for {child_name} was {perm.request_status}.",
					perm.decided_at,
				)
			if perm.revoked_at is not None:
				add_item(
					f"feed_rev:{perm.child_id}:{int(perm.revoked_at.timestamp())}",
					perm.child_id,
					"permissions",
					"feed_permission.revoked",
					"Video & Shorts access turned off",
					f"Video or Shorts access for {child_name} was turned off.",
					perm.revoked_at,
				)

	# 5. Video/Shorts watch history (title & watched seconds only, no private content)
	if has_model("ChildVideoWatchHistory") and has_model("Video"):
		ChildVideoWatchHistory = get_model("ChildVideoWatchHistory")
		Video = get_model("Video")
		watches = (
			session.query(ChildVideoWatchHistory, Video.title)
			.join(Video, Video.id == ChildVideoWatchHistory.video_id)
			.filter(ChildVideoWatchHistory.child_id.in_(child_ids))
			.order_by(ChildVideoWatchHistory.last_watched_at.desc())
			.limit(100)
			.all()
		)
		for watch, video_title in watches:
			child_name = children_by_id[watch.child_id].display_name
			add_item(
				f"watch:{watch.id}",
				watch.child_id,
				"videos",
				"video_watched",
				f"Watched: {video_title}",
				f"{child_name} watched {video_title}.",
				watch.last_watched_at,
			)

	items.sort(key=lambda item: item["occurred_at"], reverse=True)
	return items[offset : offset + limit]


def notify_streak_event(
	session: Session,
	child_user_id: UUID,
	event_type: str,
	current_streak: int,
):
	"""Send a streak-related notification with 20-hour deduplication."""
	Notification = get_model("Notification")
	now = datetime.now(timezone.utc)
	cutoff = utc_naive(now - timedelta(hours=20))

	existing = (
		session.query(Notification.id)
		.filter(
			Notification.recipient_user_id == child_user_id,
			Notification.notification_type == event_type,
			Notification.created_at > cutoff,
		)
		.first()
	)
	if existing is not None:
		return None

	titles_messages = {
		"streak_at_risk": (
			"Streak at risk!",
			f"Complete a mission today to keep your {current_streak}-day streak alive!",
		),
		"streak_one_day_left": (
			"Only 1 day left!",
			f"Your {current_streak}-day streak will reset soon. Complete a mission today!",
		),
		"streak_continued": (
			"Streak extended!",
			f"Great job! You've reached a {current_streak}-day streak!",
		),
		"streak_milestone": (
			"Streak milestone reached!",
			f"Incredible! You hit a {current_streak}-day streak milestone!",
		),
		"streak_new_after_break": (
			"New streak started!",
			"Welcome back! Keep completing missions every day.",
		),
	}
	title, message = titles_messages.get(
		event_type,
		("Streak update", f"Your streak is now {current_streak}."),
	)
	return create_notification(
		session,
		child_user_id,
		event_type,
		title,
		message,
		now=utc_naive(now),
	)


def notify_daily_missions_ready(session: Session, child, now_utc: datetime | None = None):
	"""Tell a child that today's missions are ready, at most once per family-local day.

	Returns the notification, or ``None`` when one was already created today (a repeated cron run or a
	retried request never sends a second one). The caller commits; the push follows the commit."""
	from app.services.timezone_service import family_timezone_name, local_day_bounds_utc_naive, parse_timezone

	Notification = get_model("Notification")
	now = now_utc or datetime.now(timezone.utc)
	zone = parse_timezone(family_timezone_name(session, child.family_id))
	start, end = local_day_bounds_utc_naive(zone, now.astimezone(zone).date(), 1)
	existing = (
		session.query(Notification.id)
		.filter(
			Notification.recipient_user_id == child.user_id,
			Notification.notification_type == "daily_missions_ready",
			Notification.created_at >= start,
			Notification.created_at < end,
		)
		.first()
	)
	if existing is not None:
		return None
	return create_notification(
		session,
		child.user_id,
		"daily_missions_ready",
		"New missions are ready",
		"Your learning adventure is waiting!",
		now=utc_naive(now),
	)


def notify_video_entitlement_event(
	session: Session,
	child_user_id: UUID,
	event_type: str,
	minutes_granted: int = 15,
	*,
	task_id: UUID | None = None,
	submission_id: UUID | None = None,
	now: datetime | None = None,
):
	"""Send a video entitlement event notification to the child."""
	titles_messages = {
		"mission_video_time_granted": (
			"Video time unlocked!",
			f"Great job! You earned {minutes_granted} minutes of video time.",
		),
		# The live low-time / time-up alerts come from video_time_alerts.py
		# (localised, real minutes); these are kept for direct callers.
		"video_time_nearly_exhausted": (
			"A little video time left",
			"Just a little video time left today. Time to finish up your video!",
		),
		"video_time_exhausted": (
			"Video time is done for today",
			"Finish a mission and ask your grown-up to approve it to earn more video time.",
		),
	}
	title, message = titles_messages.get(
		event_type,
		("Video update", "Your video access has been updated."),
	)
	return create_notification(
		session,
		child_user_id,
		event_type,
		title,
		message,
		task_id=task_id,
		submission_id=submission_id,
		now=utc_naive(now or datetime.now(timezone.utc)),
	)

