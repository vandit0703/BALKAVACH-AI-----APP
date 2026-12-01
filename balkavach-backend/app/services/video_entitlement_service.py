"""Mission-earned video access entitlement and daily allowance management.

Mission reward allowance rules:
- Parent approval is mandatory before video time is granted.
- Each approved standard mission grants 900 seconds (15 minutes) of video access.
- Every child also receives a separate free daily allowance of 900 seconds (15 minutes)
  per family-local day (FREE_DAILY_ALLOWANCE_SECONDS), spent before mission-earned grants.
- Daily stacking is additive (15m, 30m, 45m, 60m).
- Mission grants have a separate daily cap of 3,600 seconds (60 minutes) by default,
  configurable up to 14,400 seconds (4 hours).
- The daily cap is enforced against the total mission allowance *granted today* in the
  family's local calendar day, NOT remaining balance. Consumed time does not create room.
- Idempotency is enforced by unique submission_id on video_access_entitlements.
- Daily expiry (B-18): a mission grant can only be spent until the end of the family-local day it was granted
  on (stored in ``expires_at``; derived for legacy NULL rows, never written back). Unused time never carries
  over, and an expired grant is never charged or renewed. See "daily expiry" below.

Custom (parent-created) missions:
- The parent configures the seconds per mission (``tasks.reward_video_seconds``, migration 0026); approval grants
  that stored value, never anything the child sends. A legacy custom mission without a value grants the standard
  amount exactly like a daily mission. A configured amount larger than the room left under the daily cap is
  reduced to that room (the parent sees what was granted); the cap is never exceeded.
- A repeating custom mission grants video time at most once per family-local day per child (the day the child
  did it, from the server-stamped ``submitted_at``). Stars and XP are unaffected and still pay per approval.
  Approvals of one task are serialised by the task row lock in ``review_submission``; the partial unique index
  ``uq_video_entitlement_repeat_reward_day`` enforces the same rule in the database.
"""

from datetime import datetime, timezone
import logging
from typing import Any
from uuid import UUID, uuid4
from zoneinfo import ZoneInfo

from sqlalchemy.orm import Session

from app.db.base import get_model, has_model
from app.services.timezone_service import (
    family_timezone_name,
    local_date_of,
    local_day_bounds_utc_naive,
    local_today,
    parse_timezone,
)
from app.utils import utc_aware, utc_naive

logger = logging.getLogger(__name__)

MISSION_REWARD_ALLOWANCE_SECONDS = 900  # 15 minutes per standard approved mission
FREE_DAILY_ALLOWANCE_SECONDS = 900  # 15 minutes free daily video allowance per family-local day
DEFAULT_DAILY_ALLOWANCE_SECONDS = 3600  # 60 minutes default cap
MIN_DAILY_ALLOWANCE_SECONDS = 900  # 15 minutes minimum cap
MAX_DAILY_ALLOWANCE_SECONDS = 14400  # 4 hours maximum allowed cap

# A legacy grant without any timestamp has no day it belongs to: it is treated as already expired (fail closed).
_UNKNOWN_GRANT_EXPIRY = datetime.min


# --------------------------------------------------------------------------- daily expiry (B-18)
#
# Mission video time expires at the end of the family-local calendar day on which it was granted.
# - New grants persist that instant in ``expires_at`` (UTC, naive), computed once at grant time from the
#   family's IANA time zone (``family_settings.mission_settings["timezone"]``, UTC when unset). The stored
#   value is authoritative: a later change of the family zone (or of any device zone, which the server never
#   reads) cannot move it.
# - Legacy grants made while expiry was disabled have ``expires_at`` NULL. Their expiry is *derived* (never
#   written back) as the end of the local day of ``granted_at`` in the family's current zone. The zone in force
#   at grant time was never recorded, so this is the best available source; whichever zone applies, the
#   derived end lies at most one local day after ``granted_at``.


def as_utc_naive(value: datetime | None) -> datetime | None:
    """Stored timestamps are UTC: naive values are kept, aware ones converted (PostgreSQL may return either)."""
    if value is None or value.tzinfo is None:
        return value
    return value.astimezone(timezone.utc).replace(tzinfo=None)


