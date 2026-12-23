import logging
from uuid import UUID

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Request, Response, status
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.dependencies import current_session_id, get_current_user, require_child, require_parent
from app.core.rate_limit import (
	enforce,
	login_code_request_limiter,
	login_limiter,
	otp_verify_limiter,
	password_reset_limiter,
	parent_mode_limiter,
	parent_pin_limiter,
	password_change_limiter,
	registration_limiter,
	verification_resend_limiter,
)
from app.core.security import verify_password
from app.db.base import get_model
from app.db.session import get_db
from app.schemas.auth import (
	LoginRequest,
	ParentModeEnterRequest,
	ParentPinLoginRequest,
	ParentPinResetRequest,
	ParentPinResetValidateRequest,
	ParentPinSetRequest,
	ParentPinStatus,
	PasswordChangeRequest,
	PasswordResetConfirm,
	PasswordResetRequest,
	RefreshRequest,
	RegistrationAccepted,
	RegistrationRequest,
	EmailVerificationRequest,
	EmailVerificationResendRequest,
	LoginCodeRequest,
	LoginCodeVerify,
	TokenResponse,
	UserPublic,
)
from app.services import account_security_service, login_code_service
from app.services.auth_service import authenticate_parent_with_pin, authenticate_user, register_parent, set_parent_pin
from app.services.parent_pin_reset_service import create_parent_pin_reset_tokens, consume_parent_pin_reset_token, validate_parent_pin_reset_token
from app.services.email_verification_service import resend_verification, verify_parent_email
from app.services.password_reset_service import consume_reset_token, create_reset_token
from app.core.exceptions import APIError
from app.services.attempt_lockout import parent_mode_lockout
from app.services.parent_mode_service import enter_parent_mode
from app.services.session_service import end_parent_mode_session, revoke, revoke_user_sessions, rotate, start_session

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/auth", tags=["authentication"])


@router.post("/register", response_model=RegistrationAccepted, status_code=status.HTTP_202_ACCEPTED)
def register(
	request: RegistrationRequest,
	http_request: Request,
	background: BackgroundTasks,
	session: Session = Depends(get_db),
) -> RegistrationAccepted:
	enforce(
		registration_limiter,
		f"{http_request.client.host if http_request.client else 'unknown'}:{request.email}",
		limit=settings.registration_rate_limit,
		window_seconds=settings.login_rate_window_seconds,
	)
	# No account is created when its verification code could never be delivered.
	_require_email_delivery()
	email, otp = register_parent(session, request)
	background.add_task(_deliver_verification, email, otp)
	return RegistrationAccepted(email=email)


def _require_email_delivery() -> None:
	"""Refuse (the same way for every address) when the server cannot send email at all.

	Checked before any account lookup so the answer reveals nothing about accounts, and so the app is
	never told a code was sent when none can be."""
	from app.integrations import email as mailer

	if not mailer.email_configured():
		logger.error("A one-time code was requested but SMTP email is not configured")
		raise APIError(503, "email_unavailable", "Email codes are not available right now. Please try again later.")


def _deliver_verification(email: str, otp: str) -> None:
	try:
		from app.integrations import email as mailer

		mailer.send_parent_verification(email, otp)
	except Exception:
		logger.exception("Parent verification email delivery failed")


def _enforce_code_verification_limits(purpose: str, email: str, http_request: Request) -> None:
	"""Guesses at one-time codes: limited per address (any client) and per client (any address)."""
	window = settings.otp_verify_window_seconds
	enforce(
		otp_verify_limiter,
		f"{purpose}:email:{email.strip().lower()}",
		limit=settings.otp_verify_rate_limit,
		window_seconds=window,
	)
	enforce(
		otp_verify_limiter,
		f"{purpose}:ip:{_client_ip(http_request)}",
		limit=settings.otp_verify_ip_rate_limit,
		window_seconds=window,
	)


