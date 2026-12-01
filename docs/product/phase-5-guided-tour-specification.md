# Phase 5 — Guided Tour and App Guide Specification

- **Date:** 2026-11-30 · **Status:** Specification for owner review. **Not implemented.**
- **Depends on:** `docs/product/phase-5-navigation-inventory.md` (every selector below is from that inventory; "NEW KEY" marks a `Key` that must be added, with no visual change).
- **Owner decision recorded (2026-11-30):** *welcome-first, optional tour*, separately for Parent Mode and Child Mode.

## 1. Agreed onboarding flow

```
First entry into a mode ──► Welcome sheet ──► [Start Tour] ──► step-by-step tour ──► Dashboard
                                         └──► [Maybe Later] ─────────────────────► Dashboard
Any time later: Help / App Guide ──► Replay tour (same mode only)
```

**Welcome content** (mode-aware body):

| | English (owner-approved text) | Hindi (draft, needs native review) | Gujarati (draft, needs native review) |
|---|---|---|---|
| Title | Welcome to BALKAVACH! 👋 | BALKAVACH में आपका स्वागत है! 👋 | BALKAVACH માં આપનું સ્વાગત છે! 👋 |
| Body | Let's help you get familiar with the app and its features. | आइए, ऐप और इसकी सुविधाओं से आपकी पहचान कराएँ। | ચાલો, તમને ઍપ અને તેની સુવિધાઓથી પરિચિત કરાવીએ. |
| Card title | Take a quick tour | एक छोटा टूर लें | નાનો ટૂર લો |
| Card body (Parent) | Learn about navigation, notifications, missions and Panda. | नेविगेशन, सूचनाएँ, मिशन और पांडा के बारे में जानें। | નેવિગેશન, સૂચનાઓ, મિશન અને પાંડા વિશે જાણો. |
| Card body (Child) | See where your missions, rewards, videos and Panda live. | देखो तुम्हारे मिशन, इनाम, वीडियो और पांडा कहाँ हैं। | જુઓ તમારા મિશન, ઇનામ, વીડિયો અને પાંડા ક્યાં છે. |
| Primary | Start Tour | टूर शुरू करें | ટૂર શરૂ કરો |
| Secondary | Maybe Later | बाद में | પછી |

The Child card body is a child-friendly variant of the approved Parent line. **Owner to confirm** it, or use the Parent line in both modes.

### 1.1 Rules (owner) → how the spec satisfies them

| Rule | Mechanism |
|---|---|
| Parent and Child progress independent | Separate keys per mode and per identity (§5) |
| Welcome only on first entry per mode | Shown only when state = `unseen` |
| Maybe Later never re-interrupts | Sets `dismissed`; nothing auto-shows again (only replay from App Guide) |
| Replay from Help / App Guide | §6 |
| Switching modes never shows the wrong tour | Tour bound to the session role at start; any session change aborts it (§7) |
| en / hi / gu | All strings in ARB files (§8) |
| Never block navigation | Welcome is dismissible (Maybe Later, system Back, drag-down); the tour can be skipped from every step; no route is gated |
| Explain every real nav item, notification action, extra button and Panda feature | Step tables below map 1:1 to the inventory |

## 2. Shared step behaviour

- **Next** advances; **Back** returns (hidden on the first step); **Skip tour** on every step ends the tour as `skipped`. **Done** on the last step sets `completed`.
- **System Back** during the tour = Skip (no confirmation; the tour must never trap the user).
- **Auto-skip a step** when its target is not in the current widget tree, not laid out, or off-screen and not scrollable into view. Never show a spotlight on empty space. Counter text ("3 of 9") counts only steps that will actually show.
- Tapping the highlighted element **does not trigger it** during the tour (avoids navigating away mid-tour). Each step's "Suggested action" is shown as text, not performed.
- Spotlight: dimmed scrim with a rounded cut-out around the target, plus a card placed above or below (whichever has more room). On expanded windows the card sits beside the NavigationRail target.

## 3. Parent Mode tour (`ParentHomeScreen`, `/parent`)