def end_of_local_day_utc_naive(zone: ZoneInfo, moment_utc_naive: datetime) -> datetime:
    """The UTC instant (naive) at which the local calendar day containing ``moment_utc_naive`` ends in ``zone``.

    Uses the zone's real midnight, so 23- and 25-hour days around daylight-saving changes are handled.
    """
    local_day = moment_utc_naive.replace(tzinfo=timezone.utc).astimezone(zone).date()
    return local_day_bounds_utc_naive(zone, local_day, 1)[1]


def mission_grant_expiry(entitlement, zone: ZoneInfo) -> datetime:
    """Effective UTC-naive expiry of a mission-reward grant: stored ``expires_at``, else derived (legacy)."""
    stored = as_utc_naive(getattr(entitlement, "expires_at", None))
    if stored is not None:
        return stored
    granted = as_utc_naive(getattr(entitlement, "granted_at", None) or getattr(entitlement, "valid_from", None))
    if granted is None:
        return _UNKNOWN_GRANT_EXPIRY
    return end_of_local_day_utc_naive(zone, granted)


def mission_grant_is_spendable(entitlement, zone: ZoneInfo, now_naive: datetime) -> bool:
    """Whether a mission-reward grant may pay for watch time at ``now_naive`` (UTC, naive)."""
    if getattr(entitlement, "status", None) != "active":
        return False
    if int(entitlement.consumed_seconds or 0) >= int(entitlement.granted_seconds or 0):
        return False
    starts = as_utc_naive(getattr(entitlement, "valid_from", None) or getattr(entitlement, "granted_at", None))
    if starts is not None and starts > now_naive:
        return False
    return now_naive < mission_grant_expiry(entitlement, zone)


def entitlement_expiry_for_playback(session: Session, family_id: UUID, entitlement) -> datetime | None:
    """Expiry used by playback authorisation: the daily rule for mission grants, the stored value otherwise.

    Non-mission entitlements (reward redemptions) keep their own ``access_validity_seconds`` rule, where
    NULL means no expiry.
    """
    stored = as_utc_naive(getattr(entitlement, "expires_at", None))
    if stored is not None or getattr(entitlement, "source_type", None) != "mission_reward":
        return stored
    # Legacy mission grant without a stored expiry: derive it (the zone is only needed here).
    zone = parse_timezone(family_timezone_name(session, family_id))
    return mission_grant_expiry(entitlement, zone)


def legacy_expiry_report(session: Session, now_utc: datetime | None = None) -> dict[str, int]:
    """Read-only counts of mission grants without a stored expiry and how their expiry is derived.

    "utc_fallback" counts grants whose family has no (valid) time zone configured: their original zone
    cannot be established and UTC is used. "configured_zone" grants use the family's *current* zone,
    since the zone in force at grant time was never recorded. No identifiers are returned.
    """
    now_naive = utc_naive(now_utc or datetime.now(timezone.utc))
    VideoAccessEntitlement = get_model("VideoAccessEntitlement")
    ChildProfile = get_model("ChildProfile")
    FamilySetting = get_model("FamilySetting")
    rows = (
        session.query(VideoAccessEntitlement, ChildProfile.family_id)
        .outerjoin(ChildProfile, ChildProfile.id == VideoAccessEntitlement.child_id)
        .filter(
            VideoAccessEntitlement.source_type == "mission_reward",
            VideoAccessEntitlement.expires_at.is_(None),
        )
        .all()
    )
    zones: dict[Any, tuple[ZoneInfo, bool]] = {}
    report = {
        "legacy_grants": 0,
        "configured_zone": 0,
        "utc_fallback": 0,
        "no_family": 0,
        "no_timestamp": 0,
        "still_spendable_now": 0,
        "unspent_seconds_still_spendable": 0,
    }
    for entitlement, family_id in rows:
        report["legacy_grants"] += 1
        if family_id is None:
            report["no_family"] += 1
            zone, configured = parse_timezone("UTC"), False
        else:
            if family_id not in zones:
                row = session.query(FamilySetting.mission_settings).filter(FamilySetting.family_id == family_id).first()
                raw = (row[0] or {}).get("timezone") if row else None
                try:
                    zones[family_id] = (parse_timezone(raw), True)
                except ValueError:
                    zones[family_id] = (parse_timezone("UTC"), False)
            zone, configured = zones[family_id]
        report["configured_zone" if configured else "utc_fallback"] += 1
        if mission_grant_expiry(entitlement, zone) == _UNKNOWN_GRANT_EXPIRY:
            report["no_timestamp"] += 1
        if mission_grant_is_spendable(entitlement, zone, now_naive):
            report["still_spendable_now"] += 1
            report["unspent_seconds_still_spendable"] += int(entitlement.granted_seconds or 0) - int(
                entitlement.consumed_seconds or 0
            )
    return report


