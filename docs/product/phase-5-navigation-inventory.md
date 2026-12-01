# Phase 5 — Navigation Inventory (Parent Mode and Child Mode)

- **Date:** 2026-11-30
- **Type:** Read-only audit. No code changed.
- **Git state at audit:** `main` @ `ff8e3ad`, working tree clean.
- **Source of truth:** `balkavach-frontend/lib/core/routing/app_router.dart`, `app_routes.dart`, `route_guard.dart` and the screens they build. Screenshots and older docs were not used as evidence.
- **Status keys:** **Functional** = wired to real routes/APIs · **Conditional** = shown or usable only under a stated condition · **Unmounted** = code exists but no screen shows it · **Unavailable** = not in the app.

## 0. How modes work (affects every tour decision)

| Fact | Evidence |
|---|---|
| Mode = the signed-in session's role. `Session.isParent` → `/parent/**`; `Session.isChild` (role child **and** `childId`) → `/child/**`. The router redirect forces each role into its own area; `/streak` is the only shared route. | `route_guard.dart:33-54`, `session.dart:117-118` |
| A parent can switch the **same device** into Child Mode: "Start child mode" → confirm dialog → `SessionController.startChildMode(childId)` swaps the parent session for the child's. | `child_mode_launcher.dart`, `parent_home_screen.dart` `_ChildCardState` |
| Leaving Child Mode requires the **Parent Gate** (`/child/parent-gate`, `ParentModeScreen`): parent email + password verified by the server. | `child_shell.dart` `ParentGateButton`, `app_router.dart` `parent-gate` |
| A child can also sign in on their own device with a parent-created username/password or a one-time **link code**. | `child_login_screen.dart` keys `child.login.*` |
| Parents must accept the current consent version before reaching `/parent`. | `route_guard.dart:43-47` |
| Parent Mode has **no bottom navigation**. It is a single dashboard with app-bar actions and pushed screens. | `parent_home_screen.dart` |
| Child Mode is a `ShellRoute` (`ChildShell`) with a 5-item **NavigationBar** on phones/tablets and a **NavigationRail** when `WindowSize.expanded`. | `child_shell.dart` |
| State management: Riverpod 3 (`flutter_riverpod`); routing: `go_router` 18; device prefs: `AppPreferences` over SharedPreferences. | `pubspec.yaml`, `core/storage/app_preferences.dart` |

---

## Part A1 — Parent Mode

### A1.1 Parent Hub (dashboard) — `/parent`, `ParentHomeScreen`

App-bar title: "Parent Hub" (`l10n.parentHubTitle`).

