from uuid import UUID

from fastapi import APIRouter, Depends, Query, Response, status
from sqlalchemy.orm import Session

from app.core.dependencies import get_current_user, require_parent
from app.db.session import get_db
from app.schemas.notification import (
	ChildActivityItem,
	DeviceRegistration,
	DeviceUnregistration,
	MarkAllReadPublic,
	NotificationPublic,
	UnreadCountPublic,
)
from app.services.device_service import register_device, unregister_device
from app.services.notification_service import (
	get_notification,
	list_family_child_activities,
	list_notifications,
	mark_all_notifications_read,
	mark_notification_read,
	unread_count,
)

router = APIRouter(prefix="/notifications", tags=["notifications"])


@router.get("", response_model=list[NotificationPublic])
def get_notifications(
	limit: int = Query(default=50, ge=1, le=100),
	offset: int = Query(default=0, ge=0),
	unread_only: bool = Query(default=False),
	child_id: UUID | None = Query(default=None),
	category: str | None = Query(default=None),
	user=Depends(get_current_user),
	session: Session = Depends(get_db),
) -> list[NotificationPublic]:
	return [
		NotificationPublic.model_validate(item)
		for item in list_notifications(
			session,
			user.id,
			limit,
			offset,
			unread_only=unread_only,
			child_id=child_id,
			category=category,
		)
	]


@router.get("/unread-count", response_model=UnreadCountPublic)
def get_unread_count(
	child_id: UUID | None = Query(default=None),
	user=Depends(get_current_user),
	session: Session = Depends(get_db),
) -> UnreadCountPublic:
	return UnreadCountPublic(unread_count=unread_count(session, user.id, child_id=child_id))


@router.post("/read-all", response_model=MarkAllReadPublic)
def mark_all_read(
	child_id: UUID | None = Query(default=None),
	category: str | None = Query(default=None),
	user=Depends(get_current_user),
	session: Session = Depends(get_db),
) -> MarkAllReadPublic:
	return MarkAllReadPublic(
		marked_read=mark_all_notifications_read(session, user.id, child_id=child_id, category=category)
	)


@router.get("/families/{family_id}/activities", response_model=list[ChildActivityItem])
def get_family_child_activities(
	family_id: UUID,
	child_id: UUID | None = Query(default=None),
	category: str | None = Query(default=None),
	limit: int = Query(default=50, ge=1, le=100),
	offset: int = Query(default=0, ge=0),
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> list[ChildActivityItem]:
	return [
		ChildActivityItem(**item)
		for item in list_family_child_activities(
			session,
			family_id,
			parent.id,
			child_id=child_id,
			category=category,
			limit=limit,
			offset=offset,
		)
	]


@router.get("/{notification_id}", response_model=NotificationPublic)
def get_one(
	notification_id: UUID,
	user=Depends(get_current_user),
	session: Session = Depends(get_db),
) -> NotificationPublic:
	"""Used when a push is opened: the app looks up what it points at (the push itself carries no content)."""
	return NotificationPublic.model_validate(get_notification(session, user.id, notification_id))


@router.post("/{notification_id}/read", response_model=NotificationPublic)
def mark_read(
	notification_id: UUID,
	user=Depends(get_current_user),
	session: Session = Depends(get_db),
) -> NotificationPublic:
	notification = mark_notification_read(session, user.id, notification_id)
	return NotificationPublic.model_validate(notification)


@router.put("/devices", status_code=status.HTTP_204_NO_CONTENT)
def put_device(
	request: DeviceRegistration,
	user=Depends(get_current_user),
	session: Session = Depends(get_db),
) -> Response:
	"""Register or refresh this device's push token for the signed-in user."""
	register_device(session, user.id, request.token, request.platform, request.app_version)
	return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/devices/unregister", status_code=status.HTTP_204_NO_CONTENT)
def delete_device(
	request: DeviceUnregistration,
	user=Depends(get_current_user),
	session: Session = Depends(get_db),
) -> Response:
	unregister_device(session, user.id, request.token)
	return Response(status_code=status.HTTP_204_NO_CONTENT)
