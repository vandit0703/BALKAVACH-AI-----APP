"""Focused tests for RedisRateLimiter recovery, concurrency, and test isolation."""

from concurrent.futures import ThreadPoolExecutor
from unittest.mock import patch

import pytest
import redis.exceptions
from fastapi import HTTPException

from app.core import rate_limit
from app.core.rate_limit import FixedWindowLimiter, RedisRateLimiter


class _FakeScript:
	def __init__(self, handler):
		self._handler = handler

	def __call__(self, *, keys, args):
		return self._handler(keys=keys, args=args)


class _FakeRedisClient:
	def __init__(self, script_factory):
		self._script_factory = script_factory
		self.closed = False
		self.ping_calls = 0
		self.register_calls = 0

	def ping(self):
		self.ping_calls += 1
		return True

	def register_script(self, _source):
		self.register_calls += 1
		return _FakeScript(self._script_factory(self))

	def close(self):
		self.closed = True


def test_recovers_from_noscript_error_by_reregistering_script():
	limiter = RedisRateLimiter("test-noscript")
	calls = 0

	def _factory(client):
		def _run(*, keys, args):
			nonlocal calls
			calls += 1
			if calls == 1:
				raise redis.exceptions.NoScriptError("No matching script. Please use EVAL.")
			return 0

		return _run

	client = _FakeRedisClient(_factory)
	with patch.object(limiter, "_redis", return_value=client):
		assert limiter.check("user@example.com", limit=5, window_seconds=60) is None

	assert calls == 2
	assert client.register_calls == 2
	assert client.closed is False


def test_recovers_from_connection_loss_by_reconnecting_and_reregistering(monkeypatch):
	limiter = RedisRateLimiter("test-conn-loss")
	monkeypatch.setattr(rate_limit.settings, "redis_url", "redis://fake.invalid:6379/0")
	clients: list[_FakeRedisClient] = []

	def _from_url(*args, **kwargs):
		idx = len(clients)

		def _factory(_client):
			def _run(*, keys, args):
				if idx == 0:
					raise redis.exceptions.ConnectionError("connection reset by peer")
				return 0

			return _run

		c = _FakeRedisClient(_factory)
		clients.append(c)
		return c

	with patch("redis.Redis.from_url", side_effect=_from_url):
		assert limiter.check("user@example.com", limit=5, window_seconds=60) is None

	assert len(clients) == 2
	assert clients[0].closed is True
	assert clients[1].closed is False
	assert clients[1].register_calls == 1


def test_persistent_redis_failure_fails_closed_after_bounded_retries(monkeypatch):
	limiter = RedisRateLimiter("test-persistent-fail")
	monkeypatch.setattr(rate_limit.settings, "redis_url", "redis://fake.invalid:6379/0")
	attempts = 0

	def _from_url(*args, **kwargs):
		def _factory(_client):
			def _run(*, keys, args):
				nonlocal attempts
				attempts += 1
				raise redis.exceptions.ConnectionError("redis down")

			return _run

		return _FakeRedisClient(_factory)

	with patch("redis.Redis.from_url", side_effect=_from_url):
		with pytest.raises(HTTPException) as exc:
			limiter.check("user@example.com", limit=5, window_seconds=60)

	assert exc.value.status_code == 503
	assert attempts == RedisRateLimiter._MAX_ATTEMPTS == 2


def test_persistent_noscript_error_fails_closed_after_bounded_retries():
	limiter = RedisRateLimiter("test-noscript-persistent")
	attempts = 0

	def _factory(_client):
		def _run(*, keys, args):
			nonlocal attempts
			attempts += 1
			raise redis.exceptions.NoScriptError("still missing")

		return _run

	client = _FakeRedisClient(_factory)
	with patch.object(limiter, "_redis", return_value=client):
		with pytest.raises(HTTPException) as exc:
			limiter.check("user@example.com", limit=5, window_seconds=60)

	assert exc.value.status_code == 503
	assert attempts == RedisRateLimiter._MAX_ATTEMPTS == 2


def test_concurrent_requests_recover_safely_without_corrupting_state():
	limiter = RedisRateLimiter("test-concurrent")
	count = 0
	injected_noscript = False

	def _factory(_client):
		def _run(*, keys, args):
			nonlocal count, injected_noscript
			if not injected_noscript:
				injected_noscript = True
				raise redis.exceptions.NoScriptError("script flushed")
			count += 1
			limit = int(args[1])
			return 60 if count > limit else 0

		return _run

	client = _FakeRedisClient(_factory)
	with patch.object(limiter, "_redis", return_value=client):
		with ThreadPoolExecutor(max_workers=8) as pool:
			results = list(
				pool.map(
					lambda _: limiter.check("shared-key", limit=5, window_seconds=60),
					range(8),
				)
			)

	allowed = [r for r in results if r is None]
	blocked = [r for r in results if r is not None]
	assert len(allowed) == 5
	assert len(blocked) == 3


def test_real_fakeredis_recovers_after_script_flush():
	if not rate_limit.settings.redis_url:
		pytest.skip("REDIS_URL not configured in this environment")
	limiter = RedisRateLimiter("test-real-fakeredis")
	assert limiter.check("alpha", limit=2, window_seconds=60) is None
	client = limiter._redis()
	client.script_flush()
	# Cached SHA is gone in Redis; limiter must re-register and keep counting.
	assert limiter.check("alpha", limit=2, window_seconds=60) is None
	retry_after = limiter.check("alpha", limit=2, window_seconds=60)
	assert retry_after is not None and retry_after >= 1


def test_api_fixture_isolates_all_auth_and_account_limiters(api):
	import app.api.v1.auth as auth_api

	for name in (
		"registration_limiter",
		"login_limiter",
		"password_reset_limiter",
		"verification_resend_limiter",
		"otp_verify_limiter",
		"login_code_request_limiter",
		"parent_pin_limiter",
		"parent_mode_limiter",
		"password_change_limiter",
	):
		assert isinstance(getattr(rate_limit, name), FixedWindowLimiter), name
		if hasattr(auth_api, name):
			assert isinstance(getattr(auth_api, name), FixedWindowLimiter), name