| # | Visible label | Icon | Route / class | Purpose / on tap | Prerequisites / restrictions | Status | Selector |
|---|---|---|---|---|---|---|---|
| P-1 | Notifications (tooltip), unread badge | `notifications_none_rounded` + `Badge` | `Navigator.push` → `NotificationCenterScreen(audience: parent)` (not a GoRoute) | Opens parent notification centre (see §A3) | Signed-in parent | Functional | `Key('notifications.bell')` |
| P-2 | Settings (tooltip) | `settings_outlined` | `/parent/settings` → `ParentSettingsScreen` | Account, preferences, Panda permissions, help, delete account | — | Functional | `Key('parent.settings')` |
| P-3 | Sign out (tooltip `parentSignOut`) | `logout_rounded` | — | Signs out immediately (no confirmation) → router sends to `/role` | — | Functional | **No key** (needs `Key('parent.signOut')` for a tour) |
| P-4 | "Hi, {name}" greeting | — | — | Display only | Session present | Functional | none |
| P-5 | Create family card: Family name field + Create button | — | `currentFamilyProvider.notifier.create` | First-run: creates the family. **Replaces the whole dashboard** until a family exists | Shown only when the parent has no family | Conditional | `Key('family.name')`, `Key('family.create')` |
| P-6 | Consent sync warning | `sync_problem_rounded` | — | Inline notice when consent could not be recorded on the server | Only on sync error | Conditional | none |
| P-7 | Approvals tile, subtitle "N pending" | `fact_check_rounded` | `/parent/approvals` → `ApprovalsScreen` | Review mission submissions: view proof, approve, ask to retry, decline, add note | Family exists | Functional | `Key('parent.approvals')` |
| P-8 | Rewards tile, subtitle "N requests" | `redeem_rounded` | `/parent/rewards` → `ParentRewardsScreen` | Requests / Catalogue / History tabs; approve, decline, fulfil, refund; add/edit/remove rewards | Family exists | Functional | `Key('parent.rewards')` |
| P-9 | Reports tile (`reportsChartTitle`) | `insights_rounded` | `/parent/reports` → `WeeklyReportScreen` | Weekly report per child: week navigation, categories, streak banner (→ `/streak`), share, copy | Family exists; empty state links to Add child | Functional | `Key('parent.reports')` |
| P-10 | Children section header + "Add child" | `family_restroom_rounded`, `person_add_alt_1_rounded` | `/parent/children/new` → `CreateChildScreen` | Create a child profile | Family exists | Functional | `Key('children.add')` |
| P-11 | Child card (avatar, name, chevron) | avatar | `/parent/children/:childId` → `ChildProfileScreen` | Child management (see §A1.3) | ≥1 child | Conditional | card has no key; semantics `childOpenProfile(name)` |
| P-12 | "Start child mode" on each child card | `rocket_launch_rounded` | Confirm dialog → session swap → `/child` | Hands the device to the child | ≥1 child | Conditional | `Key('child.start.<childId>')` |
| P-13 | Missions section header + "New mission" | `rocket_launch_outlined`, `add_rounded` | `/parent/missions/new` → `CreateMissionScreen` | Create a custom mission (ideas, title, description, category, assignee or everyone, due date, stars, XP, video-time reward, optional required video + minutes) | Family exists | Functional | `Key('missions.new')` |
| P-14 | Mission tile (title, assignee, StarPill) | chevron | `/parent/missions/:taskId/edit` → `EditMissionScreen` | Edit / remove mission | ≥1 mission | Conditional | `Key('mission.tile.<id>')` |
| P-15 | Show more | `expand_more_rounded` | local state | Shows missions beyond the first 20 | >20 missions | Conditional | `Key('missions.showMore')` |
| P-16 | Pull to refresh | — | — | Reloads family and notifications | — | Functional | — |

### A1.2 Parent Settings — `/parent/settings`, `ParentSettingsScreen`

| Label | Icon | Target | Behaviour | Condition | Status | Selector |
|---|---|---|---|---|---|---|
| Family account card (family name, primary admin, linked children, Add child) | — | Add → `/parent/children/new`; child row → `/parent/children/:id` | Overview | Family exists for child rows | Functional | `Key('settings.addChild')` |
| Safety: "Parent approval" — "Always on" chip | `verified_user_rounded` | — | Informational; not a toggle | — | Functional (display) | none |
| Language | `translate_rounded` | dialog | Change app language (en/hi/gu) | — | Functional | `Key('settings.language')`, `settings.language.<code>` |
| Time zone | `public_rounded` | dialog | Family time zone; "use device" | Family exists | Functional | `Key('settings.timezone')` |
| Push notifications switch | `notifications_active_rounded` | — | Server-side push on/off | Settings loaded | Functional | `Key('settings.push')` |
| Notification preferences | `tune_rounded` | `/parent/settings/notifications` → `NotificationSettingsScreen` | Per-category toggles, quiet hours (start/end/overnight/zone) | Family exists | Functional | `Key('settings.notificationPreferences')` |
| Panda voice consent | `mic_rounded` | `/parent/settings/panda-voice` → `PandaVoiceConsentScreen` | Per-child consent switch with disclosure and confirm dialog (cloud speech recognition) | Family exists | Functional | `Key('settings.pandaVoiceConsent')` |
| Panda chat access | `chat_bubble_outline_rounded` | `/parent/settings/panda-chat` → `PandaChatAccessScreen` | Per-child approve / reject / revoke Panda chat | Family exists | Functional | `Key('settings.pandaChatAccess')` |
| Email (info row) | `mail_outline_rounded` | — | Display only | — | Functional (display) | `Key('settings.email')` |
| Safety card (4 points) | `health_and_safety_outlined` | — | Informational | — | Functional (display) | `Key('settings.safety')` |
| Invite / share app | `group_add_rounded` | `Navigator.push` → `InviteScreen` | Share the app link | — | Functional | `Key('settings.invite')` |
| Help & Support | `help_outline_rounded` | `/parent/settings/help` → `HelpSupportScreen` | 7 localized FAQs + support email | — | Functional (**content issue, see §A4**) | `Key('settings.help')` |
| Privacy card (consent records active/revoked) | `shield_outlined` | — | Lists consent records | Family exists | Functional | none |
| Delete account | `delete_forever_outlined` | confirm flow | Account deletion | — | Functional | `Key('settings.deleteAccount')` |
| Log out | `logout_rounded` | — | Sign out | — | Functional | `Key('settings.logout')` |

