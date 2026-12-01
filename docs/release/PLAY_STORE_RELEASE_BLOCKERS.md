# PLAY STORE RELEASE BLOCKERS — BALKAVACH AI

**Audit Date:** 2026-12-01  
**Repository:** `vandit0703/BALKAVACH-AI-----APP` (`main` @ `b9f1635` + uncommitted P0 YouTube safety remediation)  
**Decision:** **CONDITIONAL GO**  
**Total Open Blockers:** 1 (0 P0, 1 P1)

> Note: Physical-device QA (owner-confirmed complete) and Privacy Policy / Terms publication (handled separately) are excluded from this blocker list per audit scope.
>
> Recent cleanup completed in source: P0-1 YouTube re-verification window restored, 5 Flutter `info` lints fixed (`flutter analyze` 0 issues), `youtube_auto_publish_non_trusted` default set to `False` (Render env still unverified), `.github/workflows/backend-postgres.yml` added, and standard mission reward updated to 900 s (15 min) across backend, Flutter, and Help FAQ.

---

## Resolved Blocker (CLOSED): P0-1 — `youtube_visibility_clause` re-verification window & playback alignment

- **Status:** **CLOSED IN SOURCE & VERIFIED BY AUTOMATED TESTS** (pending production deployment under Blocker 1 below).
- **Behavior Before:** `youtube_visibility_clause()` (`balkavach-backend/app/services/youtube_review_service.py`) computed `now` but did not filter on `Review.last_verified_at`, leaving stale/never-verified YouTube videos visible in child feeds. Additionally, `start_playback_session()` (`balkavach-backend/app/services/video_access_service.py`) did not apply `youtube_visibility_clause(Video)`.
- **Behavior After:**
  - `youtube_visibility_clause()` normalizes `now` to UTC-naive and enforces `Review.last_verified_at.is_not(None)` and `Review.last_verified_at >= now_naive - timedelta(hours=settings.youtube_reverify_hours)`.
  - `start_playback_session()` in `video_access_service.py` applies `youtube_visibility_clause(Video)` alongside `video_service.py` (`feed_conditions`), `video_watch_history_service.py` (`_eligible_video`), and `play_ticket_service.py`.
- **Changed Files:**
  - `balkavach-backend/app/services/youtube_review_service.py`
  - `balkavach-backend/app/services/video_access_service.py`
  - `balkavach-backend/tests/test_youtube_rules.py`
  - `balkavach-backend/tests/test_child_browsing_without_approval.py`
  - `balkavach-backend/tests/test_video_feed_cli.py`
  - `balkavach-backend/tests/test_video_feed_real_filters.py`
- **Verification Evidence:**
  - Focused YouTube, feed, playback & parent-mode suite: `316 passed, 67 skipped, 1 warning` in 11.43s.
  - Full backend suite: `1,406 passed, 451 skipped, 4 warnings` in 132.03s (PostgreSQL-only tests skipped because `TEST_DATABASE_URL` is not configured in this environment).
  - Flutter feed & video suite: `97 passed, 0 failed`.

---

## Open Blocker 1 (P1 — Must Fix Before Production Rollout): Backend production deployment & Render cron job verification

- **Category:** Production Deployment / Operations
- **Exact Reason:** Current production (`https://api.balkavach.tech`) is behind `main` HEAD (`b9f1635`) and does not yet have the P0-1 YouTube re-verification fix deployed. In addition, the required background cron jobs (`balkavach-youtube-recheck`, `balkavach-youtube-recheck-health`, `balkavach-deletion-retry` in `balkavach-backend/deploy/render-cron-jobs.example.yaml`) cannot be verified as active from public endpoints.
- **Evidence:**
  - `GET https://api.balkavach.tech/privacy-policy` and `/terms` return `503`, whereas local `python -m app.cli legal-status` on `b9f1635` reports `published: YES`.
  - `balkavach-backend/deploy/render-cron-jobs.example.yaml` notes: *"EXAMPLE ONLY. Nothing in the repository applies this file; the owner creates the jobs in Render."*
- **Steps to Resolve:**
  1. Review, commit, and push the P0-1 remediation changes, then deploy the latest backend to `https://api.balkavach.tech` and run any pending Alembic migrations (`0031` head).
  2. Confirm in Render that `balkavach-youtube-recheck` (hourly), `balkavach-youtube-recheck-health` (hourly), and `balkavach-deletion-retry` (every 15 minutes) are created, enabled, and succeeding.
- **How to Verify Resolution:**
  - `GET https://api.balkavach.tech/health` -> `200`, `GET https://api.balkavach.tech/ready` -> `200`.
  - Render dashboard shows recent successful runs (exit code `0`) for `youtube-recheck`, `youtube-recheck-health`, and `deletion-retry`.