@router.post("/verify-email", response_model=TokenResponse)
def verify_email(
	request: EmailVerificationRequest,
	http_request: Request,
	session: Session = Depends(get_db),
) -> TokenResponse:
	"""Verify a new parent's email with the registration code and start their session.

	The session is created only after this account's registration code was checked and consumed."""
	_enforce_code_verification_limits("registration", str(request.email), http_request)
	return verify_parent_email(session, str(request.email), request.otp)


@router.post("/resend-verification", status_code=status.HTTP_202_ACCEPTED)
def resend_email_verification(
	request: EmailVerificationResendRequest,
	http_request: Request,
	background: BackgroundTasks,
	session: Session = Depends(get_db),
) -> Response:
	email = str(request.email).strip().lower()
	enforce(
		verification_resend_limiter,
		_client_ip(http_request),
		limit=settings.verification_resend_rate_limit,
		window_seconds=60,
	)
	_require_email_delivery()
	result = resend_verification(session, email)
	if result is not None:
		delivery_email, otp = result
		session.commit()
		background.add_task(_deliver_verification, delivery_email, otp)
	return Response(status_code=status.HTTP_202_ACCEPTED)


@router.post("/login", response_model=TokenResponse)
def login(request: LoginRequest, http_request: Request, session: Session = Depends(get_db)) -> TokenResponse:
	identifier = request.email or request.username or "unknown"
	enforce(
		login_limiter,
		f"{http_request.client.host if http_request.client else 'unknown'}:{identifier}",
		limit=settings.login_rate_limit,
		window_seconds=settings.login_rate_window_seconds,
	)
	return authenticate_user(session, request)


@router.post("/login/pin", response_model=TokenResponse)
def login_with_pin(request: ParentPinLoginRequest, http_request: Request, session: Session = Depends(get_db)) -> TokenResponse:
	identifier = str(request.email).strip().lower()
	enforce(
		login_limiter,
		f"{_client_ip(http_request)}:{identifier}",
		limit=settings.login_rate_limit,
		window_seconds=settings.login_rate_window_seconds,
	)
	enforce(
		parent_pin_limiter,
		f"login-ip:{_client_ip(http_request)}",
		limit=settings.parent_pin_ip_rate_limit,
		window_seconds=settings.parent_pin_window_seconds,
	)
	enforce(
		parent_pin_limiter,
		identifier,
		limit=settings.parent_pin_rate_limit,
		window_seconds=settings.parent_pin_window_seconds,
	)
	return authenticate_parent_with_pin(session, request)


def _deliver_login_code(email: str, otp: str) -> None:
	try:
		from app.integrations import email as mailer

		mailer.send_login_code(email, otp, minutes=login_code_service.CODE_EXPIRY_MINUTES)
	except Exception:
		logger.exception("Sign-in code email delivery failed")


def _require_login_codes() -> None:
	if not login_code_service.available():
		logger.error("Sign-in codes requested but migration 0025 (auth_otp_challenges) is not applied")
		raise APIError(503, "login_code_unavailable", "Sign-in with an email code is not available right now.")


@router.post("/login-code/request", status_code=status.HTTP_202_ACCEPTED)
def request_login_code(
	request: LoginCodeRequest,
	http_request: Request,
	background: BackgroundTasks,
	session: Session = Depends(get_db),
) -> Response:
	"""Email a one-time sign-in code to an existing, verified parent account.

	Every address gets the same 202 (sent, unknown, unverified or still in the resend cooldown), so the
	answer does not reveal whether an account exists. Delivery runs after the response for the same reason.
	"""
	email = str(request.email).strip().lower()
	window = settings.login_code_request_window_seconds
	enforce(
		login_code_request_limiter,
		f"ip:{_client_ip(http_request)}",
		limit=settings.login_code_request_ip_rate_limit,
		window_seconds=window,
	)
	enforce(
		login_code_request_limiter,
		f"email:{email}",
		limit=settings.login_code_request_rate_limit,
		window_seconds=window,
	)
	_require_login_codes()
	_require_email_delivery()
	issued = login_code_service.issue_login_code(session, email)
	session.commit()
	if issued is not None:
		background.add_task(_deliver_login_code, *issued)
	return Response(status_code=status.HTTP_202_ACCEPTED)