### A1.3 Child profile (parent view) — `/parent/children/:childId`, `ChildProfileScreen`

Edit sheet (`profile.edit` → `edit.name`, `edit.save`); level and star pills; **Activity history** (`profile.activity` → `/parent/reports?child=`); **Video history** (`profile.videoHistory` → `/parent/children/:id/watch-history`, with `ParentVideoSummaryCard`); **Start child mode** (`profile.childMode`); **Child sign-in details** dialog (`profile.credentials` → `credentials.username/password/save`; password is viewable, see legal inventory row 4); **Link code** card (`parent.link.generate`, `parent.link.code`, `parent.link.copy`); achievements section; quiz history section; sibling cards; Add another child (`profile.addChild`); **Devices** (`profile.devices` → confirm → sign out child devices); **Remove child** (`profile.remove` → password → `profile.remove.confirm`). All functional.

### A1.4 Parent-side Panda entry points

Parents **cannot talk to Panda**. Parent Panda entry points are permission screens only: Panda voice consent and Panda chat access (both under Settings → Preferences, §A1.2).

### A1.5 Parent features — not present

No bottom navigation, no floating action button, no parent video-time limit editor screen (allowance is server-driven; per-mission video reward is set in the mission form), no screen-time / app-blocking / location / message-monitoring features. **Interests management is unmounted**: `ParentChildInterestsCard` exists in `child_interests_and_link_cards.dart` but no screen builds it.

---

## Part A2 — Child Mode

### A2.1 Shell — `ChildShell` (wraps all tab routes)

App bar: brand title for the current tab, then **three actions in this order**:

| # | Label | Icon | Behaviour | Condition | Status | Selector |
|---|---|---|---|---|---|---|
| C-A1 | "Talk to Panda" (tooltip/semantics `pandaTalkOpen`) | Panda image + small `mic_rounded` badge | Opens `PandaTalkSheet` modal bottom sheet (see §A3.2) | Always visible in child shell | Functional; chat is Conditional | `Key('panda.talk.open')` |
| C-A2 | Notifications (tooltip), unread badge | `notifications_none_rounded` | Pushes `NotificationCenterScreen(audience: child)` | — | Functional | `Key('notifications.bell')` |
| C-A3 | "Parent Gate" pill, or lock icon button when usable width ÷ text scale < 420 | `lock_outline_rounded` | Push `/child/parent-gate` → parent email+password → returns to Parent Mode | — | Functional | `Key('parentGate')` |

**Bottom navigation (phones/tablets) / NavigationRail (expanded windows)** — destinations have **no keys** today:

| Index | Label (`l10n`) | Icon (unselected / selected) | Route | Screen | Status |
|---|---|---|---|---|---|
| 0 | Home (`navHome`); app-bar title `watchTitle` | `home_outlined` / `home_rounded` | `/child` | `WatchHomeScreen` | Functional |
| 1 | Missions (`navMissions`) | `rocket_launch_outlined` / `_rounded` | `/child/missions` | `MissionsScreen` | Functional |
| 2 | Rewards (`navRewards`) | `stars_outlined` / `stars_rounded` | `/child/rewards` | `RewardsScreen` | Functional |
| 3 | Garden (`navGarden`) | `local_florist_outlined` / `_rounded` | `/child/garden` | `GardenScreen` | Functional |
| 4 | Profile (`navProfile`) | `person_outline_rounded` / `person_rounded` | `/child/profile` | `ChildHomeProfileScreen` | Functional |

Note: `/child/learn` lives in the shell but is not a tab, so **Home stays highlighted** while the Learning Hub is open (`_index` falls back to 0). The `MissionApprovalCelebrator` wraps the shell and can open a celebration over any tab (relevant to tour timing).

### A2.2 Home — `/child`, `WatchHomeScreen`

