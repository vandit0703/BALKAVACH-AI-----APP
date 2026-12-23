import hashlib
from datetime import datetime, timezone

from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.exceptions import APIError
from app.core.security import hash_password, verify_password
from app.db.base import get_model
from app.schemas.auth import LoginRequest, RegistrationRequest, TokenResponse
from app.services.email_verification_service import create_verification
from app.services.attempt_lockout import parent_mode_lockout
from app.services.session_service import start_session


_DUMMY_HASH: str | None = None


def _dummy_password_hash() -> str:
	global _DUMMY_HASH
	if _DUMMY_HASH is None:
		_DUMMY_HASH = hash_password("balkavach-timing-equalisation-value")
	return _DUMMY_HASH


def register_parent(session: Session, request: RegistrationRequest) -> tuple[str, str]:
	User = get_model("User")
	email = str(request.email).strip().lower()
	if session.query(User.id).filter(User.email == email).first():
		raise APIError(409, "email_in_use", "An account with this email already exists")

	user = User(
		full_name=request.full_name.strip(),
		email=email,
		password_hash=hash_password(request.password),
		role="parent",
		preferred_language="en",
		is_active=True,
		email_verified_at=None,
	)
	session.add(user)
	try:
		session.flush()
		otp = create_verification(session, user)
		session.commit()
	except IntegrityError as error:
		session.rollback()
		raise APIError(409, "account_conflict", "An account with these details already exists") from error
	return email, otp


def authenticate_user(session: Session, request: LoginRequest) -> TokenResponse:
	User = get_model("User")
	child_profile = None
	if request.username is not None:
		ChildProfile = get_model("ChildProfile")
		FamilyMember = get_model("FamilyMember")
		user = (
			session.query(User)
			.join(ChildProfile, ChildProfile.user_id == User.id)
			.join(FamilyMember, FamilyMember.user_id == User.id)
			.filter(
				User.username == request.username,
				User.role == "child",
				User.is_active.is_(True),
				ChildProfile.is_active.is_(True),
				FamilyMember.family_id == ChildProfile.family_id,
				FamilyMember.relationship == "child",
				FamilyMember.is_active.is_(True),
			)
			.one_or_none()
		)
	else:
		email = str(request.email).strip().lower()
		user = session.query(User).filter(User.email == email, User.is_active.is_(True)).one_or_none()
	if request.email is not None and user is not None and user.role == "parent":
		subject = _login_subject(email, user)
		locked = parent_mode_lockout.locked_for(subject)
		if locked:
			raise _locked_login_error(locked)
	elif request.email is not None:
		subject = _login_subject(email)
		locked = parent_mode_lockout.locked_for(subject)
		if locked:
			raise _locked_login_error(locked)
	if user is None or not user.password_hash:
		# Same hashing work as a real attempt, so response time does not reveal whether the account exists.
		verify_password(request.password, _dummy_password_hash())
		if request.email is not None:
			result = parent_mode_lockout.record_failure(subject)
			if result.locked_for:
				raise _locked_login_error(result.locked_for)
		raise APIError(401, "invalid_credentials", "Username or password is incorrect")
	if not verify_password(request.password, user.password_hash):
		if request.email is not None and user.role == "parent":
			result = parent_mode_lockout.record_failure(subject)
			if result.locked_for:
				raise _locked_login_error(result.locked_for)
		raise APIError(401, "invalid_credentials", "Username or password is incorrect")
	if request.email is not None and user.role == "parent" and user.email_verified_at is None:
		raise APIError(403, "email_not_verified", "Verify your email address before signing in")
	if request.email is not None and user.role == "parent":
		parent_mode_lockout.record_success(subject)
	if request.username is not None:
		child_profile = session.query(ChildProfile).filter(
			ChildProfile.user_id == user.id,
			ChildProfile.is_active.is_(True),
		).one_or_none()
		if child_profile is None:
			raise APIError(401, "invalid_credentials", "Username or password is incorrect")
		# Only after the password matched, so this never reveals anything to someone without it.
		from app.services import consent_service

		consent_service.require_family_consent(session, child_profile.family_id)

	user.last_login_at = datetime.now(timezone.utc).replace(tzinfo=None)
	response = start_session(session, user)
	if child_profile is not None:
		response.child_id = child_profile.id
	session.commit()
	return response


def _login_subject(email: str, user=None) -> str:
	if user is not None:
		return f"account:{user.id}"
	digest = hashlib.sha256(email.strip().lower().encode("utf-8")).hexdigest()[:32]
	return f"account-email:{digest}"


def _locked_login_error(seconds: int) -> APIError:
	return APIError(
		423,
		"parent_login_locked",
		"Too many incorrect attempts. Please try again later.",
		headers={"Retry-After": str(max(1, seconds))},
		details={"retry_after_seconds": max(1, seconds)},
	)


def authenticate_parent_with_pin(session: Session, request) -> TokenResponse:
	User = get_model("User")
	email = str(request.email).strip().lower()
	user = (
		session.query(User)
		.filter(User.email == email, User.role == "parent", User.is_active.is_(True))
		.one_or_none()
	)
	subject = _login_subject(email, user)
	locked = parent_mode_lockout.locked_for(subject)
	if locked:
		raise _locked_login_error(locked)

	stored_hash = getattr(user, "parent_pin_hash", None) if user is not None else None
	if not stored_hash:
		stored_hash = _dummy_password_hash()
	pin_ok = verify_password(request.pin, stored_hash)

	if not (
		user is not None
		and stored_hash is not None
		and getattr(user, "parent_pin_hash", None)
		and user.email_verified_at is not None
		and pin_ok
	):
		result = parent_mode_lockout.record_failure(subject)
		session.commit()
		if result.locked_for:
			raise _locked_login_error(result.locked_for)
		raise APIError(
			401,
			"invalid_credentials",
			"Email or PIN is incorrect",
			details={"attempts_remaining": result.attempts_remaining},
		)

	parent_mode_lockout.record_success(subject)
	user.last_login_at = datetime.now(timezone.utc).replace(tzinfo=None)
	response = start_session(session, user)
	session.commit()
	return response


def ensure_pin_is_not_trivial(pin: str) -> None:
	"""Refuse the PINs a guesser tries first: 111111, 121212, 123123 and straight runs (123456, 654321).

	A PIN alone signs a parent in from any phone, so five tries must not be worth making. Checked only when
	a PIN is chosen; a PIN saved earlier keeps working."""
	repeated = any(pin == pin[:size] * (len(pin) // size) for size in (1, 2, 3))
	steps = {(int(after) - int(before)) % 10 for before, after in zip(pin, pin[1:])}
	if repeated or steps in ({1}, {9}):
		raise APIError(422, "weak_pin", "This PIN is too easy to guess. Choose a different one.")


def set_parent_pin(session: Session, parent, pin: str) -> None:
	ensure_pin_is_not_trivial(pin)
	parent.parent_pin_hash = hash_password(pin)
	session.commit()
