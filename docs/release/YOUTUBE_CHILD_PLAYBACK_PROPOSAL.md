# YouTube Playback in Child Sessions — Proposal (not implemented)

- **Date:** 2026-11-29
- **Decision being implemented:** "Do not expose the current ad-supported YouTube player to child sessions until its Families Policy compliance has been established. Do not silently remove the educational video feature. Propose a safe replacement or restricted playback design and document the impact before changing it."
- **Status:** PROPOSAL. No code has been changed. Child sessions **still** reach the YouTube embed today → listed as blocker B-05 in `RELEASE_BLOCKERS.md`.

## 1. Where children meet the YouTube player today

All are routes under the child shell (`lib/core/routing/app_router.dart`):

| Entry point | Code | Player |
|---|---|---|
| Shorts feed | `ShortsFeedScreen` (`app_router.dart:284`), `lib/features/learning/presentation/shorts_feed.dart` | `youtube_player_iframe` embed per short |
| Video feed → detail player | `app_router.dart:307-315` → `YouTubePlayerScreen(video: FeedVideo)` | embed |
| Learning item that is a YouTube link | `app_router.dart:374-380` → `YouTubePlayerScreen.curated(item)` | embed |
| Video detail screen | `video_detail_player_screen.dart` | embed |

Existing safeguards: `strictRelatedVideos: true`, navigation out of the player is blocked for children (`youtube_embed_policy.dart`, `video_actions.dart`), only human- or rule-approved videos with `made_for_kids == true` reach the feed (trusted-channel bypass of that rule removed in this phase, C1), daily video-time metering.

What cannot be established from code: whether ads served inside the embed to these users satisfy Google Play Families requirements (ads must come from Families Self-Certified Ads SDKs). YouTube serves its own ads; BALKAVACH does not control them.

## 2. Options

| | Option | Child experience | Families risk | Effort | Impact |
|---|---|---|---|---|---|
| A | **Parent-only YouTube** (recommended interim) — child routes above show a "Watch together with a grown-up" lock screen; a parent in parent mode can play the same approved video | Children cannot watch alone; earned video minutes cannot be spent on YouTube | Lowest: no ad-serving player in child sessions | Small: route guard + lock screen (pattern exists: `video_lock_screen.dart`) | Video-time rewards lose most of their value until B or C lands; mission → video incentive weakens; Shorts tab empty for children |
| B | **Owned/licensed hosted video** — play only `video_source != youtube` items through `video_player` from BALKAVACH storage/CDN | Same feed UX, no ads | Low (own content); needs content rights | Large: licensing, hosting, CDN cost, upload pipeline exists for admin (`videos.storage_key`) | Catalogue size limited to what is licensed |
| C | **Keep the embed, establish compliance** — obtain written confirmation/position from Google on YouTube embeds in Families apps, declare "Contains ads", restrict to `made_for_kids` content (YouTube serves non-personalised ads for it) | Unchanged | Medium–High: depends on Google's review; cannot be guaranteed | Owner/legal work, no code | Possible rejection or later enforcement |
| D | **YouTube Kids / external hand-off** — rejected: leaves the supervised app; previously ruled out (child YouTube link-out is off) | — | — | — | — |

## 3. Recommendation

Implement **A now** behind a single server-controlled switch (e.g. `app-config` → `child_youtube_playback: false`, default false), so the decision can be reversed without an app update once C (or a policy answer) is settled, and pursue **B** for a durable catalogue. Keep all YouTube review/curation tooling unchanged so parent viewing keeps working.

### Implementation sketch for A (needs owner approval)
1. Server: add `child_youtube_playback` to the public runtime config (default `false`).
2. App: in the three child routes, if the item is YouTube and the flag is false, show a lock screen ("Ask a grown-up to watch this with you in parent mode"); never construct the embed.
3. Parent mode: unchanged.
4. Tests: child cannot construct `YoutubePlayerController`; parent can; flag true restores today's behaviour.
5. Play Console: with A in place, ads declaration can be answered "No" **only if** no other ad source exists (verified: no ad SDKs in `pubspec.yaml`), and parent-mode YouTube playback is assessed separately by the owner.

## 4. Owner decisions needed
1. Approve A (and the default-off switch) or choose another option.
2. Whether earned video minutes should still accrue while YouTube playback is unavailable to children.
3. Whether to start licensing/hosting content (B).