@router.post("/login-code/verify", response_model=TokenResponse)
def verify_login_code(
	request: LoginCodeVerify,
	http_request: Request,
	session: Session = Depends(get_db),
) -> TokenResponse:
	"""Exchange a correct, unexpired, unused sign-in code for a normal parent session."""
	_enforce_code_verification_limits("login", str(request.email), http_request)
	_require_login_codes()
	return login_code_service.sign_in_with_code(session, str(request.email), request.otp)


def _deliver_password_reset(email: str, token: str) -> None:
	try:
		from app.integrations import email as mailer

		mailer.send_password_reset(email, token)
	except Exception:
		logger.exception("Password reset delivery failed")


@router.post("/password/forgot", status_code=status.HTTP_202_ACCEPTED)
def forgot_password(
	request: PasswordResetRequest,
	http_request: Request,
	background: BackgroundTasks,
	session: Session = Depends(get_db),
) -> Response:
	enforce(
		password_reset_limiter,
		_client_ip(http_request),
		limit=settings.password_reset_rate_limit,
		window_seconds=settings.password_reset_window_seconds,
	)
	from app.integrations import email as mailer

	if not mailer.password_reset_configured():
		# Checked before the account lookup, so every address gets the same answer (no enumeration), and
		# the parent is not told "sent" when no email can ever leave the server.
		logger.error("Password reset requested but reset email is not configured (SMTP or PASSWORD_RESET_URL)")
		raise APIError(
			503,
			"password_reset_unavailable",
			"Password reset by email is not available right now. Please try again later.",
		)
	User = get_model("User")
	user = session.query(User).filter(User.email == str(request.email).lower(), User.is_active.is_(True)).one_or_none()
	if user is not None and user.role == "parent":
		token = create_reset_token(session, user)
		session.commit()
		# Delivery (SMTP) runs after the response so a known and an unknown address answer in the same time.
		background.add_task(_deliver_password_reset, str(user.email), token)
	return Response(status_code=status.HTTP_202_ACCEPTED)


@router.post("/password/reset", status_code=status.HTTP_204_NO_CONTENT)
def reset_password(request: PasswordResetConfirm, session: Session = Depends(get_db)) -> Response:
	consume_reset_token(session, request.token, request.password)
	session.commit()
	return Response(status_code=status.HTTP_204_NO_CONTENT)


def _client_ip(http_request: Request) -> str:
	return http_request.client.host if http_request.client else "unknown"


@router.post("/parent-mode/enter", response_model=TokenResponse)
def parent_mode_enter(
	request: ParentModeEnterRequest,
	http_request: Request,
	child=Depends(require_child),
	child_user=Depends(get_current_user),
	session_id=Depends(current_session_id),
	session: Session = Depends(get_db),
) -> TokenResponse:
	"""Leave child mode through a child-family-resolved parent credential. Email is not accepted."""
	enforce(
		parent_mode_limiter,
		f"{_client_ip(http_request)}:{session_id or child_user.id}",
		limit=settings.parent_mode_rate_limit,
		window_seconds=settings.parent_mode_rate_window_seconds,
	)
	return enter_parent_mode(
		session,
		child=child,
		child_user=child_user,
		session_id=session_id,
		pin=request.pin,
		password=request.password,
	)


def _deliver_parent_pin_reset(email: str, token: str) -> None:
	"""Never raises: background tasks run in order, so one refused mailbox would stop the next parent's email."""
	try:
		from app.integrations import email as mailer

		mailer.send_parent_pin_reset(email, token)
	except Exception:
		logger.exception("Parent PIN reset delivery failed")


