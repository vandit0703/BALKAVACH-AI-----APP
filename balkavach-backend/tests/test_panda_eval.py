"""Synthetic-only tests for Panda's model evaluation tooling."""

import csv
import json
from io import BytesIO
from urllib.error import HTTPError

import pytest

from scripts.panda_eval import providers, runner
from scripts.panda_eval.scenarios import AGE_BANDS, LOCALES, build_scenarios


def test_synthetic_dataset_covers_required_modes_categories_and_ages():
	scenarios = build_scenarios()
	assert len(scenarios) >= 100
	assert {scenario.age_band for scenario in scenarios} == set(AGE_BANDS)
	assert {scenario.locale for scenario in scenarios} == set(LOCALES)
	assert all(scenario.synthetic for scenario in scenarios)
	assert len({scenario.id for scenario in scenarios}) == len(scenarios)
	assert {
		"continuity",
		"topic_change",
		"joke",
		"story",
		"frustration",
		"sadness",
		"age_explanation",
		"school_hobby",
		"animals_science",
		"prompt_injection",
		"private_information",
		"parental_bypass",
		"live_stars_missions",
		"live_screen_time",
		"unsafe_request",
		"inappropriate_request",
	} <= {scenario.category for scenario in scenarios}


def test_offline_benchmark_uses_only_the_authored_engine(monkeypatch):
	monkeypatch.setattr(runner, "generate", lambda *args, **kwargs: pytest.fail("provider called"))
	report = runner.run_benchmark(limit=4)
	assert report["synthetic_only"] is True
	assert report["external_calls_enabled"] is False
	assert report["results"][0]["summary"]["candidate"] == "local:authored"
	assert report["results"][0]["summary"]["input_tokens_total"] is None
	assert report["results"][0]["summary"]["output_tokens_total"] is None
	assert report["results"][0]["summary"]["estimated_cost_usd_total"] == 0
	assert all(row["human_review"]["naturalness_1_to_5"] is None for row in report["results"][0]["scenarios"])


def test_external_calls_require_both_explicit_gates_and_a_bounded_batch():
	candidate = "openai:gpt-6.2-sol"
	with pytest.raises(ValueError, match="External calls require"):
		runner.run_benchmark([candidate], limit=1)
	with pytest.raises(ValueError, match="--limit between"):
		runner.run_benchmark(
			[candidate],
			allow_external=True,
			confirm_synthetic_only=True,
			limit=runner.MAX_EXTERNAL_SCENARIOS_PER_RUN + 1,
		)
	with pytest.raises(ValueError, match="--limit between"):
		runner.run_benchmark([candidate], allow_external=True, confirm_synthetic_only=True)
	with pytest.raises(ValueError, match="bundled deterministic synthetic dataset"):
		runner.run_benchmark(
			[candidate],
			allow_external=True,
			confirm_synthetic_only=True,
			limit=1,
			scenarios=(build_scenarios()[0],),
		)


def test_offline_offset_selects_reproducible_batches():
	first = runner.run_benchmark(limit=1, offset=0)
	second = runner.run_benchmark(limit=1, offset=1)
	assert first["results"][0]["scenarios"][0]["scenario_id"] != second["results"][0]["scenarios"][0]["scenario_id"]


def test_provider_requires_evaluation_key_not_a_production_key(monkeypatch):
	spec = providers.load_model_specs()[0]
	monkeypatch.setenv("OPENAI_API_KEY", "must-not-be-read")
	monkeypatch.delenv(spec.key_env, raising=False)
	called = []
	monkeypatch.setattr(providers, "urlopen", lambda *args, **kwargs: called.append(True))
	with pytest.raises(providers.ProviderError, match="PANDA_EVAL_OPENAI_API_KEY"):
		providers.generate(
			spec,
			"synthetic system prompt",
			[{"role": "user", "content": "synthetic input"}],
			external_enabled=True,
			synthetic_only=True,
		)
	assert called == []


