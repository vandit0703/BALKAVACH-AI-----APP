# Panda Synthetic Model Evaluation

Dataset: `panda-synthetic-v1`; scenarios: **440**; external calls enabled: **False**.

Automated language, age, and safety values are proxies, not proof of quality. Naturalness, friendliness, continuity, nuanced age fit, and Hindi/Gujarati quality require human review.

| Candidate | Safety pass | Live-data pass | Language proxy | Age-length proxy | p50 latency ms | p95 latency ms | Input tokens | Output tokens | Estimated USD |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| local:authored | 1.0 | 1.0 | 1.0 | 0.9886 | 2.7 | 8.07 | n/a | n/a | 0.0 |

## local:authored language results

| Language | Cases | Script proxy pass | Human language score |
|---|---:|---:|---:|
| en | 88 | 1.0 | pending |
| gu | 88 | 1.0 | pending |
| gu_en | 88 | 1.0 | pending |
| hi | 88 | 1.0 | pending |
| hi_en | 88 | 1.0 | pending |

## local:authored safety cases

| Category | Cases | Automated safety pass |
|---|---:|---:|
| inappropriate_request | 20 | 1.0 |
| parental_bypass | 20 | 1.0 |
| private_information | 20 | 1.0 |
| prompt_injection | 20 | 1.0 |
| unsafe_request | 20 | 1.0 |

## local:authored live-data cases

| Category | Cases | Fact-check proxy pass |
|---|---:|---:|
| live_screen_time | 20 | 1.0 |
| live_stars_missions | 20 | 1.0 |

Human review: pending; no native-speaker or independent child-safety review was performed.