Starts only when `/parent` is the current top route and no dialog or sheet is open.

| # | Target (selector) | Title | Explanation | Suggested action | Skip when |
|---|---|---|---|---|---|
| P1 | `notifications.bell` | Notifications | Updates about mission submissions, reward requests and your account appear here. The badge shows how many are unread. You can filter by type and mark all as read. | Tap the bell any time to catch up. | never |
| P2 | `parent.settings` | Settings | Change the language and time zone, choose which notifications you get, set quiet hours, manage Panda permissions, invite family, find Help & App Guide, or delete your account. | Visit Settings once to review notifications and Panda permissions. | never |
| P3 | NEW KEY `parent.signOut` | Sign out | Signs you out of this device straight away. | — | never |
| P4 | `family.create` | Create your family | Name your family to start adding children and missions. | Enter a family name and tap Create. | a family exists (only P1–P3, P4, P11 run without a family) |
| P5 | `parent.approvals` | Approvals | When your child finishes a mission, review their photo or note here. Approve it, ask them to try again, or decline. Stars, XP and video time are given only after you approve. | Check here when you see a submission notification. | no family |
| P6 | `parent.rewards` | Rewards | Create rewards your child can ask for with stars. Approve or decline their requests, mark rewards as given, and see the history. | Add your first reward. | no family |
| P7 | `parent.reports` | Weekly reports | See each child's week: missions, categories and streaks. You can share or copy a report. | — | no family |
| P8 | `children.add` | Add a child | Create a profile for each child. From a child's profile you can set their sign-in details, create a one-time link code for their own device, see their video history and manage devices. | Add a child if you haven't yet. | no family |
| P9 | `child.start.<firstChildId>` | Start child mode | Hand this phone to your child. To come back, use **Parent Gate** and sign in with your email and password. | — | no children |
| P10 | `missions.new` | New mission | Create a mission: pick an idea or write your own, choose the child (or everyone), a due date, stars, XP and video-time reward. You can also require a video to be watched first. Your child also gets daily mission choices. | Create one mission now. | no family |
| P11 | `settings.help` *(described on the P2 target, see note)* | Help & App Guide | Replay this tour and read answers to common questions any time from **Settings → Help & Support**. | — | never |

**Panda in Parent Mode** is covered in P2's text ("manage Panda permissions"). Add one sentence to P2 or a separate P2b on the same `parent.settings` target: *"Panda chat access: your child can talk to Panda only after you approve. Panda voice consent: allow voice recognition for each child."* Parents have no Panda talk button; the tour must not imply one.

**Note on P11:** the tour stays on `/parent` and does not navigate. P11 re-highlights `parent.settings` and names the path. An optional Settings mini-tour is deferred (owner decision D-6).

## 4. Child Mode tour (`ChildShell` on `/child`)

Starts only when `/child` (Home tab) is the current top route, no Panda sheet or celebration is open, and the `MissionApprovalCelebrator` / `celebration_queue` is idle. Language: short sentences, second person, no parent-only information.

| # | Target | Title | Explanation (child-friendly) | Suggested action | Skip when |
|---|---|---|---|---|---|
| C1 | NEW KEY `child.nav.home` (bar or rail) | Home | Your videos live here. | — | never |
| C2 | `watch.allowance.card` | Video time | This shows how much video time you have left. Finish missions to earn more. | — | card not built (allowance not loaded) |
| C3 | `watch.learnHub` | Learn | Tap Videos, Quizzes or Shorts to learn something new. | Try a quiz! | never |
| C4 | NEW KEY `child.nav.missions` | Missions | Pick a mission, do it, then send a photo or a note. When a grown-up says yes, you get stars and video time. | Open Missions and choose one for today. | never |
| C5 | NEW KEY `child.nav.rewards` | Rewards | Use your stars to ask for rewards. Your badges are here too. | — | never |
| C6 | NEW KEY `child.nav.garden` | Garden | Your garden grows when you finish missions. | — | never |
| C7 | NEW KEY `child.nav.profile` | Profile | See your level and stars, and change the language. | — | never |
| C8 | `panda.talk.open` | Talk to Panda | Tap Panda to chat by typing or by holding the microphone. A grown-up may need to say yes first. | Say hi to Panda! | never |
| C9 | `notifications.bell` | Messages | The bell shows news, like when a mission is approved. | — | never |
| C10 | `parentGate` | Grown-ups only | This button is for grown-ups. | — | never |
| C11 | `child.nav.profile` (App Guide card, see §6) | See this again | You can watch this tour again from your Profile. | — | App Guide card not yet built |