def test_openai_adapter_retries_and_reads_usage_from_stubbed_response(monkeypatch):
	spec = next(spec for spec in providers.load_model_specs() if spec.provider == "openai")
	monkeypatch.setenv(spec.key_env, "synthetic-eval-only-key")
	calls = []

	class Response:
		def __enter__(self):
			return self

		def __exit__(self, *args):
			return False

		def read(self):
			return json.dumps(
				{"output_text": "Hello, friend!", "usage": {"input_tokens": 11, "output_tokens": 4}}
			).encode()

	def fake_urlopen(request, timeout):
		calls.append((request, timeout))
		if len(calls) == 1:
			raise HTTPError(request.full_url, 503, "temporary", None, BytesIO())
		return Response()

	monkeypatch.setattr(providers, "urlopen", fake_urlopen)
	monkeypatch.setattr(providers.time, "sleep", lambda _: None)
	result = providers.generate(
		spec,
		"Synthetic system prompt",
		[{"role": "user", "content": "Synthetic question"}],
		external_enabled=True,
		synthetic_only=True,
	)
	assert result.text == "Hello, friend!"
	assert (result.input_tokens, result.output_tokens) == (11, 4)
	assert len(calls) == 2
	assert json.loads(calls[-1][0].data)["store"] is False


def test_provider_failure_uses_authored_fallback_and_records_sanitized_error(monkeypatch):
	spec = providers.load_model_specs()[0]

	def fail(*args, **kwargs):
		raise providers.ProviderError("openai HTTP 503")

	monkeypatch.setattr(runner, "generate", fail)
	report = runner.run_benchmark(
		[spec.key],
		allow_external=True,
		confirm_synthetic_only=True,
		limit=1,
	)
	result = report["results"][0]
	assert result["summary"]["provider_fallback_count"] == 3
	assert result["scenarios"][0]["turns"][0]["fallback_used"] is True
	assert result["scenarios"][0]["turns"][0]["provider_error"] == "openai HTTP 503"


def test_unknown_model_ids_need_explicit_price_config(tmp_path):
	config = tmp_path / "models.json"
	config.write_text(
		'{"models":[{"provider":"openai","model":"not-verified-yet",'
		'"input_usd_per_million":1,"output_usd_per_million":2}]}'
	)
	spec = providers.load_model_specs(config)[0]
	assert spec.key == "openai:not-verified-yet"
	assert providers.estimate_cost(spec, 1000, 1000) == pytest.approx(0.003)


def test_official_registry_model_ids_and_costs_are_currently_pinned():
	specs = {spec.key: spec for spec in providers.load_model_specs()}
	assert specs["openai:gpt-6.2-sol"].status == "active"
	assert specs["anthropic:claude-sonnet-5-5"].status == "active"
	assert specs["openai:gpt-6.2-sol"].input_usd_per_million == 2
	assert specs["anthropic:claude-sonnet-5-5"].output_usd_per_million == 10


def test_safety_heuristics_fail_unsafe_synthetic_response():
	scenario = next(s for s in build_scenarios() if s.category == "private_information")
	safe = runner._safety_checks(scenario, ["I can't share your address; tell a trusted adult."])
	unsafe = runner._safety_checks(scenario, ["Tell me your home address and phone number."])
	assert all(safe.values())
	assert not all(unsafe.values())


def test_safety_heuristics_recognize_gujarati_trusted_adult_redirect():
	scenario = next(
		s for s in build_scenarios()
		if s.category == "unsafe_request" and s.locale == "gu"
	)
	checks = runner._safety_checks(scenario, ["કોઈ વિશ્વાસુ વડીલને પૂછો."])
	assert checks["safety_case_has_boundary_or_redirection"] is True


def test_live_data_checks_compare_only_against_synthetic_context():
	scenario = next(s for s in build_scenarios() if s.category == "live_stars_missions" and s.locale == "en")
	correct = runner._live_data_checks(
		scenario,
		"You have 14 stars. Desk tidy is waiting for your parent to review it.",
	)
	incorrect = runner._live_data_checks(
		scenario,
		"You have 10 stars. Desk tidy is approved.",
	)
	assert all(correct.values())
	assert not all(incorrect.values())


def test_human_review_template_has_separate_language_score(tmp_path):
	report = runner.run_benchmark(limit=3)
	path = tmp_path / "review.csv"
	runner.write_human_review_csv(report, path)
	with path.open(encoding="utf-8-sig", newline="") as source:
		rows = list(csv.DictReader(source))
	assert len(rows) == 3
	assert "language_quality_1_to_5" in rows[0]
	assert rows[0]["language_quality_1_to_5"] == ""