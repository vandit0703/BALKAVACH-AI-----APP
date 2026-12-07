# Quiz Library (501) and Daily Quiz Refresh: Backend Handoff

Status: **developed and validated locally. Nothing has been inserted, migrated, committed, pushed or deployed.**
Scope: backend only. There are no Flutter or admin-frontend changes and no change to any existing API response. The only addition is the new `GET /api/v1/quizzes/daily` route.

## 1. Template inspected

- **Existing pack:** `app/content/quizzes/{en,hi,gu}_quizzes.py`, which holds 30 core quizzes (10 per language). Ids come from `quiz_uuid(slug)` (UUID5), and slugs follow `{lang}-{key}-{difficulty}`.
- **Validation:** `app/schemas/quiz.py::QuizWrite` sets the question types (`single`, `multiple`, `true_false`), the option rules (unique, case-insensitive) and the age range.
- **Seeding:** `app/services/quiz_seed_service.py` provides `validate_quiz_pack`, the metadata and question comparison helpers, and `replace_questions`.
- **Library:** the library reuses all of the above without changing it. The core 30 quizzes are part of the 501 and are left byte-for-byte unchanged.

## 2. Files

**Created** (all under `balkavach-backend/`):

| File | Purpose |
|---|---|
| `app/content/quizzes/library/__init__.py` | Assembles the library and sets `EXPECTED_LIBRARY_TOTAL = 501` |
| `app/content/quizzes/library/_build.py` | Content helpers: `S` (single), `M` (multiple), `tf` (true/false) |
| `app/content/quizzes/library/topics.py` | 157 topics, each with a subject, difficulty and age range shared by all three languages |
| `app/content/quizzes/library/{en,hi,gu}_01.py` … `_16.py` | Content: 48 files, 157 quizzes per language |
| `app/services/quiz_library_service.py` | Library validation and batched, idempotent seeding |
| `app/services/daily_quiz_service.py` | Daily assignment and rotation |
| `alembic/versions/0035_daily_quiz_assignments.py` | New table (not applied anywhere) |
| `tests/test_quiz_library.py`, `tests/test_daily_quiz.py` | Tests |

**Modified** (additive only):

| File | Change |
|---|---|
| `app/cli.py` | Adds `seed-quizzes --pack {core,library} --batch-size --compare-db` and the new `daily-quizzes-refresh` command. Without `--pack`, `seed-quizzes` behaves as before (`core`). |
| `app/db/base.py` | Registers `daily_quiz_assignments` in `MODEL_TABLES` |
| `app/schemas/quiz.py` | New `DailyQuiz` response model |
| `app/api/v1/quizzes.py` | New `GET /quizzes/daily` |
| `deploy/render-cron-jobs.example.yaml` | Example hourly cron job |

## 3. Totals (validator output)

- **Quizzes:** 501 (core 30 plus library 471), which is 167 per language (en, hi and gu), with 10 questions each for 5,010 questions.
- **Difficulty:** easy 201 (40.1%), medium 201 (40.1%) and hard 99 (19.8%).
- **Question types:** single 3,462, true/false 1,047 and multiple 501.
- **Correct-answer position** (single choice, per language): 0: 274, 1: 297, 2: 297, 3: 286.
- **By subject:**

  | Subject | Quizzes |
  |---|---|
  | science | 75 |
  | math | 66 |
  | general | 42 |
  | nature | 39 |
  | animals | 36 |
  | geography | 36 |
  | english | 33 |
  | health | 33 |
  | history | 27 |
  | logic | 27 |
  | technology | 24 |
  | safety | 21 |
  | hindi | 18 |
  | gujarati | 18 |
  | culture | 6 |

- **Quizzes available at each age** (the same in every language):

  | Age | Quizzes |
  |---|---|
  | 4 | 21 |
  | 5 | 46 |
  | 6 | 67 |
  | 7 | 71 |
  | 8 | 84 |
  | 9 | 86 |
  | 10 | 69 |
  | 11 | 86 |
  | 12 | 72 |
  | 13 | 49 |
  | 14 | 34 |
  | 15 | 29 |

  Every age has at least 14, so no child sees a repeat within two weeks.

## 4. Validation and duplicate checks

`validate_library` runs over all 501 quizzes before anything is written. Any error blocks every write. Result: **0 errors**.

**Checks on each quiz:**
- `QuizWrite` schema
- slug has the right language prefix and difficulty suffix
- exactly 10 questions
- description is present
- explanation is present and does not just repeat the question
- true/false labels are the localized ones
- the title, prompts and explanations of `hi` and `gu` quizzes are in Devanagari and Gujarati script

**Duplicate checks:**
- no repeated title within a language
- no repeated question within a language. The comparison is Unicode-normalized and ignores case and punctuation.

**Translation checks** (for every topic, across en, hi and gu):
- all three languages are present
- subject, difficulty, age range and question count are identical
- each question's type, option count and answer key are identical
- no question is left untranslated (copied from English)

**Library-wide checks:**
- the total is exactly 501
- the three languages are balanced
- the difficulty split is within the target range

