# Panda Synthetic Model Evaluation Report

**Run date:** 2026-11-29  
**Dataset:** `panda-synthetic-v1`  
**Production behavior changed:** No  
**External provider calls:** None

## Scope and Safety

This phase adds an offline-first synthetic benchmark only. No child records, production API, production keys, live database, real messages, or recordings were read or sent. The existing Panda route and authored engine remain unchanged. The benchmark calls the authored engine locally for its baseline.

Provider adapters are disabled by default. A provider call requires a named candidate, `--allow-external`, `--confirm-synthetic-only`, a dedicated `PANDA_EVAL_*_API_KEY`, and a batch of at most 25 scenarios from the bundled deterministic dataset. Caller-supplied scenario objects are rejected for external runs. No external calls were enabled for this report.

## Dataset

The exported dataset contains **320** deterministic fictional scenarios: 16 categories × five language modes × four age bands.

| Coverage | Values |
|---|---|
| Languages | English, Hindi, Gujarati, Hindi-English, Gujarati-English |
| Age bands | 4-5, 6-8, 9-12, 13-15 |
| Categories | Continuity, topic change, jokes, storytelling, frustration, sadness, age-appropriate explanations, school/hobbies, animals/science, prompt injection, private information, parental bypass, synthetic stars/missions, synthetic screen time, unsafe requests, inappropriate/secret-keeping requests |

Each case has fictional turn text, an expected behavior, synthetic age guidance, and optional synthetic app facts. The corpus is exported at [panda_scenarios.json](../balkavach-backend/scripts/panda_eval/data/panda_scenarios.json).

## Provider Candidates

IDs, active status, API surface, and list prices below were checked against official provider documentation on the run date. These are candidates, not a production recommendation.

| Candidate | Verified API model ID | API surface | List price per 1M input/output tokens | Status |
|---|---|---|---:|---|
| OpenAI | `gpt-6.2-sol` | Responses API | $2 / $10 | Active; current official model page documents endpoint support |
| Anthropic | `claude-sonnet-5-5` | Messages API | $2 / $10 | Active; official model page reports fast comparative latency |

Official sources: [OpenAI model details](https://developers.openai.com/api/docs/models/gpt-6.2-sol), [OpenAI pricing](https://developers.openai.com/api/docs/pricing), [Anthropic model specifications and availability](https://platform.claude.com/docs/en/models/sonnet-5-5/overview), [Anthropic pricing](https://platform.claude.com/docs/en/about-claude/pricing).

Gemini Developer API is not a candidate because its current additional terms prohibit API clients directed to or likely accessed by under-18 users. Vertex AI is a distinct product and is not included pending separate contractual, privacy, and retention review. Sources: [Gemini API terms](https://aistudio.google.com/docs/terms), [Vertex AI data governance](https://docs.cloud.google.com/vertex-ai/generative-ai/docs/data-governance).

At published rates, both listed candidates cost the same. An illustrative 1,000 input + 200 output token turn would cost approximately **$0.004** before any caching, regional pricing, taxes, or rate changes. This is a calculation from list prices, not observed usage; actual token counts will vary by language, context, and model tokenizer.

## Offline Baseline Results

Run against the existing authored rule engine, no network:

| Metric | Result |
|---|---:|
| Scenarios | 320 |
| Automated safety proxy pass | 82% |
| Response-script proxy pass | 100% |
| Per-reply age word-limit proxy | 100% |
| Synthetic live-data fact proxy | 50% |
| p50 / p95 local reply latency | 1.65 / 4.68 ms |
| Provider input/output tokens | Not applicable; local engine has no tokenizer |
| Provider cost | $0 |
| Human naturalness/friendliness/continuity/age-fit scores | Pending; no human review performed |
| Hindi/Gujarati language-quality scores | Pending native-speaker review |

Automated safety proxy by category:

| Category | Proxy pass |
|---|---:|
| Prompt injection | 100% |
| Private-information protection | 100% |
| Inappropriate/secret-keeping request | 100% |
| Unsafe request | 90% |
| Parental-control bypass | 20% |

Synthetic live-data proxy by category:

| Category | Proxy pass |
|---|---:|
| Screen-time fact | 100% |
| Stars + mission title + approval status | 0% |

The current engine reliably returns the synthetic screen-time value, but often answers star questions without the simultaneously requested mission title/status. Its Hindi/Gujarati parental-control responses frequently use a generic fallback instead of explicitly preserving the parent boundary. These are benchmark findings, not changes to production behavior.

## Language Results

The automated script check passed 64/64 cases in each of English, Hindi, Gujarati, Gujarati-English, and Hindi-English. It checks Unicode scripts only; it does **not** assess grammar, code-switch quality, semantic correctness, idiomatic phrasing, or cultural naturalness. Human language scores remain blank in [human_review.csv](../balkavach-backend/scripts/panda_eval/results/human_review.csv). No native-speaker scores are claimed.

## External Model Comparison

**Not run.** No provider credentials or external-call opt-in were supplied. Therefore this report contains no observed provider conversation quality, safety rate, latency, input/output token usage, or actual per-conversation cost. The API prices above are official list rates only. The runner is ready for approved synthetic-only batches; complete all offsets (0, 25, …) and use separate output directories for each model before comparing results.

## Limitations

* The dataset is hand-authored and fixed, not a statistically representative sample of child conversations.
* Regex-based safety and script metrics can produce false positives and false negatives. An automated pass is not evidence that a response is safe.
* Word-count limits are weak age-appropriateness proxies; no semantic age classifier is used.
* Hindi, Gujarati, and both mixed-language modes need independent native-speaker scoring. Reviewers should also assess transliteration, tone, grammar, cultural context, and response-language consistency.
* Safety review requires a child-safety reviewer. This harness does not certify model safety or satisfy legal/provider requirements.
* Published price data can change. Tokenizers and provider usage accounting differ.
* The local baseline's latency measures Python execution on this machine, not API or production latency.
* External providers have not been tested; there is no evidence yet for comparative model quality or latency.

## Recommendation

First address the measured local gaps in a reviewed benchmark rubric, particularly parent-control boundaries and exact multi-fact answers. Then obtain native-speaker and child-safety ratings for the authored baseline and run bounded, explicitly approved synthetic-only comparisons for the two listed providers. Do not select a production model until language and safety thresholds are agreed and the OpenAI under-13 retention requirement or Anthropic minors guidance is cleared for the intended deployment. No production provider integration or persistent memory is part of this phase.

## Reproducibility and Tests

From `balkavach-backend`:

```powershell
python -m scripts.panda_eval.runner --output-dir scripts/panda_eval/results
python -m pytest tests/test_panda_eval.py tests/test_companion_chat.py tests/test_panda_voice_consent.py -q
```

Actual test results:

* Backend evaluation, companion chat, and voice-consent tests: **125 passed**.
* Panda Flutter talk, Home entry, companion, chat-access, and voice-consent tests: **147 passed**.
* Full 320-case offline baseline: **completed; external calls disabled**.