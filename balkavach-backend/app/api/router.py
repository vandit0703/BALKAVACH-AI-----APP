from fastapi import APIRouter

from app.api.v1.auth import router as auth_router
from app.api.v1.admin import router as admin_router
from app.api.v1.admin_manage import router as admin_manage_router
from app.api.v1.app_config import router as app_config_router
from app.api.v1.companion import router as companion_router
from app.api.v1.child_video_requests import router as child_video_requests_router
from app.api.v1.feed_permissions import router as feed_permissions_router
from app.api.v1.families import router as families_router
from app.api.v1.learning_gate import router as learning_gate_router
from app.api.v1.educational_content import router as educational_content_router
from app.api.v1.progress import router as progress_router
from app.api.v1.rewards import router as rewards_router
from app.api.v1.notifications import router as notifications_router
from app.api.v1.settings import router as settings_router
from app.api.v1.reviews import router as reviews_router
from app.api.v1.tasks import router as tasks_router
from app.api.v1.uploads import router as uploads_router
from app.api.v1.videos import admin_router as admin_videos_router
from app.api.v1.videos import router as videos_router
from app.api.v1.video_access import router as video_access_router
from app.api.v1.play_tickets import router as play_tickets_router
from app.api.v1.daily_missions import router as daily_missions_router, admin_router as admin_daily_missions_router
from app.api.v1.quizzes import router as quizzes_router, admin_router as admin_quizzes_router

api_router = APIRouter()
api_router.include_router(auth_router)
api_router.include_router(admin_router)
api_router.include_router(admin_manage_router)
api_router.include_router(app_config_router)
api_router.include_router(families_router)
api_router.include_router(educational_content_router)
api_router.include_router(learning_gate_router)
api_router.include_router(tasks_router)
api_router.include_router(reviews_router)
api_router.include_router(progress_router)
api_router.include_router(rewards_router)
api_router.include_router(videos_router)
api_router.include_router(admin_videos_router)
api_router.include_router(video_access_router)
api_router.include_router(play_tickets_router)
api_router.include_router(daily_missions_router)
api_router.include_router(admin_daily_missions_router)
api_router.include_router(notifications_router)
api_router.include_router(uploads_router)
api_router.include_router(settings_router)
api_router.include_router(companion_router)
api_router.include_router(child_video_requests_router)
api_router.include_router(feed_permissions_router)
api_router.include_router(quizzes_router)
api_router.include_router(admin_quizzes_router)
