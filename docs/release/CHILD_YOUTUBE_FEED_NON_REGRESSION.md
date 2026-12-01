# CHILD YOUTUBE FEED NON-REGRESSION & DEPLOYMENT SAFETY AUDIT — BALKAVACH AI

**Audit Date:** 2026-12-01  
**Repository:** `vandit0703/BALKAVACH-AI-----APP` (`main` @ `b9f1635` + uncommitted P0 YouTube safety remediation)  
**Scope:** End-to-end child YouTube feed preservation, automatic re-verification recovery, SQL/index safety, and deployment safety after restoring the `last_verified_at` 72-hour window in `youtube_visibility_clause()`.

---

## 1. Existing Child YouTube Feed Flow (Backend to Flutter UI)

1. **Discovery & Ingestion:** `youtube_review_service.py` (`discover`, `screen_candidate`) creates `Video` (`video_source="youtube"`) + `YouTubeContentReview` rows (`uq_youtube_content_reviews_video_id`, `uq_youtube_content_reviews_youtube_video_id` in migration `0008`).
2. **Review & Approval / Trusted Channels:** Manual approval (`approve`) or automatic approval (`auto_approval_blocker`) sets `status="approved"`, `rights_status="cleared"`, `made_for_kids=True`, `last_verified_at=_now()`, and publishes `Video.is_published=True`.
3. **Central Visibility Predicate (`youtube_visibility_clause`):**
   - Defined in `balkavach-backend/app/services/youtube_review_service.py:149-174`.
   - Enforced consistently across:
     - Child feeds (`balkavach-backend/app/services/video_service.py:69` — `feed_conditions`)
     - Educational content (`balkavach-backend/app/api/v1/educational_content.py:107`)
     - Watch history, continue watching, progress recording, & play tickets (`balkavach-backend/app/services/video_watch_history_service.py:92, 337, 346`; `play_ticket_service.py:194`)
     - Playback session creation (`balkavach-backend/app/services/video_access_service.py:106` — `start_playback`, added during this remediation)
4. **Feed API & Contracts:** `balkavach-backend/app/api/v1/videos.py` (`/api/v1/videos/feed`, `/api/v1/videos/shorts`, `/api/v1/videos/{video_id}/next`) delegates to `eligible_feed()` and `_feed_page()`, returning `list[VideoFeedItem]` with unchanged pagination, sorting, categories, recommendations, and `youtube_video_id`.
5. **Flutter UI:** `watch_home_screen.dart`, `video_feed_screen.dart`, `shorts_feed.dart`, and `video_detail_player_screen.dart` consume the feed contract unchanged. Embedded YouTube iframe construction in child sessions remains gated off by `childYouTubeEmbedEnabledProvider = false` (`youtube_player_screen.dart:116-130`).

---

## 2. Before vs. After Behavior

- **Before:** `youtube_visibility_clause()` computed `now` without filtering on `Review.last_verified_at`, allowing approved YouTube videos with stale (>72h) or `NULL` `last_verified_at` to appear in child feeds and pass playback authorization. Additionally, `start_playback()` in `video_access_service.py` did not apply `youtube_visibility_clause(Video)`.
- **After:**
  - `youtube_visibility_clause()` normalizes `now` (aware or naive) to UTC-naive and requires `Review.last_verified_at.is_not(None)` and `Review.last_verified_at >= now_naive - timedelta(hours=settings.youtube_reverify_hours)`.
  - Non-YouTube videos (`Video.video_source != "youtube"`) are completely unaffected.
  - `start_playback()` in `video_access_service.py` applies `youtube_visibility_clause(Video)`.

---

## 3. Regression Matrix & Test Results

| Scenario | Expected Behavior | Verification |
|---|---|---|
| Approved, rights cleared, made-for-kids, verified recently | Visible | Verified (`test_youtube_rules.py`, `test_video_feed_real_filters.py`) |
| Approved and verified 71 hours ago | Visible | Verified (`test_video_feed_real_filters.py:81`) |
| Approved and verified 73 hours ago | Hidden until re-verification | Verified (`test_video_feed_real_filters.py:68`) |
| Approved but `last_verified_at` is NULL | Hidden until re-verification | Verified (`test_youtube_rules.py`, `test_video_feed_real_filters.py:75`) |
| Stale video successfully re-verified | Visible again | Verified (`test_child_browsing_without_approval.py`, `test_video_feed_cli.py`, `test_video_feed_real_filters.py:87`) |
| Stale video fails re-verification | Remains hidden | Verified (`test_video_feed_real_filters.py` — `test_stale_video_that_fails_recheck_stays_hidden`) |
| Video rejected by moderation | Hidden | Verified (`test_youtube_rules.py`) |
| Rights not cleared | Hidden | Verified (`test_youtube_rules.py`) |
| Not marked made-for-kids | Hidden | Verified (`test_youtube_rules.py`) |
| Custom `youtube_reverify_hours`, exact cutoff, non-UTC `now` | Respected | Verified (`test_youtube_rules.py` — `test_youtube_visibility_cutoff_boundary_and_custom_reverify_hours`) |
| Playback authorization (`start_playback`, `record_progress`) | Rejects stale/unverified with 404 | Verified (`test_video_feed_real_filters.py`) |
| Flutter child feed, Shorts, Watch Home, child embed guard | Preserved without regression | Verified (`97 passed, 0 failed` in Flutter feed/video tests) |

