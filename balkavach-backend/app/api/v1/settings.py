from datetime import datetime, timezone
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.core.dependencies import get_current_user, require_parent
from app.db.base import get_model
from app.db.session import get_db
from app.schemas.notification import NotificationPreferencesPublic, NotificationPreferencesUpdate
from app.schemas.companion import (
	PandaChatAccessDecision,
	PandaChatAccessPublic,
	PandaVoiceConsentPublic,
	PandaVoiceConsentUpdate,
)
from app.services import notification_preferences_service as notification_preferences
from app.services import panda_chat_access_service as panda_chat_access
from app.services import panda_voice_consent_service as panda_voice
from app.schemas.settings import (
	ConsentCreate,
	ConsentPublic,
	FamilySettingsPublic,
	FamilySettingsUpdate,
	UserSettingsPublic,
	UserSettingsUpdate,
)
from app.utils import utc_naive

router = APIRouter(prefix="/settings", tags=["settings"])


@router.get("/me", response_model=UserSettingsPublic)
def get_user_settings(user=Depends(get_current_user), session: Session = Depends(get_db)) -> UserSettingsPublic:
	UserSetting = get_model("UserSetting")
	setting = session.query(UserSetting).filter(UserSetting.user_id == user.id).one_or_none()
	if setting:
		return UserSettingsPublic.model_validate(setting)
	return UserSettingsPublic(
		user_id=user.id,
		language_code=user.preferred_language,
		push_enabled=True,
		email_notifications_enabled=True,
		updated_at=None,
	)


@router.patch("/me", response_model=UserSettingsPublic)
def update_user_settings(
	request: UserSettingsUpdate,
	user=Depends(get_current_user),
	session: Session = Depends(get_db),
) -> UserSettingsPublic:
	UserSetting = get_model("UserSetting")
	values = request.model_dump(exclude_unset=True)
	if any(value is None for value in values.values()):
		raise HTTPException(status_code=422, detail="Settings values cannot be null")
	current = session.query(UserSetting).filter(UserSetting.user_id == user.id).one_or_none()
	if current is None:
		current = UserSetting(
			user_id=user.id,
			language_code=values.get("language_code", user.preferred_language),
			push_enabled=values.get("push_enabled", True),
			email_notifications_enabled=values.get("email_notifications_enabled", True),
			updated_at=utc_naive(datetime.now(timezone.utc)),
		)
		session.add(current)
	else:
		for field, value in values.items():
			setattr(current, field, value)
		current.updated_at = utc_naive(datetime.now(timezone.utc))
	if "language_code" in values:
		user.preferred_language = values["language_code"]
	session.commit()
	session.refresh(current)
	return UserSettingsPublic.model_validate(current)


def _require_family(session: Session, family_id: UUID, parent_id: UUID) -> None:
	FamilyMember = get_model("FamilyMember")
	if not session.query(FamilyMember.id).filter(
		FamilyMember.family_id == family_id,
		FamilyMember.user_id == parent_id,
		FamilyMember.is_active.is_(True),
	).first():
		raise HTTPException(status_code=404, detail="Family not found")