Not in Child steps (deliberately): Parent Gate credentials, consent/permission screens, approval mechanics beyond "a grown-up says yes", exact minute values (server-driven, see inventory §A4.1), YouTube ads notice (shown in the players themselves).

**Mission completion and proof** are explained in C4. Optional one-time contextual tips on Mission detail (`mission.start`) and Submit (`submit.photo.camera`, `submit.button`) are deferred (owner decision D-7).

## 5. Completion state

Stored in `AppPreferences` (SharedPreferences, non-secret, device-local), using IDs only, never names:

| Key | Value |
|---|---|
| `guide.parent.v1.<parentUserId>` | `unseen` (absent) · `dismissed` · `inProgress` · `skipped` · `completed` |
| `guide.child.v1.<childProfileId>` | same |

- Per identity, so two parents on one phone, or a parent using Child Mode for two siblings, each get their own first-run welcome.
- `inProgress` found at startup (app killed mid-tour) is treated as `dismissed`: no auto-resume, no re-interrupt.
- `v1` lets a future major navigation change re-offer the welcome (owner decision D-4).
- Optional later: sync to the server so a reinstall doesn't re-show the welcome. Needs a backend change, out of scope.
- Android Auto Backup currently includes SharedPreferences (legal inventory §3). Tour flags are harmless there.

## 6. Help / App Guide (replay)

| Mode | Where | Content | Exists today? |
|---|---|---|---|
| Parent | `HelpSupportScreen` (`/parent/settings/help`): new "App Guide" card at the top, NEW KEY `help.appGuide.parentTour` | "Replay Parent tour" → `context.go('/parent')`, then start the tour | Screen exists; card is new |
| Child | `ChildHomeProfileScreen` (`/child/profile`): new "App Guide" card under Language, NEW KEY `profile.appGuide` | "Watch the tour again" → `context.go('/child')`, then start the tour | **New UI.** Child Mode has no Help screen today |

- The Parent Help screen offers **only** the Parent tour; the Child Profile offers **only** the Child tour (prevents cross-mode tours).
- Replay ignores stored state, and finishing it sets `completed` again.
- Do not surface the existing Help FAQ's video-minute numbers inside the guide until inventory finding A4.1 is resolved.

## 7. Route changes and app lifecycle

| Event | Behaviour |
|---|---|
| Route changes away from the tour's host route (notification tap, push open via `NotificationOpenCoordinator` → `router.go`, deep link, redirect) | Abort the tour silently and store `skipped` (no re-interrupt) |
| Session changes (parent → Start child mode, Parent Gate back to parent, sign-out, token expiry) | Abort immediately; never carry a tour across roles. Listen to `sessionControllerProvider` |
| Cold start from a notification or reset-password link | Don't show the welcome until the user is on the mode's home route with no modal on top |
| Dialog, bottom sheet or celebration opens (`showPandaCelebration`, consent dialogs, Panda sheet) | Welcome/tour waits; if a tour is active, pause and resume after it closes, re-measuring targets |
| App paused/resumed | Keep the current step; re-measure on resume (`WidgetsBindingObserver`) |
| Rotation / window resize / phone ↔ rail switch | Re-resolve the target by stable ID (bar and rail use the same `child.nav.*` IDs); reposition the card |
| Locale change mid-tour | Rebuild text; same step |
| Target disappears (list reload, empty state) | Skip to the next resolvable step |

## 8. Localization