| Element | Behaviour | Condition | Selector |
|---|---|---|---|
| Heading | Display | — | none |
| **Video time card**: "{m}m video time left today" or "Video time locked" (+ hint) | Shows server allowance | Allowance loaded (`maybeWhen` → hidden otherwise) | `Key('watch.allowance.card')` |
| **Learning Hub entry**: three tiles Videos / Quizzes / Shorts | `context.push(/child/learn?tab=videos|quizzes|shorts)` | Always shown | `Key('watch.learnHub')` (container); tiles have no own keys |
| Continue watching row | Opens `/child/watch` with `VideoLaunch` after `ensureVideoAllowance` | Has continue items | none |
| Shorts section + "See all" | Opens `/child/shorts` full-screen player (server re-checks allowance) | Shorts present | `watch.shorts.header`, `watch.shorts.seeAll`, `watch.shorts.row` |
| Videos section (paged) | Opens `/child/watch` detail player; locked cards show lock | Videos present | `watch.videos.header`, `watch.video.locked` |
| "Picked for you" + "Open Learn" | Curated items; Open Learn → `/child/learn` | Curated videos present | `watch.picked.header`, `watch.openLearn` |
| Empty state + "Go to missions" | `context.go(/child/missions)` | No shorts, videos or picks | `watch.empty`, `watch.toMissions` |

Players (`ShortsFeedScreen`, `VideoDetailPlayerScreen`, `YouTubePlayerScreen`) cover the shell, use the official YouTube embed for YouTube items, and show the notice **"Videos from YouTube play in YouTube's own player and may show ads."** (`videoFeedAdsNotice`). When time is exhausted, `ensureVideoAllowance` shows the video lock screen with a `PandaBubble`.

### A2.3 Learning Hub — `/child/learn?tab=`, `LearningHubScreen`

Tabs: **Videos** (`hub.tab.videos`, `VideoFeedList` + curated picks) · **Quizzes** (`hub.tab.quizzes`, `QuizzesTab`: server quizzes with completion status → `/child/quizzes/:id` intro → `take` → `result/:attemptId`) · **Shorts** (`hub.tab.shorts`, grid → Shorts player). Curated item detail: `/child/learn/:itemId` (`LearningDetailScreen`), play: `/child/learn/:itemId/play`. **`StoriesTab` is unmounted** (class exists, the hub builds only three tabs).

### A2.4 Missions — `/child/missions`, `MissionsScreen`

Header with today's done/stars/XP (`missions.header`, `missions.today.done|stars|xp`) and a non-interactive-route `PandaCompanion` (tap shows another line); **Unfinished missions** (`missions.unfinished`, Continue → mission); **Today's choices** (three daily missions, each startable; `missions.today`, `missions.choice.start.<id>`, `missions.choice.open.<id>`); filter chips **For you / Completed** (`missions.forYou`, `missions.completed`); mission cards (`mission.<id>`).

Mission flow (screens cover the shell): **Detail** `/child/missions/:taskId` (`mission.start`; required-video block `mission.video.requirement|choose|progress|complete`; PandaCompanion) → **Submit** `/submit` (note `submit.note`; photo by camera `submit.photo.camera` or gallery `submit.photo.gallery`, preview/remove; `submit.button`) → **Waiting** `/waiting` (`waiting.title`, `waiting.check`; PandaCompanion). Stars, XP and video time are granted only when a parent approves.

### A2.5 Rewards — `/child/rewards`, `RewardsScreen`