@router.get("/families/{family_id}", response_model=FamilySettingsPublic)
def get_family_settings(
	family_id: UUID,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> FamilySettingsPublic:
	_require_family(session, family_id, parent.id)
	FamilySetting = get_model("FamilySetting")
	setting = session.query(FamilySetting).filter(FamilySetting.family_id == family_id).one_or_none()
	if setting:
		return FamilySettingsPublic.model_validate(setting)
	return FamilySettingsPublic(
		family_id=family_id,
		default_language="en",
		mission_settings={},
		reward_settings={},
		video_settings={"enabled": True, "default_daily_limit_seconds": 0},
		updated_at=None,
	)


@router.patch("/families/{family_id}", response_model=FamilySettingsPublic)
def update_family_settings(
	family_id: UUID,
	request: FamilySettingsUpdate,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> FamilySettingsPublic:
	_require_family(session, family_id, parent.id)
	FamilySetting = get_model("FamilySetting")
	values = request.model_dump(exclude_unset=True)
	if any(value is None for value in values.values()):
		raise HTTPException(status_code=422, detail="Settings values cannot be null")
	Family = get_model("Family")
	if not session.query(Family.id).filter(Family.id == family_id).with_for_update().first():
		raise HTTPException(status_code=404, detail="Family not found")
	setting = session.query(FamilySetting).filter(FamilySetting.family_id == family_id).with_for_update().one_or_none()
	if "mission_settings" in values:
		# Notification preferences are owned by their own endpoint: a client that
		# sends back an old copy of mission_settings must not undo a newer change.
		incoming = dict(values["mission_settings"])
		incoming.pop(notification_preferences.PREFERENCES_KEY, None)
		existing = (setting.mission_settings or {}) if setting is not None else {}
		if notification_preferences.PREFERENCES_KEY in existing:
			incoming[notification_preferences.PREFERENCES_KEY] = existing[notification_preferences.PREFERENCES_KEY]
		values["mission_settings"] = incoming
	if setting is None:
		setting = FamilySetting(
			family_id=family_id,
			default_language=values.get("default_language", "en"),
			mission_settings=values.get("mission_settings", {}),
			reward_settings=values.get("reward_settings", {}),
			video_settings=values.get("video_settings", {"enabled": True, "default_daily_limit_seconds": 0}),
			updated_at=utc_naive(datetime.now(timezone.utc)),
		)
		session.add(setting)
	else:
		for field, value in values.items():
			setattr(setting, field, value)
		setting.updated_at = utc_naive(datetime.now(timezone.utc))
	session.commit()
	session.refresh(setting)
	return FamilySettingsPublic.model_validate(setting)


@router.get("/families/{family_id}/notification-preferences", response_model=NotificationPreferencesPublic)
def get_notification_preferences(
	family_id: UUID,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> NotificationPreferencesPublic:
	"""Which pushes this family receives, and its quiet hours (parent only)."""
	notification_preferences.require_parent_of_family(session, family_id, parent.id)
	return NotificationPreferencesPublic.model_validate(notification_preferences.describe(session, family_id))


@router.patch("/families/{family_id}/notification-preferences", response_model=NotificationPreferencesPublic)
def update_notification_preferences(
	family_id: UUID,
	request: NotificationPreferencesUpdate,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> NotificationPreferencesPublic:
	"""Partial update. Safety notifications cannot be turned off. Applies to pushes; in-app notifications are kept."""
	notification_preferences.require_parent_of_family(session, family_id, parent.id)
	values = request.model_dump(exclude_unset=True)
	if any(value is None for value in values.values()):
		raise HTTPException(status_code=422, detail="Preference values cannot be null")
	quiet = values.get("quiet_hours") or {}
	if any(value is None for value in quiet.values()):
		raise HTTPException(status_code=422, detail="Quiet-hour values cannot be null")
	result = notification_preferences.update(
		session,
		family_id,
		parent.id,
		categories=values.get("categories"),
		quiet_hours=quiet,
	)
	return NotificationPreferencesPublic.model_validate(result)


@router.post("/families/{family_id}/consents", response_model=ConsentPublic, status_code=201)
def create_consent(
	family_id: UUID,
	request: ConsentCreate,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> ConsentPublic:
	_require_family(session, family_id, parent.id)
	if request.child_id:
		ChildProfile = get_model("ChildProfile")
		if not session.query(ChildProfile.id).filter(
			ChildProfile.id == request.child_id,
			ChildProfile.family_id == family_id,
		).first():
			raise HTTPException(status_code=404, detail="Child profile not found")
	ConsentRecord = get_model("ConsentRecord")
	now = utc_naive(datetime.now(timezone.utc))
	consent = ConsentRecord(
		family_id=family_id,
		child_id=request.child_id,
		parent_user_id=parent.id,
		consent_type=request.consent_type,
		document_version=request.document_version,
		accepted=request.accepted,
		accepted_at=now if request.accepted else None,
		revoked_at=None,
		created_at=now,
	)
	session.add(consent)
	session.commit()
	session.refresh(consent)
	return ConsentPublic.model_validate(consent)


@router.get("/families/{family_id}/consents", response_model=list[ConsentPublic])
def list_consents(
	family_id: UUID,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> list[ConsentPublic]:
	_require_family(session, family_id, parent.id)
	ConsentRecord = get_model("ConsentRecord")
	rows = session.query(ConsentRecord).filter(ConsentRecord.family_id == family_id).order_by(
		ConsentRecord.created_at.desc()
	).all()
	return [ConsentPublic.model_validate(item) for item in rows]


@router.get("/families/{family_id}/consent-status")
def get_family_consent_status(
	family_id: UUID,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> dict:
	"""Compare family's active accepted consents against server-configured document versions."""
	from app.services import app_settings_service

	_require_family(session, family_id, parent.id)
	values, _ = app_settings_service.read_all(session)
	required: dict[str, str] = dict(values.get("consent_versions") or {})
	ConsentRecord = get_model("ConsentRecord")
	rows = (
		session.query(ConsentRecord)
		.filter(
			ConsentRecord.family_id == family_id,
			ConsentRecord.accepted.is_(True),
			ConsentRecord.revoked_at.is_(None),
		)
		.order_by(ConsentRecord.created_at.desc())
		.all()
	)
	accepted: dict[str, str] = {}
	for row in rows:
		if row.consent_type not in accepted:
			accepted[row.consent_type] = row.document_version
	missing = [
		ctype
		for ctype, ver in required.items()
		if accepted.get(ctype) != ver
	]
	return {
		"required_versions": required,
		"accepted_versions": accepted,
		"missing_or_outdated": missing,
		"reconsent_required": bool(missing),
		"is_draft": any(str(v).endswith("-draft") for v in required.values()),
	}


@router.post("/consents/{consent_id}/revoke", response_model=ConsentPublic)
def revoke_consent(
	consent_id: UUID,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> ConsentPublic:
	ConsentRecord = get_model("ConsentRecord")
	consent = session.query(ConsentRecord).filter(
		ConsentRecord.id == consent_id,
		ConsentRecord.parent_user_id == parent.id,
	).with_for_update().one_or_none()
	if consent is None:
		raise HTTPException(status_code=404, detail="Consent record not found")
	if consent.accepted and consent.revoked_at is None:
		consent.revoked_at = utc_naive(datetime.now(timezone.utc))
		session.commit()
		session.refresh(consent)
	return ConsentPublic.model_validate(consent)


@router.get(
	"/families/{family_id}/children/{child_id}/panda-voice-consent",
	response_model=PandaVoiceConsentPublic,
)
def get_panda_voice_consent(
	family_id: UUID,
	child_id: UUID,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> PandaVoiceConsentPublic:
	"""Whether this child may use Talk to Panda's microphone (parent only)."""
	child = panda_voice.require_family_child(session, family_id, child_id, parent.id)
	return PandaVoiceConsentPublic.model_validate(panda_voice.describe(session, child.id))


@router.put(
	"/families/{family_id}/children/{child_id}/panda-voice-consent",
	response_model=PandaVoiceConsentPublic,
)
def set_panda_voice_consent(
	family_id: UUID,
	child_id: UUID,
	request: PandaVoiceConsentUpdate,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> PandaVoiceConsentPublic:
	"""Grant (with the consent-text version shown) or withdraw microphone consent.

	Any parent in the family may withdraw it. Withdrawal takes effect on the
	child's next voice turn even if the app has not refreshed yet."""
	child = panda_voice.require_family_child(session, family_id, child_id, parent.id)
	if request.granted:
		if request.document_version is None:
			raise HTTPException(status_code=422, detail="document_version is required to grant consent")
		result = panda_voice.grant(session, child, parent.id, request.document_version)
	else:
		result = panda_voice.revoke(session, child)
	return PandaVoiceConsentPublic.model_validate(result)


@router.get(
	"/families/{family_id}/panda-chat-access",
	response_model=list[PandaChatAccessPublic],
)
def get_panda_chat_access(
	family_id: UUID,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> list[PandaChatAccessPublic]:
	"""List each active child's Panda text-chat access for a family parent."""
	return [
		PandaChatAccessPublic.model_validate(row)
		for row in panda_chat_access.family_statuses(session, family_id, parent.id)
	]


@router.put(
	"/families/{family_id}/children/{child_id}/panda-chat-access",
	response_model=PandaChatAccessPublic,
)
def decide_panda_chat_access(
	family_id: UUID,
	child_id: UUID,
	request: PandaChatAccessDecision,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> PandaChatAccessPublic:
	"""Approve, reject or revoke Panda text-chat access for this child only."""
	result = panda_chat_access.decide_access(
		session, family_id, child_id, parent.id, request.action
	)
	return PandaChatAccessPublic.model_validate(result)

