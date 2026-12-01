from uuid import UUID

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.core.dependencies import require_child, require_parent
from app.db.session import get_db
from app.schemas.video_request import (
    ChildVideoRequestCreate,
    ChildVideoRequestDecision,
    ChildVideoRequestPublic,
)
from app.services import child_video_request_service as video_requests

router = APIRouter(prefix="/video-requests", tags=["video requests"])


@router.get("/me", response_model=list[ChildVideoRequestPublic])
def list_my_video_requests(
    child=Depends(require_child),
    session: Session = Depends(get_db),
) -> list[ChildVideoRequestPublic]:
    return [ChildVideoRequestPublic(**row) for row in video_requests.child_requests(session, child.id)]


@router.post("/me", response_model=ChildVideoRequestPublic)
def request_video_permission(
    request: ChildVideoRequestCreate,
    child=Depends(require_child),
    session: Session = Depends(get_db),
) -> ChildVideoRequestPublic:
    row = video_requests.request_video(session, child, request.youtube_video_id)
    return ChildVideoRequestPublic(**row)


@router.get("/families/{family_id}/children/{child_id}", response_model=list[ChildVideoRequestPublic])
def list_child_video_requests(
    family_id: UUID,
    child_id: UUID,
    parent=Depends(require_parent),
    session: Session = Depends(get_db),
) -> list[ChildVideoRequestPublic]:
    return [
        ChildVideoRequestPublic(**row)
        for row in video_requests.parent_requests(session, family_id, child_id, parent.id)
    ]


@router.post(
    "/families/{family_id}/children/{child_id}/{request_id}/decision",
    response_model=ChildVideoRequestPublic,
)
def decide_child_video_request(
    family_id: UUID,
    child_id: UUID,
    request_id: UUID,
    request: ChildVideoRequestDecision,
    parent=Depends(require_parent),
    session: Session = Depends(get_db),
) -> ChildVideoRequestPublic:
    row = video_requests.decide(
        session, family_id, child_id, request_id, parent.id, request.action
    )
    return ChildVideoRequestPublic(**row)
