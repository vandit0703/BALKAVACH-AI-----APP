"""Tests for security headers, API docs gating, and production config validation."""

from __future__ import annotations

import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings, validate_production_config
from app.main import app


def test_security_headers_on_health_endpoint():
	client = TestClient(app)
	res = client.get("/health")
	assert res.status_code == 200
	assert res.headers.get("X-Content-Type-Options") == "nosniff"
	assert res.headers.get("X-Frame-Options") == "DENY"
	assert res.headers.get("Referrer-Policy") == "strict-origin-when-cross-origin"
	assert res.headers.get("Permissions-Policy") == "camera=(), microphone=(), geolocation=()"
	assert "default-src 'none'" in (res.headers.get("Content-Security-Policy") or "")


def test_api_docs_disabled_by_default():
	client = TestClient(app)
	assert client.get("/docs").status_code == 404
	assert client.get("/redoc").status_code == 404
	assert client.get("/openapi.json").status_code == 404


def test_production_config_validation_rejects_unsafe_settings():
	bad = Settings(
		environment="production",
		debug=True,
		jwt_secret_key="short",
		child_credentials_encryption_key=None,
		cors_origins=["*"],
		storage_provider="local",
	)
	with pytest.raises(RuntimeError) as exc:
		validate_production_config(bad)
	msg = str(exc.value)
	assert "JWT_SECRET_KEY" in msg
	assert "CHILD_CREDENTIALS_ENCRYPTION_KEY" in msg
	assert "DEBUG" in msg
	assert "CORS_ORIGINS" in msg
	assert "STORAGE_PROVIDER" in msg


def test_production_config_validation_accepts_valid_settings():
	good = Settings(
		environment="production",
		debug=False,
		jwt_secret_key="x" * 32,
		child_credentials_encryption_key="y" * 32,
		cors_origins=["https://admin.balkavach.tech"],
		storage_provider="s3",
	)
	validate_production_config(good)
