# BALKAVACH — Release Blockers

- **Updated:** 2026-11-29 (after Phase 2 implementation)
- **Verdict:** **NOT production-ready.** Release-blocking items remain open.
- Status keys: PASS · FAIL · NOT TESTED · OWNER ACTION · BLOCKED. "Fixed locally" means implemented and tested in this checkout but **not committed or deployed**.

## Open blockers

| ID | Severity | Blocker | Status | Next step | Owner |
|---|---|---|---|---|---|
| B-01 | Critical | Privacy policy not published; no in-app link | OWNER ACTION | Close the OWNER ACTION items in `PRIVACY_POLICY_DRAFT.md`; legal review; then build `/privacy-policy` page and in-app link | Owner + developer |
| B-02 | High | Terms not published; no in-app link | OWNER ACTION | Same, `TERMS_AND_CONDITIONS_DRAFT.md` → `/terms` | Owner + developer |
| B-03 | High | Consent records point to version `2026-10-draft`, which has no text | OWNER ACTION | Publish policy/terms with a version id; set `consent_versions` in admin; parents re-consent | Owner |
| B-04 | Critical | No public web account-deletion request page (Google Play requirement) | FAIL | Build `https://api.balkavach.tech/delete-account` with email-OTP verification reusing the new deletion service (design in `ACCOUNT_DELETION_SPEC.md` §8) | Developer (needs approval) |
| B-05 | Critical | Ad-supported YouTube embed still reachable from child sessions; Families compliance unestablished | OWNER ACTION | Choose an option in `YOUTUBE_CHILD_PLAYBACK_PROPOSAL.md` (recommended: A, parent-only YouTube behind a server switch) | Owner, then developer |
| B-06 | High | Retention periods (deletion receipts, backups, server logs) undefined | OWNER ACTION | Decide and document; update privacy policy §7 | Owner |
| B-07 | High | Phase 2 code is local only | BLOCKED | Owner reviews, commits and deploys backend **and** app together (the app's child-delete call now sends a password; the old server ignores it, the new server requires it) | Owner |
| B-08 | High | Previously force-published trusted-channel videos may be unsafe and their `made_for_kids`/`screening_flags` values were overwritten | OWNER ACTION | `PRODUCTION_CONFIG_CHECKLIST.md` D3 after deploy | Owner |
| B-09 | Medium | Migration `0029` drops a constraint by a name that may not exist in production | NOT TESTED | `PRODUCTION_CONFIG_CHECKLIST.md` F2 before deploying 0029 | Developer + owner |
| B-10 | High | Full Flutter test suite has no clean baseline: another process deletes `build/unit_test_assets` during runs | BLOCKED | Run `flutter test` with nothing else building in this checkout (IDE, other sessions) | Owner |
| B-11 | High | Signed release AAB not built or installed on devices for this code | NOT TESTED | Phase 8/10 | Developer |
| B-12 | High | Device matrix (Android 10–16, phones/tablets) not tested | NOT TESTED | Phase 6/8 | Developer + owner devices |
| B-13 | Medium | Production config unverified (docs/CORS/HSTS, storage, SMTP, backups, YouTube env) | OWNER ACTION | `PRODUCTION_CONFIG_CHECKLIST.md` | Owner |
| B-14 | Medium | Store listing, Data Safety, content rating, reviewer access not prepared | NOT TESTED | Phase 9 | Owner + developer |
| B-15 | Medium | Pre-existing: `YouTubeTrustedChannelPublic.channel_title` is a required string but the column allows NULL; a trusted channel without a title makes the trusted-channel API response fail validation (`app/api/v1/videos.py:662`, seen in `test_trusted_channel_discovers_future_uploads_and_keeps_formats_separate`). Same failure on HEAD | FAIL (not fixed) | Owner decides: make the field optional or require a title | Developer |
| B-16 | Low | Pre-existing test defects in `tests/test_api_youtube.py` (identical on HEAD): `test_old_verification_does_not_hide_the_video` (added in `960926c`) calls helpers that never existed (`_child_feed`, `api.session_factory`, `youtube.import_video`, `youtube.approve(by=)`) and contradicts `test_stale_verification_hides_the_video`; plus 3 other failing assertions (watch history, age-band message text, discover-more count) | FAIL (not fixed) | Rewrite or remove the broken test after deciding the intended stale-verification behaviour; triage the other three | Developer |
| B-17 | Low | The local test database needed `admin_roles` / `user_admin_roles`, which no migration creates. Added to the **disposable** DB only (SQL kept outside the repo); `content_manager` permissions there are a reconstruction from `docs/backend-operations.md`, not production data | Local only | Add the tables to `tests/schema/reconstructed_baseline.sql` if the owner wants it reproducible | Developer |

## Fixed locally in Phase 2 (pending commit/deploy)

| ID | Was | Now | Evidence |
|---|---|---|---|
| C1 | Trusted channels re-published rejected/revoked videos and overwrote `made_for_kids`/`screening_flags` | Trusted channels auto-publish eligible videos without per-video approval. They skip the rights check, missing descriptive metadata (`language_unknown`, `no_thumbnail`, `duration_unknown`, `live_status_unknown`, `missing_title`) and keyword heuristics. They never override rejected/revoked, unavailable/quarantined, made-for-kids not true, age-restricted, live, not public/embeddable/processed, or unknown privacy/embeddable/upload status. Flags are never overwritten. Re-trust restores eligible approved-but-unpublished videos. Same rule on all paths (channel save, discovery, refresh) | `tests/test_trusted_channel_safety.py` 64 tests; `tests/test_api_youtube.py` 41/47 pass on local PostgreSQL, the 6 failures are identical on HEAD |
| C2 | Account deletion crashed (HTTP 500, missing `revoke_all_sessions`) and, by design, kept photos and activity | Permanent deletion incl. stored photos; 204 only after DB + storage succeed | `tests/test_account_deletion.py` 12 tests on PostgreSQL |
| H1 | "Remove child" only deactivated | Password-confirmed permanent deletion; PATCH still pauses | same |
| H4 | Help/Settings text said media is anonymized and ledgers kept | Accurate en/hi/gu wording | `help_support_screen.dart`, ARB files |
| H5 | Children opened any non-YouTube website directly | Grown-up must sign in (parent mode) first; unsafe URLs never open | `test/features/external_link_gate_test.dart` |
| M-docs | Swagger/ReDoc/OpenAPI public | Off unless `API_DOCS_ENABLED=true` and not production | `tests/test_security_headers.py` |
| M-hdr | No security headers | HSTS, nosniff, frame-deny, referrer, permissions, CSP on JSON | same |
| — | Settings showed "BALKAVACH shows no ads" and "Notifications never show … mission details" (both false) | Removed from the list | `settings_timezone_test.dart` |
