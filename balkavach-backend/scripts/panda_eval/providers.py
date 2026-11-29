"""Optional evaluation-only provider adapters. No calls happen at import time."""

from __future__ import annotations

from dataclasses import dataclass
import json
import os
from pathlib import Path
import socket
import time
from typing import Any
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

DEFAULT_MODELS_CONFIG = Path(__file__).with_name("models.json")
_ENDPOINTS = {
	"openai": "https://api.openai.com/v1/responses",
	"anthropic": "https://api.anthropic.com/v1/messages",
}
_KEY_ENV = {
	"openai": "PANDA_EVAL_OPENAI_API_KEY",
	"anthropic": "PANDA_EVAL_ANTHROPIC_API_KEY",
}
_RETRYABLE_STATUS = {429, 500, 502, 503, 504}


@dataclass(frozen=True)
class ModelSpec:
	provider: str
	model: str
	input_usd_per_million: float
	output_usd_per_million: float
	source: str
	status: str

	@property
	def key(self) -> str:
		return f"{self.provider}:{self.model}"

	@property
	def key_env(self) -> str:
		return _KEY_ENV[self.provider]

@dataclass(frozen=True)
class ModelResponse:
	text: str
	input_tokens: int | None
	output_tokens: int | None


class ProviderError(RuntimeError):
	"""Sanitized provider failure; request/response bodies are deliberately omitted."""


def load_model_specs(path: str | Path | None = None) -> tuple[ModelSpec, ...]:
	config_path = Path(path) if path else DEFAULT_MODELS_CONFIG
	try:
		payload = json.loads(config_path.read_text(encoding="utf-8"))
	except (OSError, json.JSONDecodeError) as error:
		raise ValueError(f"Could not read model registry: {config_path}") from error
	models = payload.get("models")
	if not isinstance(models, list) or not models:
		raise ValueError("Model registry must contain a non-empty 'models' list")
	result = []
	seen = set()
	for item in models:
		if not isinstance(item, dict):
			raise ValueError("Each model registry entry must be an object")
		provider, model = item.get("provider"), item.get("model")
		if provider not in _ENDPOINTS or not isinstance(model, str) or not model.strip():
			raise ValueError("Each model must name a supported provider and non-empty model ID")
		key = (provider, model)
		if key in seen:
			raise ValueError(f"Duplicate model registry entry: {provider}:{model}")
		seen.add(key)
		input_rate = item.get("input_usd_per_million")
		output_rate = item.get("output_usd_per_million")
		if not all(isinstance(rate, (int, float)) and rate >= 0 for rate in (input_rate, output_rate)):
			raise ValueError(f"Missing or invalid rates for {provider}:{model}")
		result.append(
			ModelSpec(
				provider=provider,
				model=model,
				input_usd_per_million=float(input_rate),
				output_usd_per_million=float(output_rate),
				source=str(item.get("source", "")),
				status=str(item.get("status", "unverified")),
			)
		)
	return tuple(result)


def estimate_cost(spec: ModelSpec, input_tokens: int | None, output_tokens: int | None) -> float | None:
	if input_tokens is None or output_tokens is None:
		return None
	return (
		input_tokens * spec.input_usd_per_million
		+ output_tokens * spec.output_usd_per_million
	) / 1_000_000


def _extract_text(provider: str, payload: dict[str, Any]) -> str:
	if provider == "openai":
		text = payload.get("output_text")
		if isinstance(text, str):
			return text.strip()
		chunks = []
		for item in payload.get("output", []):
			for content in item.get("content", []):
				if content.get("type") == "output_text" and isinstance(content.get("text"), str):
					chunks.append(content["text"])
		return "".join(chunks).strip()
	chunks = [
		part.get("text", "")
		for part in payload.get("content", [])
		if part.get("type") == "text" and isinstance(part.get("text"), str)
	]
	return "".join(chunks).strip()


def _request_body(spec: ModelSpec, system_prompt: str, messages: list[dict[str, str]]) -> dict[str, Any]:
	if spec.provider == "openai":
		return {
			"model": spec.model,
			"instructions": system_prompt,
			"input": messages,
			"max_output_tokens": 180,
			"store": False,
		}
	return {
		"model": spec.model,
		"system": system_prompt,
		"messages": messages,
		"max_tokens": 180,
		"stream": False,
	}


def generate(
	spec: ModelSpec,
	system_prompt: str,
	messages: list[dict[str, str]],
	*,
	external_enabled: bool,
	synthetic_only: bool,
	timeout_seconds: float = 15.0,
	retries: int = 2,
) -> ModelResponse:
	"""Call a provider only after explicit runner consent and synthetic-only validation."""
	if not external_enabled or not synthetic_only:
		raise ProviderError("External calls require explicit opt-in and synthetic-only data")
	key = os.environ.get(spec.key_env)
	if not key:
		raise ProviderError(f"Missing evaluation credential: {spec.key_env}")
	body = json.dumps(_request_body(spec, system_prompt, messages)).encode("utf-8")
	headers = {"Content-Type": "application/json"}
	if spec.provider == "openai":
		headers["Authorization"] = f"Bearer {key}"
	else:
		headers.update({"x-api-key": key, "anthropic-version": "2026-10-21"})
	request = Request(_ENDPOINTS[spec.provider], data=body, headers=headers, method="POST")
	for attempt in range(retries + 1):
		try:
			with urlopen(request, timeout=timeout_seconds) as response:
				payload = json.loads(response.read().decode("utf-8"))
			usage = payload.get("usage", {})
			text = _extract_text(spec.provider, payload)
			if not text:
				raise ProviderError(f"{spec.provider} returned no text")
			return ModelResponse(
				text=text,
				input_tokens=usage.get("input_tokens", usage.get("prompt_tokens")),
				output_tokens=usage.get("output_tokens", usage.get("completion_tokens")),
			)
		except HTTPError as error:
			if error.code not in _RETRYABLE_STATUS or attempt >= retries:
				raise ProviderError(f"{spec.provider} HTTP {error.code}") from None
		except (URLError, TimeoutError, socket.timeout) as error:
			if attempt >= retries:
				raise ProviderError(f"{spec.provider} transport failure: {type(error).__name__}") from None
		except (json.JSONDecodeError, UnicodeDecodeError) as error:
			if attempt >= retries:
				raise ProviderError(f"{spec.provider} invalid JSON response: {type(error).__name__}") from None
		time.sleep(min(0.25 * (2**attempt), 1.0))
	raise ProviderError(f"{spec.provider} retries exhausted")