- New ARB keys in `lib/l10n/app_en.arb` (template), `app_hi.arb`, `app_gu.arb`, prefixed `guideWelcome*`, `guideParentStep<N>Title/Body`, `guideChildStep<N>Title/Body`, `guideNext`, `guideBack`, `guideSkip`, `guideDone`, `guideStepCounter(current,total)`, `guideReplayParent`, `guideReplayChild`.
- Hindi and Gujarati step texts: translator drafts plus native review (the en text above is the source). Re-check card layout with Devanagari/Gujarati glyph heights and at text scale 1.3 / 2.0.

## 9. Accessibility

- Welcome and step cards are real routes/overlays with `Semantics(scopesRoute, namesRoute, explicitChildNodes)`; content behind is excluded (`BlockSemantics`), so TalkBack reads only the card.
- On each step: move focus to the card title and announce "Step N of M: title" (`SemanticsService.announce` with the active `TextDirection`).
- Every control ≥ 48×48 dp, visible focus, works with switch access and keyboard (`FocusTraversalGroup`).
- Respect `MediaQuery.disableAnimations` (no spotlight motion; instant transitions).
- Text scales to 2.0 without clipping (scrollable card, max 60 % of viewport height).
- Scrim contrast: the card meets WCAG AA. The cut-out ring is not the only cue, since the title names the element.

## 10. Recommended Flutter implementation (fits the existing architecture)

- **New feature folder** `lib/features/guide/` (presentation + domain), Riverpod, no new dependency:
  - `GuideStore`: methods on `AppPreferences` (§5).
  - `GuideController` (`Notifier`): state machine `idle → welcome → running(step) → done`, bound to `{role, identityId}` at start; listens to `sessionControllerProvider` and the GoRouter `routerDelegate` to abort.
  - `GuideTarget(id: 'parent.approvals', child: …)`: thin wrapper that registers a `GlobalKey` in a `guideTargetRegistryProvider`. Wrap the existing widgets **without changing their `Key`s** (the 100+ existing `Key('…')` values are used by tests).
  - `GuideOverlay`: `OverlayEntry` on the root navigator overlay with a `CustomPainter` scrim cut-out and a positioned card.
  - `parentTour` / `childTour`: const step lists (`id`, l10n getter, `skipWhen(Ref)` predicate).
  - Hosts: `ParentHomeScreen` and `ChildShell` request the welcome via a post-frame callback when state is `unseen` and the route is current.
- **Alternative:** the `showcaseview` package (mature, but adds a dependency and its own focus/semantics behaviour). Recommend in-house for lifecycle control and accessibility. Owner decision D-5.
- **Keys to add (no visual change):** `child.nav.home|missions|rewards|garden|profile` on both NavigationBar and NavigationRail destinations (the wrapper can be placed around the icon); `parent.signOut`; `help.appGuide.parentTour`; `profile.appGuide`.

## 11. Test plan (for the implementation phase)

Unit: state machine, per-identity keys, `inProgress → dismissed` on restart, abort on session/route change. Widget: welcome shows once per mode; Maybe Later never re-shows; each step resolves its target on compact (360×780), medium (tablet) and expanded (rail) sizes; skip-when predicates (no family, no children, allowance missing); system Back = skip; en/hi/gu golden or overflow checks at text scale 2.0; semantics announcements. Integration: parent → Start child mode shows the Child welcome (not the Parent one); Parent Gate return shows no welcome for an already-seen parent.

## 12. Owner decisions for this spec

| ID | Decision |
|---|---|
| D-1 | Approve Child welcome card body or reuse the Parent line |
| D-2 | Approve adding an "App Guide" card to Child Profile (new UI) and to Parent Help |
| D-3 | Fix the Help FAQ video-time/stars text (inventory A4.1) before or with this phase |
| D-4 | Re-offer the welcome after major navigation changes (`v2` key)? |
| D-5 | In-house overlay (recommended) vs `showcaseview` dependency |
| D-6 | Optional Settings mini-tour for parents |
| D-7 | Optional contextual tips on Mission detail / Submit |
| D-8 | Native-speaker review of hi/gu strings |
