import logging.config
import re
from contextlib import asynccontextmanager

from fastapi import Depends, FastAPI, HTTPException
from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session
from starlette.middleware.cors import CORSMiddleware

from app.api.pages import router as pages_router
from app.api.router import api_router
from app.core.config import settings, validate_production_config
from app.core.exceptions import register_exception_handlers
from app.core.security_headers import SecurityHeadersMiddleware
from app.db.session import get_db

logging.config.dictConfig(
	{
		"version": 1,
		"disable_existing_loggers": False,
		"formatters": {"default": {"format": "%(asctime)s %(levelname)s %(name)s %(message)s"}},
		"handlers": {"console": {"class": "logging.StreamHandler", "formatter": "default"}},
		"root": {"level": settings.log_level.upper(), "handlers": ["console"]},
	}
)


class RedactTokenFilter(logging.Filter):
	"""Emailed reset links carry their single-use token in the URL, which uvicorn's access log would keep."""

	_TOKEN = re.compile(r"([?&]token=)[^&\s]*")

	def filter(self, record: logging.LogRecord) -> bool:
		if isinstance(record.args, tuple):
			record.args = tuple(
				self._TOKEN.sub(r"\1<redacted>", arg) if isinstance(arg, str) else arg for arg in record.args
			)
		return True


logging.getLogger("uvicorn.access").addFilter(RedactTokenFilter())


@asynccontextmanager
async def lifespan(app: FastAPI):
	validate_production_config(settings)
	yield


_is_prod = settings.environment.lower() in {"production", "prod"}
_docs_enabled = settings.api_docs_enabled and not _is_prod
app = FastAPI(
	title=settings.app_name,
	debug=False if _is_prod else settings.debug,
	docs_url="/docs" if _docs_enabled else None,
	redoc_url="/redoc" if _docs_enabled else None,
	openapi_url="/openapi.json" if _docs_enabled else None,
	lifespan=lifespan,
)
app.add_middleware(SecurityHeadersMiddleware)
app.add_middleware(
	CORSMiddleware,
	allow_origins=settings.cors_origins,
	allow_credentials=bool(settings.cors_origins),
	allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE"],
	allow_headers=["Authorization", "Content-Type", "Idempotency-Key"],
)
register_exception_handlers(app)
app.include_router(api_router, prefix="/api/v1")
app.include_router(pages_router)


@app.get("/health", tags=["health"])
def health() -> dict[str, str]:
	return {"status": "ok"}


@app.get("/ready", tags=["health"])
def readiness(session: Session = Depends(get_db)) -> dict[str, str]:
	try:
		session.execute(text("SELECT 1"))
	except SQLAlchemyError as error:
		raise HTTPException(status_code=503, detail="Database is unavailable") from error
	return {"status": "ready"}
