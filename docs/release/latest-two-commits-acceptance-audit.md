# Latest Two Commits — Acceptance Audit

**Date:** 2026-12-01
**Branch:** `main` (in sync with `origin/main`, working tree clean at start)
**Scope:** review of the two latest pulled commits, then the remaining release-readiness items.
**Nothing was committed, pushed, deployed, published or migrated during this audit.**

---

## 1. Commits reviewed

| Commit | Author | Time (IST) | Message | Files |
|---|---|---|---|---|
| `7c14039` (HEAD~1) | Vandit Katbamna | 2026-12-01 14:36 | CHILD SAFET AUDIT | `docs/release/child-safety-infrastructure-device-audit.md` (new, +446) |
| `3cfa35a` (HEAD) | Vandit Katbamna | 2026-12-01 14:51 | CHILD SAFET AUDIT | `balkavach-backend/app/content/legal/privacy_policy.md` (+2 / −2) |

Both commits are present locally (`git log -2`), and `main` matches `origin/main`. No uncommitted work existed before this report was written.

## 2. Changed-file summary

| Area | Changed? |
|---|---|
| Backend code / API contract | No |
| Database / migrations | No |
| Firebase / Crashlytics config | No |
| Flutter app / admin code | No |
| Tests | No |
| Privacy Policy text | Yes — postal address punctuation, two lines (§1 and §15 contact block) |
| Release documentation | Yes — new infrastructure / child-safety / device audit report |

## 3. Review findings

### 3.1 `7c14039` — child-safety, infrastructure & device audit (doc only)

- Documentation only; no executable change, no secrets (the encryption key is referenced only by its environment variable name; no hosts, passwords or keys are disclosed beyond the already public API domain and a loopback DB host and port).
- Records VPS-side evidence this repo cannot reproduce: `/health` 200, DB connectivity, daily GPG-encrypted `pg_dump` with one verified backup, an active `balkavach-deletion-retry.timer`, and the security headers. I did **not** re-verify these (no VPS access from this machine). They are accepted as owner/developer-reported evidence, consistent with the owner's statement that backend verification is complete.
- It correctly avoids claiming legal, YouTube or Play Families approval, and lists B-01…B-15 as needing closure evidence.
- Realme device testing is recorded as "developer-reported"; Android version, build number and test date are "To be recorded".
- Gaps it identifies itself: no restore test into a separate DB yet; the backup and its key are on the same VPS.

**Decision: ACCEPTED** (as owner-reported evidence; device-QA fields still to be filled in).

### 3.2 `3cfa35a` — Privacy Policy postal address

Diff: `Madhavsinh Bhatel, Jamnagar …` → `Madhavsinh, Bhatel, Jamnagar …` at `privacy_policy.md:13` and `:180`.

- Content change is harmless and plausibly corrects the address format (village and locality separated).
- **Inconsistency introduced (non-blocking, owner fact):** the same address keeps the old form in
  - `balkavach-backend/app/content/legal/terms.md:90`
  - `balkavach-backend/app/api/legal_pages.py:54` (the always-public `/contact` page)
  - `docs/release/PRIVACY_POLICY_PUBLICATION_CANDIDATE.md:16,196`

  The owner should confirm which form is correct. If it's the comma form, change the two runtime places (terms.md:90 and legal_pages.py:54). Editing `terms.md` changes its SHA-256, which only matters once an approval has been recorded.
- **Publication effect:** the policy SHA-256 is now
  `d883470f443db331829b5a5dd196d3739ef2a297d464a234012cea812dd3dcc5`. Any approval recorded must be for this exact text.
- `tests -k "legal or privacy or contact"`: **34 passed, 8 skipped** on HEAD.

**Decision: ACCEPTED WITH NOTES** (address inconsistency above, plus the Privacy Policy findings in §6).

## 4. Tests and checks executed (actual results)