@router.post("/parent-pin/forgot", status_code=status.HTTP_202_ACCEPTED)
def forgot_parent_pin(
	http_request: Request,
	background: BackgroundTasks,
	child=Depends(require_child),
	child_user=Depends(get_current_user),
	session: Session = Depends(get_db),
) -> Response:
	enforce(
		parent_pin_limiter,
		f"{_client_ip(http_request)}:{child_user.id}",
		limit=settings.parent_pin_rate_limit,
		window_seconds=settings.parent_pin_window_seconds,
	)
	from app.integrations import email as mailer
	if not mailer.password_reset_configured():
		logger.error("Parent PIN recovery requested but reset email is not configured")
		return Response(status_code=status.HTTP_202_ACCEPTED)
	User = get_model("User")
	FamilyMember = get_model("FamilyMember")
	parents = (
		session.query(User)
		.join(FamilyMember, FamilyMember.user_id == User.id)
		.filter(
			FamilyMember.family_id == child.family_id,
			FamilyMember.relationship == "parent",
			FamilyMember.is_active.is_(True),
			User.role == "parent",
			User.is_active.is_(True),
		)
		.all()
	)
	issued = create_parent_pin_reset_tokens(session, parents)
	if issued:
		session.commit()
		for parent, token in issued:
			background.add_task(_deliver_parent_pin_reset, str(parent.email), token)
	return Response(status_code=status.HTTP_202_ACCEPTED)


@router.post("/parent-pin/reset/validate", status_code=status.HTTP_204_NO_CONTENT)
def validate_parent_pin_reset(request: ParentPinResetValidateRequest, http_request: Request, session: Session = Depends(get_db)) -> Response:
	enforce(
		parent_pin_limiter,
		f"reset-validation:{_client_ip(http_request)}",
		limit=settings.parent_pin_rate_limit,
		window_seconds=settings.parent_pin_window_seconds,
	)
	validate_parent_pin_reset_token(session, request.token)
	return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/parent-pin/reset", status_code=status.HTTP_204_NO_CONTENT)
def reset_parent_pin(request: ParentPinResetRequest, http_request: Request, session: Session = Depends(get_db)) -> Response:
	enforce(
		parent_pin_limiter,
		f"reset-submit:{_client_ip(http_request)}",
		limit=settings.parent_pin_rate_limit,
		window_seconds=settings.parent_pin_window_seconds,
	)
	consume_parent_pin_reset_token(session, request.token, request.pin)
	session.commit()
	return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/parent-pin/verify", include_in_schema=False)
def verify_parent_pin_removed() -> None:
	"""Removed: an unauthenticated email + PIN exchange for a parent session was unsafe.

	Kept as a tombstone so old app builds fail clearly (and no credential is ever evaluated).
	Use ``POST /auth/parent-mode/enter`` from a child session instead."""
	raise APIError(410, "endpoint_removed", "Update the app to switch to parent mode.")


@router.get("/parent-pin", response_model=ParentPinStatus)
def parent_pin_status(parent=Depends(require_parent)) -> ParentPinStatus:
	return ParentPinStatus(is_set=bool(getattr(parent, "parent_pin_hash", None)))