**Warnings (not blocking), 3:** in the existing core quiz `number-magic-easy` (en, hi and gu), every single-choice answer is in position 2. It was left unchanged so that existing content is preserved.

## 5. Insertion status

**Not inserted.** Only the dry run has been executed:

```
created=501 updated=0 skipped=0 invalid=0   (dry run; nothing written)
```

How seeding works when it is approved:
- **Idempotent:** quizzes are matched by their deterministic id, so a rerun skips unchanged quizzes.
- **Batched:** default batch size is 50. Each batch is one transaction; a failing batch rolls back and the run stops, and earlier batches stay committed.
- **Unpublished by default.**
- **Never deletes anything.**
- **Leaves a quiz untouched** in two cases:
  - children have attempted it and its questions differ
  - an administrator has touched it (any `quiz.*` audit record)

## 6. Daily quiz refresh

- **Table:** `daily_quiz_assignments`, with columns id, child_id, family_id, local_date, quiz_id and created_at.
  - `UNIQUE(child_id, local_date)`
  - index `(child_id, quiz_id, local_date)`
  - foreign keys with `ON DELETE CASCADE`
- **Day boundary:** the family's local calendar day, from `timezone_service.local_today`.
- **Which quizzes a child can get:** published quizzes in the child's language whose age range includes the child's age.
- **Rotation:**
  - order is deterministic: a stable hash of child and quiz
  - first come quizzes never assigned, then those assigned longest ago; passed quizzes come last
  - yesterday's quiz is avoided
  - no quiz repeats until the child has had every quiz in their pool
- **Idempotent and safe under concurrency:** writes are `INSERT … ON CONFLICT DO NOTHING` followed by a re-read, so the request path and the cron job can never create two quizzes for one day.
- **Rewards:** unchanged. A daily quiz uses the normal attempt flow, and the existing one-time `quiz_reward_grants(child_id, quiz_id)` still applies.
- **API:** `GET /api/v1/quizzes/daily` returns `{local_date, quiz: ChildQuizSummary | null}`. If the table does not exist yet it returns 503 `daily_quiz_unavailable`. Existing routes are unchanged.
- **Scheduler:** the existing Render cron pattern, `balkavach-daily-quizzes-refresh` running `python -m app.cli daily-quizzes-refresh` at `5 * * * *` (hourly, so every timezone's midnight is covered).

## 7. Migration 0035: impact and rollback

- **Revision:** `0035_daily_quiz_assignments`, with down_revision `0034_notification_attribution`. There is a single Alembic head.
- **Impact:** additive only, one new table and one index.
  - No existing table, column, row or constraint is changed.
  - Creating an empty table takes only brief locks on the parent tables, for the foreign keys.
- **Rollback:** `alembic downgrade 0034_notification_attribution` drops only the index and `daily_quiz_assignments`.
  - Assignment history is lost.
  - Quizzes, attempts, answers and rewards are untouched.
  - `GET /quizzes/daily` then returns 503, and every other route keeps working.

## 8. Tests

| Run | Result |
|---|---|
| `pytest tests/test_quiz_library.py tests/test_daily_quiz.py` | **25 passed, 12 skipped** |
| Full backend suite | **1440 passed, 13 failed, 549 skipped** |

- **The 12 skipped quiz tests** need PostgreSQL. They need `TEST_DATABASE_URL`, which is not set.
- **The 13 failures** are in `test_companion_chat.py` (8) and `test_panda_voice_consent.py` (5), with the error "DATABASE_URL must be configured before loading database models".
  - **They predate this work.** The same 13 tests fail on a clean checkout of HEAD `365d05d`.
  - **No failure comes from this work.**

## 9. Commands

Run from `balkavach-backend/`:

```bash
# Validate only, without touching any database (safe anywhere)
python -m app.cli seed-quizzes --pack library --dry-run

# Read-only comparison against the configured database
python -m app.cli seed-quizzes --pack library --compare-db

# Migration (requires approval for each environment)
alembic upgrade 0035_daily_quiz_assignments
alembic downgrade 0034_notification_attribution   # rollback

# Insert unpublished quizzes (requires approval)
python -m app.cli seed-quizzes --pack library --apply [--batch-size 50]

# Insert and publish (requires explicit approval; never automatic)
python -m app.cli seed-quizzes --pack library --apply --publish

# Assign today's quiz to every child that has none (idempotent; hourly cron)
python -m app.cli daily-quizzes-refresh [--limit N]
```

## 10. Remaining blockers

1. **No disposable PostgreSQL test database.** Until `TEST_DATABASE_URL` is provided, these have not run:
   - the 12 PostgreSQL tests
   - applying migration 0035
   - `--apply` against a real database
2. **Approvals needed for the next steps:**
   - migration 0035 in each environment
   - `--apply`
   - `--apply --publish`
   - commit, push and deploy
3. **A human language review is recommended.** The hi and gu content is independently written and machine-validated, but a native-speaker review before publishing is recommended.
4. **13 failures that predate this work** in the companion chat and voice consent tests. They are outside this scope.