def _spendable_mission_grants(
    session: Session,
    child_id: UUID,
    zone: ZoneInfo,
    now_naive: datetime,
    *,
    lock: bool = False,
) -> list:
    """Unexpired, unspent mission grants, oldest first. SQL narrows; the daily rule decides per row."""
    VideoAccessEntitlement = get_model("VideoAccessEntitlement")
    query = (
        session.query(VideoAccessEntitlement)
        .filter(
            VideoAccessEntitlement.child_id == child_id,
            VideoAccessEntitlement.source_type == "mission_reward",
            VideoAccessEntitlement.status == "active",
            VideoAccessEntitlement.consumed_seconds < VideoAccessEntitlement.granted_seconds,
            VideoAccessEntitlement.expires_at.is_(None) | (VideoAccessEntitlement.expires_at > now_naive),
        )
        .order_by(VideoAccessEntitlement.granted_at.asc())
    )
    if lock:
        query = query.with_for_update()
    return [row for row in query.all() if mission_grant_is_spendable(row, zone, now_naive)]


def get_daily_cap_seconds(session: Session, family_id: UUID) -> int:
    """Read and clamp the family's daily video allowance cap in seconds."""
    FamilySetting = get_model("FamilySetting")
    row = (
        session.query(FamilySetting.video_settings)
        .filter(FamilySetting.family_id == family_id)
        .first()
    )
    settings_dict = (row[0] or {}) if row else {}
    if not isinstance(settings_dict, dict):
        settings_dict = {}

    raw_cap = settings_dict.get("daily_limit_seconds")
    if raw_cap is None:
        raw_cap = settings_dict.get("default_daily_limit_seconds")

    if not isinstance(raw_cap, int) or isinstance(raw_cap, bool) or raw_cap <= 0:
        return DEFAULT_DAILY_ALLOWANCE_SECONDS

    return max(MIN_DAILY_ALLOWANCE_SECONDS, min(MAX_DAILY_ALLOWANCE_SECONDS, raw_cap))