| Check | Result |
|---|---|
| `git status`, `git log -2`, `git show` (full diffs of both commits) | Reviewed; both doc/content-only |
| `python -m app.cli legal-status` (backend venv) | privacy_policy.md and terms.md: no draft markers; **approval: none in approvals.json; published: NO (503)** |
| Backend `pytest -k "legal or privacy or contact"` (SQLite) | 34 passed, 8 skipped |
| `flutter test test/features/child_youtube_disabled_test.dart` | 6/6 passed |
| `flutter analyze lib/features/learning lib/core/diagnostics` | No issues |
| Full backend suite on local disposable PostgreSQL (`scripts/testenv.py`) | 1,817 passed / 36 failed / 1 skipped — same 36 as before (§7.3) |
| Release AAB signer (`keytool -printcert -jarfile`) | Signed with upload key `CN=dhatri…`, SHA-256 `64:01:73:C0:…:87:D8`, valid to 2054 — not the debug key |
| Crashlytics mapping-file ID in the release build | `b5dba8f1fea2456095c20e55169bc593` (AAB + mapping.txt built 2026-12-01 11:55) |

Not performed: device testing, production API or DB calls, Firebase console checks, any upload, any deployment.

## 5. Owner-confirmed items treated as complete

Not reopened. No contradicting evidence was found for any of them except item 1, see §6:

1. Privacy Policy readiness and owner/legal approval of its content.
2. Backend-side verification and configuration (consistent with `7c14039`).
3. Production DB migrations through `0031`.
4. FCM working.
5. The existing Child Videos feed, unchanged. This audit changed no code.

## 6. Privacy Policy: current publication state (fresh evidence, not the earlier 503)

Checked on current HEAD, not taken from the earlier audit:

1. **Publication is still gated by code, by design.** `app/api/legal_pages.py` serves `/privacy-policy` and `/terms` only when `app/content/legal/approvals.json` holds a matching `sha256` plus `approved_by`, `approved_on`, `version` and `effective_date`. That file **does not exist** in the repo (and isn't git-ignored), so both routes answer 503 on any server running this code.
   **Exact remaining technical action (owner only, with real approval details):** follow `app/content/legal/README.md` — create `approvals.json` with the sha256 values from `legal-status`, re-run `legal-status` (both must show `published: YES`), commit, deploy, restart, then raise `consent_versions.parent_guardian_terms` from `2026-10-draft` to the approved version. I did not create this file; approval details must not be made up.
2. **Content contradicts the shipped app.** `privacy_policy.md:44` says: "BALKAVACH contains no advertising, analytics or crash-reporting software." The app includes Firebase Crashlytics (`balkavach-frontend/pubspec.yaml:54`, `lib/core/diagnostics/`), off by default and turned on by the parent in Parent Settings. Unless Crashlytics is removed from the release build, this sentence is false. A Crashlytics disclosure is already drafted (see `legal-review-register.md` §6 and `crashlytics-legal-disclosure-proposal.md`). This is concrete evidence against "policy ready", so it is reported here, not left out. The policy must be corrected and approved **before** `approvals.json` is recorded, since the approval is tied to the text's hash.
3. Also check line 44's "no advertising" against YouTube embeds: child embeds are off, and parents currently have no player route, so no YouTube ads can show in the app today.

## 7. Remaining release-readiness audit

### 7.1 A. Crashlytics

- Release config: plugin applied inside the google-services guard; collection off in the manifest (`firebase_crashlytics_collection_enabled=false`); parent opt-in only.
- The 11:55 release build has mapping ID `b5dba8f1fea2456095c20e55169bc593` and a `mapping.txt`. **No log or console evidence that this mapping was uploaded.** The Crashlytics MCP tools can't list uploaded mappings, and re-running the upload task would change Firebase, so it wasn't done.
- A new release build (see §7.5) produces a new mapping ID anyway. **Action:** build the final AAB with `--info` output kept, then confirm "Mapping file uploaded" in the log or under Firebase Console → Crashlytics → Mapping files for the final ID.

### 7.2 B. Child YouTube safety

- `youtubeEmbedBuilderProvider` (`youtube_player_screen.dart:122-130`) returns `ChildYouTubeDisabledView` for a child session **and for an unresolved (null) session**, so it fails closed. `childYouTubeEmbedEnabledProvider` is hard-coded `false` (`:116`). `OfficialYouTubeEmbed` and `YoutubePlayerController` are built nowhere else.
- External YouTube links: `learning_screen.dart:274-289` and `video_actions.dart:41-82` block YouTube link-outs for child sessions. `isChildSession` returns "child" if the session can't be read.
- Note (non-blocking): `isChildSession` treats a *null* (signed-out) session as non-child, unlike the embed builder. Signed-out users can't reach these screens through the router, so there's no exposure; keep it in mind if routes change.
- The Child Videos feed and its code are unchanged by these commits and by this audit.
- **Real-device check still needed** on the final signed build: child session → open a video → disabled view; YouTube links blocked; parent session behaves as before. The Realme test in `7c14039` doesn't record a build number, so it can't be matched to this guard.

### 7.3 C. PostgreSQL integration tests

Run on current HEAD (`3cfa35a`) in a disposable local PostgreSQL (`scripts/testenv.py`, reconstructed baseline + migrations to head, fakeredis up the whole run; no "Redis rate limiter" errors):

**1,817 passed / 36 failed / 1 skipped (8 m 03 s).** Previous run (before `c471962`/`6bfdc98`): 1,793 / 36. The extra passes come from new tests; the **failing set is the same 36 tests** as `final-production-readiness-audit.md` §18.4. These local results are not production verification.

Each failure, by its first error:

| # | Test(s) | Error on HEAD | Classification |
|---|---|---|---|
| 9 | `test_api_admin` content-manager & badge/educational edit (2), `test_api_learning` content/child-only/fallback (3), `test_video_timezone` (3), `test_flows_integration` heartbeat (1) | `KeyError: 'educational_content'` / `'video_watch_sessions'` | **Test environment:** tables used by code but created by no migration; missing from the reconstructed baseline. Needs the real `baseline.sql` |
| 12 | `test_parent_interest_management_pg` (all) | empty request lists / 0 notifications | **Obsolete tests:** the endpoint was retired on purpose in `25e3708` (owner decision 2026-11-28) |
| 1 | `test_parent_approval_postgres` no-0013 | `[403 consent_required]` vs expected `[503 …unavailable]` | **Test expectation:** the consent gate now runs first; still refused before any write. Owner to confirm the intended order |
| 4 | `test_api_youtube` watch history, stale verification, age-band text, discover-more | message reworded / behaviour changed | **Test expectations** (already called obsolete in the 2026-11-29 audit). The stale-verification test (`{'dQw4w9WgXcQ'} == set()`) touches content filtering: **triage before relying on stale-hide behaviour** |
| 1 | `test_e2e_core_journey` | `NameError: name 'login' is not defined` | **Test code bug** |
| 1 | `test_flows_integration` registration | `'users' object has no attribute 'user'` | **Test code bug** |
| 1 | `test_flows_integration` approval awards once | `assert 5 == 10` | **Product question:** the code pays the task's configured stars, the test expects a fixed 10 |
| 2 | `test_api_achievements` idempotent / concurrent award | badge not in set; `0 == 1` | **Untriaged:** possibly seed-data dependent (badge definitions); needs investigation |
| 2 | `test_api_admin` category visibility, preset CRUD | `200 == 409`; `IndexError` | **Untriaged:** likely seed data / behaviour change |
| 1 | `test_api_learning` categories listed | expected categories ⊆ `set()` | **Test environment:** missing seed categories |
| 1 | `test_api_progress_reports` weekly | `StopIteration` | **Untriaged:** likely missing seed category |
| 1 | `test_api_parent_mode` labelled session | `None == 'parent_mode'` | **Untriaged:** `device_label` behaviour |

None of these failures was introduced by the two reviewed commits, which change no code. No test was edited to go green. Seven (achievements, admin category/preset, progress report, parent-mode label) still need individual triage; that is listed under B-17 as a non-blocking follow-up, apart from the stale-verification item flagged above.

### 7.4 D. Video-time policy

- Owner decisions (2026-12-01): DEC-03 carry-forward **rejected**; B-18 daily expiry (end of the family's local day; 900 s free resets daily) is the approved rule. B-18 is in HEAD (`c471962` core, `6bfdc98` adds the `video-expiry-report` CLI and test updates).
- No carry-forward or expiry mismatch found between code and the recorded decision. Nothing changed.
- Whether production runs B-18 is covered by the owner's backend-verification confirmation. An optional read-only check on the server is `python -m app.cli video-expiry-report`.

### 7.5 E. Release build and device QA

- Package `com.balkavach.balkavach_app`; version `1.0.0+1`; release signing comes from `android/key.properties` (git-ignored, present locally), and the build fails if it's missing, so it can't fall back to the debug key.
- **The existing AAB (11:55) is older than HEAD.** `c471962` (13:06) changed `youtube_player_screen.dart`, the ARB/l10n files and the child-YouTube test. The source files' timestamps (11:36–11:43) suggest the guard was already in the working tree when the AAB was built, but that can't be proven. **Rebuild the release AAB from HEAD** before uploading.
- Not yet done or not recorded: signed-AAB install test, Android versions beyond one Realme device, runtime permission prompts (mic, notifications, camera/photos), TalkBack/font scaling, push notification receipt on the release build, in-app and web account deletion on production, Play Console closed testing (if your developer account requires it).

### 7.6 F. Other release blockers found

- Privacy Policy line 44 is false while Crashlytics ships (§6.2). **Blocker.**
- `approvals.json` is missing, so both legal pages answer 503 (§6.1). **Blocker** for the Play Store privacy-policy URL.
- Consent version is still `2026-10-draft` (raise it after approval).
- Play Console Data Safety form must declare Crashlytics (optional diagnostics) and match the final policy. This is outside the repo and can't be checked here.
- YouTube / Play Families (B-05): child embeds stay off, which avoids the immediate risk; the open legal item stays with the owner.

## 8. Non-blocking issues and evidence gaps

- Postal address format differs between the policy, terms and `/contact` (§3.2).
- Backup restore test and off-VPS key/backup storage not yet done (`7c14039` §3.3).
- Realme device QA has no Android version, build or date recorded.
- Crashlytics mapping-upload evidence missing (§7.1).
- `isChildSession` treats a null session as non-child (§7.2).
- Production DB tables used by code but created by no migration (`educational_content`, `video_collection_items`, `video_watch_sessions`): presumed present in production under the owner's 0031 confirmation; not verified here.

## 9. Next actions in priority order

1. **Owner/legal:** fix `privacy_policy.md:44` to disclose optional Crashlytics (draft text exists), confirm the postal-address format across the policy, terms and `/contact`, then approve the final text.
2. **Owner:** record `approvals.json` with the real approval details for the final hashes, run `legal-status` until both show `published: YES`, commit, deploy and restart. Then raise the consent version.
3. Rebuild the signed release AAB from HEAD with build logs kept; confirm the Crashlytics mapping upload for the new mapping ID.
4. Device QA on that exact AAB: child YouTube disabled view, link blocking, permissions, notifications, TalkBack, account deletion (app and web). Record device, Android version, build and date.
5. Fill in the Play Console Data Safety form to match the final policy (including Crashlytics).
6. Backup restore test and off-site copy (operational, not a store blocker).

## 10. Updated release decision

**NO-GO for store submission today; CONDITIONAL GO once actions 1–4 are done.**

Both commits are accepted, and they add no code defects. What blocks release: the Privacy Policy is still unpublished (503 until `approvals.json` exists), its text says the app has no crash-reporting software while Crashlytics ships, and the release AAB still has to be rebuilt from HEAD and tested on a device. Of these, only the policy sentence needs a content change, and it needs legal sign-off. No other code change is required.