### Test Run Summary
- **Focused Backend Suite** (`test_youtube_rules.py`, `test_youtube_auto_review.py`, `test_api_youtube.py`, `test_child_browsing_without_approval.py`, `test_video_feed_cli.py`, `test_video_feed_real_filters.py`, `test_video_access_rules.py`, `test_play_ticket_service.py`, `test_api_parent_mode.py`): **316 passed, 67 skipped, 1 warning** in 11.43s.
- **Full Backend Suite** (`pytest -q`): **1,406 passed, 451 skipped, 4 warnings** in 132.03s.
- **Flutter Feed & Video Suite** (`home_feed_states_test.dart`, `shorts_feed_test.dart`, `shorts_navigation_regression_test.dart`, `child_youtube_disabled_test.dart`, `watch_home_test.dart`): **97 passed, 0 failed**.
- **PostgreSQL-only tests:** Skipped locally (`TEST_DATABASE_URL` not configured).

---

## 4. Automatic Re-Verification Recovery (`recheck()`)

Inspected `balkavach-backend/app/services/youtube_review_service.py:1756-1827` and `balkavach-backend/app/cli.py:198-221`:
1. **Selection:** Queries `Review.status.in_(["approved", "unavailable"])`, prioritizing `approved` first, ordered by `last_verified_at.asc().nullsfirst()`, locked with `FOR UPDATE SKIP LOCKED`.
2. **Checks:** Calls `client.videos(..., use_cache=False)` in batches of 50 and runs `screen_candidate()` + checks `madeForKids is True`, `"age_restricted"`, and `new_flags`.
3. **Timestamp Update:** `review.last_verified_at = _now()` (line 1820) executes **only** after passing all checks.
4. **Failure Handling:** Unavailable videos move to `unavailable` and unpublish `Video`; failed safety/kids checks move to `quarantined` and unpublish `Video`. Unavailable videos that return move to `pending_review` (line 1793), never straight to `approved`.
5. **Automatic Recovery:** Refreshing `last_verified_at` on an `approved`, `cleared`, `made_for_kids=True`, `is_published=True` video immediately restores visibility in `youtube_visibility_clause()` with no manual DB action.
6. **Observability & Idempotency:** Writes `youtube.recheck.completed` (or `youtube.recheck.failed` in CLI) to `AuditLog`; updates existing `Review` rows in-place (`uq_youtube_content_reviews_video_id`).

---

## 5. Performance & Database Safety

- **Indexes:** Migration `0008_youtube_content_review.py:69,75` already provides `uq_youtube_content_reviews_video_id` (unique on `video_id`) and `ix_youtube_content_reviews_status` (composite on `(status, last_verified_at)`). No new migration or index is required.
- **Query Shape:** `youtube_visibility_clause()` uses an `EXISTS` subquery correlated on `Review.video_id == Video.id`, avoiding join multiplication/duplicate rows and leaving non-YouTube rows (`Video.video_source != "youtube"`) short-circuited.
- **Large Feed Benchmark:** `test_large_feed_first_page_materializes_only_twenty_of_5806_videos` in `test_video_feed_real_filters.py:208` passed.
- **Database Timezone Consistency:** `last_verified_at` is compared against UTC-naive `fresh_after`; `youtube_visibility_clause()` normalizes aware `now` values via `utc_naive()`.

---

## 6. Production Deployment & Rollback Plan

- **Pre-Deployment Requirements:**
  - Commit, review, and push the P0-1 remediation changes.
  - Deploy backend to `https://api.balkavach.tech` (no destructive DB changes or new migrations required; ensure `0031` is at head).
  - Verify Render cron jobs (`balkavach-youtube-recheck`, `balkavach-youtube-recheck-health`, `balkavach-deletion-retry`) are active and healthy (`youtube-recheck-health` exit `0`).
- **Post-Deployment Verification (Read-Only):**
  - Confirm `GET /health` -> `200`, `GET /ready` -> `200`.
  - Confirm child feed returns recently verified eligible videos and excludes stale (>72h) videos.
  - Confirm `youtube-recheck` restores eligible stale videos and parent-mode flows remain unchanged.
- **Rollback Plan:**
  - If an unexpected production regression occurs, roll back the Render web service to the previous release image/commit. No schema rollback is needed because no database migration was added.

---

## 7. Explicit Final Verification Answers

1. **Is the existing child-mode feed preserved?** **Yes** — verified by source inspection and `97 passed` Flutter feed/video tests + `316 passed` focused backend tests.
2. **Do recently verified approved videos still appear?** **Yes** — verified by automated tests (including 71h inside the 72h window).
3. **Can successfully re-verified videos return automatically?** **Yes** — verified in `recheck()` (`youtube_review_service.py:1756-1827`) and automated tests (`test_recheck_restores_a_stale_approved_video_without_re_approving_it`, `test_the_recheck_job_refreshes_old_approved_videos_and_exits_zero`).
4. **Are stale and unverified videos safely excluded?** **Yes** — 73h+ stale and `NULL` `last_verified_at` videos are excluded from both child feeds and playback authorization.
5. **Did any existing feed or playback feature regress?** **No** — all non-YouTube, pagination, sorting, allowance, language, age, category, and Flutter feed tests pass.
6. **Is the backend safe to deploy?** **Yes (with P1-1 operational checks)** — code is safe to deploy with no schema/data migration risk, provided Render cron jobs (`youtube-recheck`, `youtube-recheck-health`) are active in production. *(PostgreSQL-specific suite execution remains unverified locally because `TEST_DATABASE_URL` is not configured.)*
