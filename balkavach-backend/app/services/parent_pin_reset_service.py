import hashlib
import secrets
from datetime import datetime, timedelta, timezone

from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.exceptions import APIError
from app.core.security import hash_password
from app.db.base import get_model
from app.services.auth_service import ensure_pin_is_not_trivial


_TOKEN_PREFIX = "bvkpin_"


def _digest(token: str) -> str:
	return hashlib.sha256(token.encode("utf-8")).hexdigest()


def create_parent_pin_reset_tokens(session: Session, parents: list) -> list[tuple[object, str]]:
	ResetToken = get_model("PasswordResetToken")
	now = datetime.now(timezone.utc)
	issued = []
	for parent in parents:
		if not getattr(parent, "email_verified_at", None):
			continue
		session.query(ResetToken).filter(
			ResetToken.user_id == parent.id,
			ResetToken.used_at.is_(None),
		).update({ResetToken.used_at: now}, synchronize_session=False)
		token = _TOKEN_PREFIX + secrets.token_urlsafe(48)
		session.add(ResetToken(
			user_id=parent.id,
			token_hash=_digest(token),
			expires_at=now + timedelta(minutes=settings.parent_pin_reset_expire_minutes),
		))
		issued.append((parent, token))
	session.flush()
	return issued


def validate_parent_pin_reset_token(session: Session, token: str) -> None:
	_reset_row(session, token)


def consume_parent_pin_reset_token(session: Session, token: str, pin: str) -> None:
	row = _reset_row(session, token)
	ensure_pin_is_not_trivial(pin)
	User = get_model("User")
	parent = session.query(User).filter(
		User.id == row.user_id,
		User.role == "parent",
		User.is_active.is_(True),
	).one_or_none()
	if parent is None:
		raise APIError(400, "invalid_reset_token", "This PIN reset link is invalid or expired")

	ResetToken = get_model("PasswordResetToken")
	now = datetime.now(timezone.utc)
	parent.parent_pin_hash = hash_password(pin)
	row.used_at = now
	session.query(ResetToken).filter(
		ResetToken.user_id == parent.id,
		ResetToken.used_at.is_(None),
	).update({ResetToken.used_at: now}, synchronize_session=False)

	from app.services.session_service import revoke_user_sessions
	from app.services.attempt_lockout import parent_mode_lockout

	revoke_user_sessions(session, parent.id)
	parent_mode_lockout.lift_after_recovery(_lockout_subjects(session, parent))
	session.flush()


def _lockout_subjects(session: Session, parent) -> list[str]:
	"""Everything wrong answers for this parent may have locked: the account, their families and the
	children's devices in them (see ``parent_mode_service.enter_parent_mode``)."""
	FamilyMember = get_model("FamilyMember")
	ChildProfile = get_model("ChildProfile")
	AuthSession = get_model("AuthSession")
	families = [
		family_id
		for (family_id,) in session.query(FamilyMember.family_id).filter(
			FamilyMember.user_id == parent.id,
			FamilyMember.relationship == "parent",
			FamilyMember.is_active.is_(True),
		)
	]
	devices = (
		session.query(AuthSession.id)
		.join(ChildProfile, ChildProfile.user_id == AuthSession.user_id)
		.filter(ChildProfile.family_id.in_(families), AuthSession.revoked_at.is_(None))
	)
	return [
		f"account:{parent.id}",
		*(f"family:{family_id}" for family_id in families),
		*(f"device:{session_id}" for (session_id,) in devices),
	]


def _reset_row(session: Session, token: str):
	if not token.startswith(_TOKEN_PREFIX):
		raise APIError(400, "invalid_reset_token", "This PIN reset link is invalid or expired")
	ResetToken = get_model("PasswordResetToken")
	now = datetime.now(timezone.utc)
	row = (
		session.query(ResetToken)
		.filter(ResetToken.token_hash == _digest(token))
		.with_for_update()
		.one_or_none()
	)
	if row is None or row.used_at is not None or row.expires_at <= now:
		raise APIError(400, "invalid_reset_token", "This PIN reset link is invalid or expired")
	return row