Star vault card with **Share** (`rewards.share`, opens the OS share sheet with a text containing the child's display name, star balance, streak and badge count); reward catalogue (`reward.<id>`, "Need N more" `reward.need` / "Ask" `reward.ask` → confirm `reward.confirm`); my requests with cancel (`reward.cancel.<id>`); "shop not ready" state; **Badges** section. Functional.

### A2.6 Garden — `/child/garden`, `GardenScreen`

Plant stage derived from missions approved in the last 7 days (presentation only; backend `garden_progress` not exposed), streak milestones, tip card, collection (`garden.collection`, `garden.item.<key>`). Watering/sunlight/decorations from the design are **not** implemented. Functional (display).

### A2.7 Profile — `/child/profile`, `ChildHomeProfileScreen`

Reuses `ChildDashboard`: greeting, stats dock, today card ("go to missions", next mission → detail), plus **Language** card (`profile.language`, `profile.language.<code>`). No help/guide entry exists in Child Mode today.

### A2.8 Streak — `/streak?childId=`

`StreakScreen` (shared route) reached from child streak notifications and the parent weekly report banner.

### A2.9 Child features — not present

No child settings beyond language; no child Help screen; no child chat with parents; no in-app purchases; **interests selection is unmounted** (`ChildInterestsCard` exists but is never built); Stories tab unmounted.

---

## Part A3 — Every notification and Panda entry point

### A3.1 Notifications

| Entry | Mode | What it does | Evidence |
|---|---|---|---|
| Bell `notifications.bell` (badge = unread, "99+" cap) | Parent app bar; Child shell app bar | Opens `NotificationCenterScreen` with category filter chips (All, Missions, Rewards, Videos, Streaks, Other: `notifications.filter.<name>`), **Mark all read** (`notifications.markAll`), item tap (`notifications.item.<id>`) | `notification_center_screen.dart` |
| Item tap → `locationFor()` | Child | Mission review types → `/child/missions/:taskId`; streaks → `/streak`; missions → `/child/missions`; `badge_unlocked` → `/child/profile`; other rewards → `/child/rewards`; **videos → `/child/watch`, which redirects to `/child` without a `VideoLaunch`** (lands on Home); else `/child` | `notification_category.dart` |
| Item tap → `locationFor()` | Parent | Missions → `/parent/approvals`; rewards → `/parent/rewards`; `parent_mode_locked` → `/parent/settings`; else `/parent` | same |
| OS push (FCM) tap | Both | `NotificationOpenCoordinator` routes with the same rules; only if Firebase initialised | `bootstrap.dart`, `notification_open_coordinator.dart` |
| Foreground push banner | Both | `flutter_local_notifications` channel `balkavach_missions` | `local_notifications.dart`, manifest |
| Push switch + Notification preferences | Parent Settings | Server push on/off; per-category toggles; quiet hours | §A1.2 |

### A3.2 Panda

| Entry | Mode | Behaviour | Gates |
|---|---|---|---|
| `PandaTalkButton` `panda.talk.open` | Child shell app bar (all tabs) | Bottom sheet `panda.talk.sheet`: greeting, status, reply bubble, suggestion chips (mission / joke / fact), text field `panda.talk.input` + send, **hold-to-talk** mic, stop, close `panda.talk.close` | **Chat** requires parent approval (`PandaChatAccess` status approved); otherwise `_ChatAccessPrompt` lets the child **ask** (pending / rejected / revoked messages). **Voice** requires mic permission (explained once per run: `panda.talk.micExplain`) and either an on-device recogniser or the parent's `panda_voice` consent. Replies come from the backend intent engine (not an LLM); typed/recognised text is not stored |
| `PandaCompanion` | Missions header, Mission detail, Mission waiting | Animated Panda with an authored line; **tap shows another line**; personalisation stays on device | none |
| `PandaBubble` | Video lock screen | Explains that video time is used up | shown when allowance is exhausted |
| Panda voice consent / Panda chat access | Parent Settings | Permission management | family exists |

---

## Part A4 — Findings that affect the tour, Help and the store listing

1. **Help FAQ states wrong video-time numbers.** `help_support_screen.dart` (en/hi/gu) says each approved mission grants **15 minutes (900 s)** and the free daily allowance is **zero**. The backend uses `MISSION_REWARD_ALLOWANCE_SECONDS = 225` and `FREE_DAILY_ALLOWANCE_SECONDS = 900` (`balkavach-backend/app/services/video_entitlement_service.py:44-45`; the inline comments there are also stale). The Help FAQ's "10 Stars, 15 XP" is also fixed text, while stars/XP are set per mission by the parent. **Owner decision required** before the App Guide reuses or links this copy. Not changed in this pass.
2. Child "videos" notifications land on Home, not on a video (route needs a `VideoLaunch`).
3. Missing stable keys needed by a tour: the 5 child navigation destinations (bar and rail), the parent Sign-out icon, the Learning Hub tiles, the parent child card.
4. Unmounted code: `ParentChildInterestsCard`, `ChildInterestsCard`, `StoriesTab`. The tour and listing must not mention interests or stories.
5. Child **Share** on Rewards sends the child's display name, stars, streak and badge count to whatever app the device's share sheet picks (parent-unmediated in Child Mode). Owner/legal awareness item; unchanged.
6. Parent Sign-out has no confirmation; Child Mode exit requires the Parent Gate.
