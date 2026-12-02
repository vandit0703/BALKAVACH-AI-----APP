"""Feed permission: a child asks once; a parent enables the video and Shorts feeds.

Child routes take no child id (the token decides whose permission it is), and
there is no child route that can change a permission. Parent routes are scoped by
family and child and return 404 for anyone outside that family.
"""

from uuid import UUID

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.core.dependencies import require_child, require_parent
from app.db.session import get_db
from app.schemas.feed_permission import (
	FeedPermissionDecision,
	FeedPermissionPendingItem,
	FeedPermissionPublic,
	FeedPermissionUpdate,
)
from app.services import feed_permission_service as feed_permission

router = APIRouter(prefix="/feed-permission", tags=["feed permission"])


@router.get("/me", response_model=FeedPermissionPublic)
def my_feed_permission(child=Depends(require_child), session: Session = Depends(get_db)) -> FeedPermissionPublic:
	return FeedPermissionPublic(**feed_permission.child_state(session, child.id))


@router.post("/me/request", response_model=FeedPermissionPublic)
def request_feed_permission(child=Depends(require_child), session: Session = Depends(get_db)) -> FeedPermissionPublic:
	return FeedPermissionPublic(**feed_permission.request_access(session, child))


@router.get("/families/{family_id}/pending", response_model=list[FeedPermissionPendingItem])
def list_pending_feed_permissions(
	family_id: UUID,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> list[FeedPermissionPendingItem]:
	return [
		FeedPermissionPendingItem(**item)
		for item in feed_permission.list_pending(session, family_id, parent.id)
	]


@router.get("/families/{family_id}/children/{child_id}", response_model=FeedPermissionPublic)
def child_feed_permission(
	family_id: UUID,
	child_id: UUID,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> FeedPermissionPublic:
	return FeedPermissionPublic(**feed_permission.parent_state(session, family_id, child_id, parent.id))


@router.put("/families/{family_id}/children/{child_id}", response_model=FeedPermissionPublic)
def set_child_feed_permission(
	family_id: UUID,
	child_id: UUID,
	request: FeedPermissionUpdate,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> FeedPermissionPublic:
	return FeedPermissionPublic(**feed_permission.set_access(
		session,
		family_id,
		child_id,
		parent.id,
		videos_enabled=request.videos_enabled,
		shorts_enabled=request.shorts_enabled,
	))


@router.post("/families/{family_id}/children/{child_id}/decision", response_model=FeedPermissionPublic)
def decide_child_feed_permission(
	family_id: UUID,
	child_id: UUID,
	request: FeedPermissionDecision,
	parent=Depends(require_parent),
	session: Session = Depends(get_db),
) -> FeedPermissionPublic:
	return FeedPermissionPublic(**feed_permission.decide(session, family_id, child_id, parent.id, request.action))