@router.post("/parent-pin", status_code=status.HTTP_204_NO_CONTENT)
def update_parent_pin(
	request: ParentPinSetRequest,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> Response:
	"""Set the Parent PIN (used by ``/login/pin`` and ``/parent-mode/enter``). Changing an existing
	PIN needs the current PIN or the account password, with account-level lockout."""
	existing = getattr(parent, "parent_pin_hash", None)
	if existing:
		subject = f"pin-change:{parent.id}"
		locked = parent_mode_lockout.locked_for(subject)
		if locked:
			raise APIError(
				423,
				"pin_change_locked",
				"Too many incorrect attempts. Please try again later.",
				headers={"Retry-After": str(locked)},
			)
		if request.current_pin is not None:
			proven = verify_password(request.current_pin, existing)
		elif request.current_password is not None:
			proven = bool(parent.password_hash) and verify_password(request.current_password, parent.password_hash)
		else:
			raise APIError(403, "current_credential_required", "Enter your current PIN or password to change the PIN.")
		if not proven:
			parent_mode_lockout.record_failure(subject)
			raise APIError(403, "current_credential_invalid", "The current PIN or password is incorrect.")
		parent_mode_lockout.record_success(subject)
	set_parent_pin(session, parent, request.pin)
	return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/me", response_model=UserPublic)
def me(user=Depends(get_current_user)) -> UserPublic:
	return UserPublic.model_validate(user)


@router.post("/children/{child_id}/session", response_model=TokenResponse)
def issue_child_session(
	child_id: UUID,
	parent=Depends(require_parent),
	session_id=Depends(current_session_id),
	session: Session = Depends(get_db),
) -> TokenResponse:
	ChildProfile = get_model("ChildProfile")
	child = session.query(ChildProfile).filter(
		ChildProfile.id == child_id,
		ChildProfile.is_active.is_(True),
	).one_or_none()
	if child is None:
		raise HTTPException(status_code=404, detail="Child profile not found")
	FamilyMember = get_model("FamilyMember")
	membership = session.query(FamilyMember.id).filter(
		FamilyMember.family_id == child.family_id,
		FamilyMember.user_id == parent.id,
		FamilyMember.is_active.is_(True),
	).first()
	if membership is None:
		raise HTTPException(status_code=404, detail="Child profile not found")
	User = get_model("User")
	child_user = session.query(User).filter(
		User.id == child.user_id,
		User.role == "child",
		User.is_active.is_(True),
	).one_or_none()
	if child_user is None:
		raise HTTPException(status_code=404, detail="Child profile not found")
	from app.services import consent_service

	consent_service.require_family_consent(session, child.family_id)
	response = start_session(session, child_user, issued_by=parent.id)
	response.child_id = child.id
	# Handing the device back to the child ends a parent-mode session on the server, atomically with the
	# new child session (the app also logs out, best effort).
	end_parent_mode_session(session, session_id)
	session.commit()
	return response


def _owned_child_user(session: Session, parent, child_id: UUID):
	ChildProfile = get_model("ChildProfile")
	child = session.query(ChildProfile).filter(ChildProfile.id == child_id).one_or_none()
	if child is None:
		raise HTTPException(status_code=404, detail="Child profile not found")
	FamilyMember = get_model("FamilyMember")
	if not session.query(FamilyMember.id).filter(
		FamilyMember.family_id == child.family_id,
		FamilyMember.user_id == parent.id,
		FamilyMember.is_active.is_(True),
	).first():
		raise HTTPException(status_code=404, detail="Child profile not found")
	return child


@router.delete("/children/{child_id}/sessions", status_code=status.HTTP_204_NO_CONTENT)
def revoke_child_sessions(
	child_id: UUID,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> Response:
	"""End every signed-in device of one child (e.g. a lost tablet)."""
	child = _owned_child_user(session, parent, child_id)
	revoke_user_sessions(session, child.user_id)
	return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/refresh", response_model=TokenResponse)
def refresh(request: RefreshRequest, session: Session = Depends(get_db)) -> TokenResponse:
	return rotate(session, request.refresh_token)


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
def logout(request: RefreshRequest, session: Session = Depends(get_db)) -> Response:
	revoke(session, request.refresh_token)
	return Response(status_code=status.HTTP_204_NO_CONTENT)


# Wrong current passwords per parent account (not per IP) before a pause.
PASSWORD_CHANGE_LIMIT = 5
PASSWORD_CHANGE_WINDOW_SECONDS = 900


@router.post("/password/change", response_model=TokenResponse)
def change_password(
	request: PasswordChangeRequest,
	parent=Depends(require_parent),
	session_id=Depends(current_session_id),
	session: Session = Depends(get_db),
) -> TokenResponse:
	"""Parent only, from their own sign-in (not a parent-mode session on a child's
	device). Ends every session of this parent and returns a new one for this device."""
	enforce(
		password_change_limiter,
		f"user:{parent.id}",
		limit=PASSWORD_CHANGE_LIMIT,
		window_seconds=PASSWORD_CHANGE_WINDOW_SECONDS,
	)
	return account_security_service.change_password(
		session,
		parent,
		session_id,
		current_password=request.current_password,
		new_password=request.new_password,
	)


@router.post("/logout-all", status_code=status.HTTP_204_NO_CONTENT)
def logout_all(
	parent=Depends(require_parent),
	session_id=Depends(current_session_id),
	session: Session = Depends(get_db),
) -> Response:
	"""Parent only: sign out of every device, this one included. Children's own
	sessions are not affected (a parent ends those per child)."""
	account_security_service.sign_out_everywhere(session, parent, session_id)
	return Response(status_code=status.HTTP_204_NO_CONTENT)


class _AccountDeleteBody(LoginRequest.__base__):
	password: str = ""


@router.delete("/account", status_code=status.HTTP_204_NO_CONTENT)
def delete_account(
	request: _AccountDeleteBody,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> Response:
	"""Permanently delete the parent account, sole-parent families, child profiles, and proof photos."""
	from app.core.security import verify_password
	from app.services.account_deletion_service import AccountNotFoundError, delete_parent_account

	enforce(
		password_change_limiter,
		f"account-delete:{parent.id}",
		limit=PASSWORD_CHANGE_LIMIT,
		window_seconds=PASSWORD_CHANGE_WINDOW_SECONDS,
	)
	if not request.password or not verify_password(request.password, parent.password_hash):
		raise HTTPException(status_code=403, detail="Password verification failed")

	try:
		delete_parent_account(session, parent.id)
	except AccountNotFoundError as error:
		raise HTTPException(status_code=404, detail="Account not found") from error
	return Response(status_code=status.HTTP_204_NO_CONTENT)


class _PublicDeleteRequestBody(LoginRequest.__base__):
	email: str


class _PublicDeleteConfirmBody(LoginRequest.__base__):
	email: str
	otp: str
	confirm: bool = False


PUBLIC_DELETE_REQUEST_MESSAGE = "If an account exists for that email, a verification code has been sent."


def _deliver_deletion_code(email: str, otp: str, minutes: int) -> None:
	"""Background delivery of a web-deletion code, after the response has been sent.

	A failure is logged with the exception type only: SMTP errors can echo the recipient address,
	and the requester has already received the generic answer, so nothing reveals the account.
	"""
	try:
		from app.integrations import email as mailer

		mailer.send_account_deletion_code(email, otp, minutes=minutes)
	except Exception as error:  # noqa: BLE001 - delivery must never raise after the response
		logger.error("account_deletion.code_email_failed error_type=%s", type(error).__name__)


@router.post("/account/delete-request", status_code=status.HTTP_202_ACCEPTED)
def request_public_account_deletion(
	request: _PublicDeleteRequestBody,
	http_request: Request,
	background: BackgroundTasks,
	session: Session = Depends(get_db),
) -> dict[str, str]:
	"""Public web deletion step 1: send a one-time code without disclosing whether the email exists.

	Every address gets the same 202 and body. The code is hashed on every path (known, unknown,
	inactive, cooldown) so the request does similar work either way, and the email is sent by a
	background task after the response, so SMTP latency is not visible to the requester.
	"""
	from app.integrations import email as mailer
	from app.services.account_deletion_service import DELETE_OTP_EXPIRY_MINUTES, issue_deletion_code

	normalized = str(request.email).strip().lower()
	enforce(
		login_code_request_limiter,
		f"delreq_ip:{_client_ip(http_request)}",
		limit=settings.login_code_request_ip_rate_limit,
		window_seconds=settings.login_code_request_window_seconds,
	)
	enforce(
		login_code_request_limiter,
		f"delreq_email:{normalized}",
		limit=settings.login_code_request_rate_limit,
		window_seconds=settings.login_code_request_window_seconds,
	)
	if not mailer.email_configured():
		raise HTTPException(status_code=503, detail="Email delivery is not configured")
	issued = issue_deletion_code(session, normalized)
	if issued is not None:
		target_email, otp = issued
		background.add_task(_deliver_deletion_code, target_email, otp, DELETE_OTP_EXPIRY_MINUTES)
	return {"message": PUBLIC_DELETE_REQUEST_MESSAGE}


@router.post("/account/delete-confirm", status_code=status.HTTP_204_NO_CONTENT)
def confirm_public_account_deletion(
	request: _PublicDeleteConfirmBody,
	http_request: Request,
	session: Session = Depends(get_db),
) -> Response:
	"""Public web deletion step 2: verify OTP + explicit confirmation and permanently delete."""
	from app.core.exceptions import APIError
	from app.services.account_deletion_service import AccountNotFoundError, confirm_deletion_with_code

	if not request.confirm:
		raise APIError(422, "confirmation_required", "Please confirm that you want to permanently delete your account.")
	normalized = str(request.email).strip().lower()
	enforce(
		otp_verify_limiter,
		f"delconf_ip:{_client_ip(http_request)}",
		limit=settings.otp_verify_ip_rate_limit,
		window_seconds=settings.otp_verify_window_seconds,
	)
	enforce(
		otp_verify_limiter,
		f"delconf_email:{normalized}",
		limit=settings.otp_verify_rate_limit,
		window_seconds=settings.otp_verify_window_seconds,
	)
	try:
		confirm_deletion_with_code(session, normalized, request.otp.strip())
	except AccountNotFoundError as error:
		raise APIError(400, "invalid_deletion_code", "The verification code is invalid or has expired.") from error
	return Response(status_code=status.HTTP_204_NO_CONTENT)


class _ChildLinkRedeemBody(LoginRequest.__base__):
	code: str


@router.post("/child-link/redeem", response_model=TokenResponse)
def redeem_child_link_code(
	request: _ChildLinkRedeemBody,
	http_request: Request,
	session: Session = Depends(get_db),
) -> TokenResponse:
	"""Redeem a single-use, short-lived child linking code/QR payload and issue a child session (DEC-05)."""
	import hashlib
	from datetime import datetime, timezone
	from app.core.exceptions import APIError
	from app.db.base import get_model, has_model
	from app.services.admin_service import record_audit
	from app.utils import utc_naive

	enforce(
		login_limiter,
		f"child_link:{_client_ip(http_request)}",
		limit=settings.login_rate_limit,
		window_seconds=settings.login_rate_window_seconds,
	)
	if not has_model("ChildLinkCode"):
		raise HTTPException(status_code=503, detail="Child linking is not configured")

	raw = request.code.strip()
	if raw.startswith("balkavach://"):
		from urllib.parse import parse_qs, urlparse

		raw = (parse_qs(urlparse(raw).query).get("code") or [""])[0].strip()
	normalized = raw.upper()
	if len(normalized) < 6 or len(normalized) > 32:
		raise APIError(400, "invalid_link_code", "Invalid linking code")

	code_hash = hashlib.sha256(normalized.encode("utf-8")).hexdigest()
	ChildLinkCode = get_model("ChildLinkCode")
	row = session.query(ChildLinkCode).filter(ChildLinkCode.code_hash == code_hash).with_for_update().one_or_none()
	now = utc_naive(datetime.now(timezone.utc))
	if row is None or row.is_revoked or row.used_at is not None or row.expires_at <= now:
		if row is not None:
			record_audit(session, row.created_by, "child_link.failed", "child_profile", row.child_id, {"reason": "expired_or_used"})
			session.commit()
		raise APIError(400, "invalid_or_expired_link_code", "This linking code is invalid or expired")

	ChildProfile = get_model("ChildProfile")
	User = get_model("User")
	child = (
		session.query(ChildProfile)
		.filter(ChildProfile.id == row.child_id, ChildProfile.family_id == row.family_id, ChildProfile.is_active.is_(True))
		.one_or_none()
	)
	child_user = (
		session.query(User)
		.filter(User.id == child.user_id, User.role == "child", User.is_active.is_(True))
		.one_or_none()
		if child is not None
		else None
	)
	if child is None or child_user is None:
		raise APIError(404, "child_not_found", "Child profile not found")
	from app.services import consent_service

	# Checked before the code is used up, so it still works once a parent accepts again (until it expires).
	consent_service.require_family_consent(session, child.family_id)

	row.used_at = now
	response = start_session(session, child_user, issued_by=row.created_by)
	response.child_id = child.id
	record_audit(session, row.created_by, "child_link.redeemed", "child_profile", child.id, {"link_id": str(row.id)})
	session.commit()
	return response