def get_child_video_allowance_today(
    session: Session,
    child_id: UUID,
    family_id: UUID,
    now_utc: datetime | None = None,
) -> dict[str, Any]:
    """Calculate free and mission video allowance for the family-local calendar day."""
    if now_utc is None:
        now_utc = datetime.now(timezone.utc)
    now_naive = utc_naive(now_utc)

    tz_name = family_timezone_name(session, family_id)
    zone = parse_timezone(tz_name)
    today = local_today(session, family_id, now_utc)
    start, end = local_day_bounds_utc_naive(zone, today, 1)

    VideoAccessEntitlement = get_model("VideoAccessEntitlement")
    today_entitlements = (
        session.query(VideoAccessEntitlement)
        .filter(
            VideoAccessEntitlement.child_id == child_id,
            VideoAccessEntitlement.source_type == "mission_reward",
            VideoAccessEntitlement.granted_at >= start,
            VideoAccessEntitlement.granted_at < end,
        )
        .order_by(VideoAccessEntitlement.granted_at.asc())
        .all()
    )
    # Only grants still inside the local day they were granted on (B-18 daily expiry).
    active_entitlements = _spendable_mission_grants(session, child_id, zone, now_naive)

    total_earned = sum(int(e.granted_seconds or 0) for e in today_entitlements)
    total_consumed = sum(int(e.consumed_seconds or 0) for e in today_entitlements)
    DailyUsage = get_model("ChildVideoDailyUsage")
    free_consumed = int(
        session.query(DailyUsage.free_watched_seconds)
        .filter(
            DailyUsage.child_id == child_id,
            DailyUsage.local_date == today,
        )
        .scalar()
        or 0
    )
    free_consumed = min(FREE_DAILY_ALLOWANCE_SECONDS, free_consumed)
    total_earned += FREE_DAILY_ALLOWANCE_SECONDS
    total_consumed += free_consumed
    # Unused mission time does not carry over: an expired grant is not in active_entitlements (DEC-03 rejected).
    mission_remaining = max(
        0,
        sum(int(e.granted_seconds or 0) - int(e.consumed_seconds or 0) for e in active_entitlements),
    )
    free_remaining = max(0, FREE_DAILY_ALLOWANCE_SECONDS - free_consumed)
    remaining = free_remaining + mission_remaining
    daily_cap = get_daily_cap_seconds(session, family_id)

    return {
        "child_id": child_id,
        "family_id": family_id,
        "local_date": today,
        "timezone": tz_name,
        "total_earned_today_seconds": total_earned,
        "consumed_today_seconds": total_consumed,
        "remaining_seconds": remaining,
        "free_allowance_seconds": FREE_DAILY_ALLOWANCE_SECONDS,
        "free_consumed_seconds": free_consumed,
        "free_remaining_seconds": free_remaining,
        "mission_remaining_seconds": mission_remaining,
        "daily_cap_seconds": FREE_DAILY_ALLOWANCE_SECONDS + daily_cap,
        "is_exhausted": remaining <= 0,
        "active_entitlements_count": len(active_entitlements),
    }


MISSION_ALLOWANCE_COLUMNS = (
    "child_id",
    "source_type",
    "task_id",
    "submission_id",
    "granted_seconds",
    "consumed_seconds",
    "granted_at",
    "valid_from",
    "expires_at",
    "status",
)


def configured_reward_seconds(task) -> int | None:
    """The parent-configured video seconds of a custom mission, or None (daily mission or legacy row)."""
    if getattr(task, "is_custom", False) is not True:
        return None
    value = getattr(task, "reward_video_seconds", None)
    if not isinstance(value, int) or isinstance(value, bool):
        return None  # NULL (legacy) or not a stored number: the standard amount applies
    return max(0, value)


def offered_reward_seconds(task) -> int:
    """What an approval of this mission offers before the daily cap (shown to the parent before approving)."""
    configured = configured_reward_seconds(task)
    return MISSION_REWARD_ALLOWANCE_SECONDS if configured is None else configured


def is_repeating_custom(task) -> bool:
    return getattr(task, "is_custom", False) is True and getattr(task, "repeat_rule", None) is not None


def missing_repeat_reward_columns() -> list[str]:
    """Columns a repeating custom mission's once-a-day video award needs (migration 0026); empty = ready."""
    if not has_model("VideoAccessEntitlement"):
        return ["video_access_entitlements (table)"]
    model = get_model("VideoAccessEntitlement")
    return [] if hasattr(model, "repeat_reward_local_date") else ["video_access_entitlements.repeat_reward_local_date"]


def repeat_reward_day(session: Session, task, submission, now_utc: datetime):
    """The family-local day a repeating mission's video award belongs to: the day the child did it."""
    return local_date_of(session, task.family_id, submission.submitted_at or utc_naive(now_utc))


def missing_mission_allowance_columns() -> list[str]:
    """Columns the mission video grant needs that the reflected database does not have (empty = ready).

    The schema is reflected from the live database, so a migration that was never applied (0013 adds
    ``task_id``, ``submission_id`` and ``source_type``) only shows up as an ``AttributeError`` at the first
    approval. Checking up front lets an approval fail *before* anything is written, with a named cause.
    """
    if not has_model("VideoAccessEntitlement"):
        return ["video_access_entitlements (table)"]
    model = get_model("VideoAccessEntitlement")
    return [name for name in MISSION_ALLOWANCE_COLUMNS if not hasattr(model, name)]


