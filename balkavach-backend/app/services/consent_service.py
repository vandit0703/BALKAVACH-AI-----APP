"""Server-owned parental consent: submission validation and access gates.

The server's ``consent_versions`` setting (``app_settings_service``) is the only source of the versions a
parent may accept. A consent record *counts* for a family when it is the enforced type, accepted, not
revoked, at the currently required version, and given by a parent who is still an active parent member of
that family. See ``docs/release/consent-enforcement-design.md``.

Revocation never deletes data: the gates below only stop new processing until a current consent exists.
"""

from __future__ import annotations

from typing import Any
from uuid import UUID

from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.exceptions import APIError
from app.db.base import get_model

ENFORCED_TYPE = "parent_guardian_terms"

CONSENT_REQUIRED_MESSAGE = (
	"A parent must accept the current Privacy Policy and Terms of Service in the app before this can continue."
)


def enforcement_enabled() -> bool:
	return bool(getattr(settings, "consent_enforcement_enabled", True))


def required_versions(session: Session) -> dict[str, str]:
	from app.services import app_settings_service

	values, _ = app_settings_service.read_all(session)
	return {str(k): str(v) for k, v in dict(values.get("consent_versions") or {}).items()}


def required_version(session: Session, consent_type: str = ENFORCED_TYPE) -> str | None:
	return required_versions(session).get(consent_type)


def validate_submission(
	session: Session,
	*,
	consent_type: str,
	document_version: str,
	accepted: bool,
	child_id: UUID | None,
) -> str:
	"""Reject anything but acceptance of a server-configured document at its current version."""
	versions = required_versions(session)
	if consent_type not in versions:
		raise APIError(
			422,
			"unsupported_consent_type",
			"This consent type is not accepted here",
			details={"supported_types": sorted(versions)},
		)
	current = versions[consent_type]
	if document_version.strip() != current:
		raise APIError(
			422,
			"consent_version_mismatch",
			"This is not the current version of the document. Please reload and accept the current version.",
			details={"consent_type": consent_type, "required_version": current},
		)
	if not accepted:
		raise APIError(422, "consent_not_accepted", "Consent must be accepted; use revoke to withdraw it")
	if child_id is not None:
		raise APIError(422, "consent_child_not_supported", "This consent applies to the whole family")
	return current


def _counting_query(session: Session, family_id: UUID, version: str):
	ConsentRecord = get_model("ConsentRecord")
	FamilyMember = get_model("FamilyMember")
	User = get_model("User")
	return (
		session.query(ConsentRecord.id)
		.join(
			FamilyMember,
			(FamilyMember.user_id == ConsentRecord.parent_user_id) & (FamilyMember.family_id == ConsentRecord.family_id),
		)
		.join(User, User.id == ConsentRecord.parent_user_id)
		.filter(
			ConsentRecord.family_id == family_id,
			ConsentRecord.consent_type == ENFORCED_TYPE,
			ConsentRecord.child_id.is_(None),
			ConsentRecord.accepted.is_(True),
			ConsentRecord.revoked_at.is_(None),
			ConsentRecord.document_version == version,
			FamilyMember.is_active.is_(True),
			User.role == "parent",
			User.is_active.is_(True),
		)
	)


def parent_has_consent(session: Session, family_id: UUID, parent_id: UUID) -> bool:
	version = required_version(session)
	if version is None:
		return False
	ConsentRecord = get_model("ConsentRecord")
	return (
		_counting_query(session, family_id, version).filter(ConsentRecord.parent_user_id == parent_id).first()
		is not None
	)


def family_has_consent(session: Session, family_id: UUID) -> bool:
	version = required_version(session)
	if version is None:
		return False
	return _counting_query(session, family_id, version).first() is not None


def _denied(session: Session, scope: str) -> APIError:
	return APIError(
		403,
		"consent_required",
		CONSENT_REQUIRED_MESSAGE,
		details={"consent_type": ENFORCED_TYPE, "required_version": required_version(session), "scope": scope},
	)


def require_parent_consent(session: Session, family_id: UUID, parent_id: UUID) -> None:
	"""The acting parent personally holds a current consent for this family."""
	if enforcement_enabled() and not parent_has_consent(session, family_id, parent_id):
		raise _denied(session, "parent")


def require_family_consent(session: Session, family_id: UUID) -> None:
	"""Some active parent of this family holds a current consent."""
	if enforcement_enabled() and not family_has_consent(session, family_id):
		raise _denied(session, "family")


def family_id_for_child_user(session: Session, user_id: UUID) -> UUID | None:
	ChildProfile = get_model("ChildProfile")
	row = session.query(ChildProfile.family_id).filter(ChildProfile.user_id == user_id).first()
	return row[0] if row else None


def require_child_user_consent(session: Session, user_id: UUID) -> None:
	"""Gate for a child account: its family must hold a current consent."""
	if not enforcement_enabled():
		return
	family_id = family_id_for_child_user(session, user_id)
	if family_id is None or not family_has_consent(session, family_id):
		raise _denied(session, "family")


def child_user_allowed(session: Session, user_id: UUID) -> bool:
	"""Non-raising form for background work (push delivery)."""
	if not enforcement_enabled():
		return True
	family_id = family_id_for_child_user(session, user_id)
	return family_id is not None and family_has_consent(session, family_id)


def coverage_report(session: Session) -> dict[str, Any]:
	"""Read-only counts: how many families with children would be gated right now (no identifiers)."""
	ChildProfile = get_model("ChildProfile")
	family_ids = [
		row[0]
		for row in session.query(ChildProfile.family_id).filter(ChildProfile.is_active.is_(True)).distinct().all()
	]
	without = sum(1 for fid in family_ids if not family_has_consent(session, fid))
	return {
		"required_version": required_version(session),
		"families_with_children": len(family_ids),
		"families_without_current_consent": without,
		"enforcement_enabled": enforcement_enabled(),
	}