def has_mission_entitlement_for(session: Session, submission_id: UUID) -> bool:
    """Whether this submission already earned an entitlement (the grant's idempotency key)."""
    VideoAccessEntitlement = get_model("VideoAccessEntitlement")
    return (
        session.query(VideoAccessEntitlement.id)
        .filter(VideoAccessEntitlement.submission_id == submission_id)
        .first()
        is not None
    )


def grant_mission_video_entitlement(
    session: Session,
    child,
    task,
    submission,
    now_utc: datetime | None = None,
) -> Any | None:
    """Grant video access time upon parent approval of a qualifying mission.

    Enforces:
    - Option B: parent approval check is verified by the caller.
    - Idempotency via submission_id.
    - Daily stacking cap against total mission allowance granted today.
    - End-of-local-day expiry: ``expires_at`` is the end of the family-local day of the grant (B-18).
    """
    if now_utc is None:
        now_utc = datetime.now(timezone.utc)
    now_naive = utc_naive(now_utc)

    VideoAccessEntitlement = get_model("VideoAccessEntitlement")

    # 1. Idempotency check: if entitlement already exists for this submission, return it
    existing = (
        session.query(VideoAccessEntitlement)
        .filter(VideoAccessEntitlement.submission_id == submission.id)
        .one_or_none()
    )
    if existing is not None:
        logger.info(
            "Video entitlement already exists for submission %s (child %s)",
            submission.id,
            child.id,
        )
        return existing

    # 2. A repeating custom mission earns video time once per family-local day (stars/XP are not affected).
    repeat_day = None
    if is_repeating_custom(task):
        repeat_day = repeat_reward_day(session, task, submission, now_utc)
        already = (
            session.query(VideoAccessEntitlement.id)
            .filter(
                VideoAccessEntitlement.task_id == task.id,
                VideoAccessEntitlement.child_id == child.id,
                VideoAccessEntitlement.repeat_reward_local_date == repeat_day,
            )
            .first()
        )
        if already is not None:
            logger.info(
                "Repeating mission %s already earned video time for child %s on %s; no second grant",
                task.id,
                child.id,
                repeat_day,
            )
            return None

    # 3. Local calendar day boundaries
    tz_name = family_timezone_name(session, task.family_id)
    zone = parse_timezone(tz_name)
    today = local_today(session, task.family_id, now_utc)
    start, end = local_day_bounds_utc_naive(zone, today, 1)

    # 3b. Sum total mission allowance granted today (strictly against daily cap)
    today_entitlements = (
        session.query(VideoAccessEntitlement)
        .filter(
            VideoAccessEntitlement.child_id == child.id,
            VideoAccessEntitlement.source_type == "mission_reward",
            VideoAccessEntitlement.granted_at >= start,
            VideoAccessEntitlement.granted_at < end,
        )
        .all()
    )
    total_granted_today = sum(int(e.granted_seconds or 0) for e in today_entitlements)

    # 4. Check remaining cap room
    daily_cap = get_daily_cap_seconds(session, task.family_id)
    cap_room = max(0, daily_cap - total_granted_today)
    configured = configured_reward_seconds(task)
    if configured is None:
        # A standard mission unlocks its whole amount or nothing: never a leftover slice of the cap.
        grant_amount = MISSION_REWARD_ALLOWANCE_SECONDS if cap_room >= MISSION_REWARD_ALLOWANCE_SECONDS else 0
    else:
        # The parent's configured amount, reduced to the room left under the cap (never above it).
        grant_amount = min(configured, cap_room)

    if grant_amount <= 0:
        logger.info(
            "Child %s has reached daily video cap (%ss granted today of %ss cap)",
            child.id,
            total_granted_today,
            daily_cap,
        )
        return None

    # 5. Create the mission-earned entitlement; it expires when this family-local day ends (``end``, UTC).
    entitlement = VideoAccessEntitlement(
        id=uuid4(),
        child_id=child.id,
        source_type="mission_reward",
        task_id=task.id,
        submission_id=submission.id,
        video_id=None,
        video_collection_id=None,
        granted_seconds=grant_amount,
        consumed_seconds=0,
        granted_at=now_naive,
        valid_from=now_naive,
        expires_at=end,
        status="active",
    )
    if repeat_day is not None:
        entitlement.repeat_reward_local_date = repeat_day
    session.add(entitlement)
    session.flush()
    logger.info(
        "Granted %ss video allowance to child %s for approved mission %s",
        grant_amount,
        child.id,
        task.id,
    )
    return entitlement


def consume_video_allowance(
    session: Session,
    child_id: UUID,
    family_id: UUID,
    seconds_to_consume: int,
    now_utc: datetime | None = None,
) -> int:
    """Consume watch time against the child's unexpired mission-reward entitlements, oldest first.

    Expired grants (past the end of their local day, B-18) are never charged and never revived.
    Returns the actual number of seconds deducted.
    """
    if seconds_to_consume <= 0:
        return 0

    if now_utc is None:
        now_utc = datetime.now(timezone.utc)
    now_naive = utc_naive(now_utc)

    zone = parse_timezone(family_timezone_name(session, family_id))
    active_entitlements = _spendable_mission_grants(session, child_id, zone, now_naive, lock=True)

    remaining_to_consume = seconds_to_consume
    total_consumed = 0

    for ent in active_entitlements:
        ent_remaining = (ent.granted_seconds or 0) - (ent.consumed_seconds or 0)
        if ent_remaining <= 0:
            ent.status = "exhausted"
            continue

        deduct = min(remaining_to_consume, ent_remaining)
        ent.consumed_seconds = (ent.consumed_seconds or 0) + deduct
        total_consumed += deduct
        remaining_to_consume -= deduct

        if ent.consumed_seconds >= ent.granted_seconds:
            ent.status = "exhausted"

        if remaining_to_consume <= 0:
            break

    return total_consumed



def get_child_allowance_summary(
    session: Session,
    child_id: UUID,
    family_id: UUID,
    now_utc: datetime | None = None,
) -> dict[str, Any]:
    """Read-only parent view: today's figures plus the missions that earned the time.

    Every number comes from the same calculation the child's lock uses
    (``get_child_video_allowance_today``); this adds the per-mission breakdown and
    never changes any balance.
    """
    allowance = get_child_video_allowance_today(session, child_id, family_id, now_utc)
    today = allowance["local_date"]
    zone = parse_timezone(allowance["timezone"])
    start, end = local_day_bounds_utc_naive(zone, today, 1)

    VideoAccessEntitlement = get_model("VideoAccessEntitlement")
    Task = get_model("Task")
    rows = (
        session.query(VideoAccessEntitlement, Task.title)
        .outerjoin(Task, Task.id == VideoAccessEntitlement.task_id)
        .filter(
            VideoAccessEntitlement.child_id == child_id,
            VideoAccessEntitlement.source_type == "mission_reward",
            VideoAccessEntitlement.granted_at >= start,
            VideoAccessEntitlement.granted_at < end,
        )
        .order_by(VideoAccessEntitlement.granted_at.asc())
        .all()
    )
    DailyUsage = get_model("ChildVideoDailyUsage")
    free_consumed = int(
        session.query(DailyUsage.free_watched_seconds)
        .filter(DailyUsage.child_id == child_id, DailyUsage.local_date == today)
        .scalar()
        or 0
    )
    return {
        **allowance,
        "free_allowance_seconds": FREE_DAILY_ALLOWANCE_SECONDS,
        "free_consumed_seconds": min(FREE_DAILY_ALLOWANCE_SECONDS, free_consumed),
        "mission_rewards": [
            {
                "task_id": entitlement.task_id,
                "task_title": title,
                "granted_seconds": int(entitlement.granted_seconds or 0),
                "consumed_seconds": int(entitlement.consumed_seconds or 0),
                "granted_at": utc_aware(entitlement.granted_at),
            }
            for entitlement, title in rows
        ],
    }
