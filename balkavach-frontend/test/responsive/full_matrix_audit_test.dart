import 'package:balkavach_app/features/approvals/presentation/approvals_screen.dart';
import 'package:balkavach_app/features/authentication/domain/session.dart';
import 'package:balkavach_app/features/authentication/presentation/email_verification_screen.dart';
import 'package:balkavach_app/features/authentication/presentation/forgot_password_dialog.dart';
import 'package:balkavach_app/features/authentication/presentation/forgot_password_screen.dart';
import 'package:balkavach_app/features/authentication/presentation/login_code_screen.dart';
import 'package:balkavach_app/features/child_profile/presentation/child_watch_history_screen.dart';
import 'package:balkavach_app/features/companion/presentation/panda_chat_access_screen.dart';
import 'package:balkavach_app/features/companion/presentation/panda_talk_sheet.dart';
import 'package:balkavach_app/features/companion/presentation/panda_voice_consent_screen.dart';
import 'package:balkavach_app/features/learning/data/learning_repository.dart';
import 'package:balkavach_app/features/learning/data/video_feed_repository.dart';
import 'package:balkavach_app/features/learning/data/video_playback_controller.dart';
import 'package:balkavach_app/features/learning/presentation/learning_hub_screen.dart';
import 'package:balkavach_app/features/learning/presentation/video_lock_screen.dart';
import 'package:balkavach_app/features/learning/presentation/video_player_screen.dart';
import 'package:balkavach_app/features/missions/presentation/child_shell.dart';
import 'package:balkavach_app/features/notifications/domain/notification_category.dart';
import 'package:balkavach_app/features/notifications/presentation/notification_center_screen.dart';
import 'package:balkavach_app/features/notifications/presentation/notification_settings_screen.dart';
import 'package:balkavach_app/features/parent_dashboard/presentation/child_activity_screen.dart';
import 'package:balkavach_app/features/parent_dashboard/presentation/create_mission_screen.dart';
import 'package:balkavach_app/features/progress/presentation/streak_screen.dart';
import 'package:balkavach_app/features/quizzes/data/quiz_repository.dart';
import 'package:balkavach_app/features/quizzes/presentation/quiz_intro_screen.dart';
import 'package:balkavach_app/features/quizzes/presentation/quiz_result_screen.dart';
import 'package:balkavach_app/features/quizzes/presentation/quiz_take_screen.dart';
import 'package:balkavach_app/features/settings/presentation/help_support_screen.dart';
import 'package:balkavach_app/features/sharing/presentation/invite_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_backend.dart';
import '../helpers/fake_video_players.dart';
import '../helpers/fixtures.dart';
import '../helpers/harness.dart';

/// Complete 12-configuration responsive matrix from the Android audit brief.
const _matrix = <(String, Size)>[
  ('compact_phone_320x568', Size(320, 568)),
  ('small_phone_320x720', Size(320, 720)),
  ('standard_phone_360x800', Size(360, 800)),
  ('standard_phone_375x812', Size(375, 812)),
  ('standard_phone_393x852', Size(393, 852)),
  ('modern_phone_412x915', Size(412, 915)),
  ('large_phone_432x960', Size(432, 960)),
  ('large_phone_480x1000', Size(480, 1000)),
  ('landscape_phone_800x360', Size(800, 360)),
  ('small_tablet_600x960', Size(600, 960)),
  ('tablet_768x1024', Size(768, 1024)),
  ('large_tablet_1024x1366', Size(1024, 1366)),
];

class _ScreenCase {
  const _ScreenCase(this.name, this.build, {this.session});

  final String name;
  final Widget Function() build;
  final Session? Function()? session;
}

final _learningItemWithStream = LearningItem.fromJson(<String, Object?>{
  'id': 'learn-stream-1',
  'title': 'Counting Colours and Numbers With Friendly Jungle Animals',
  'description': 'A long educational video description for responsive testing.',
  'content_type': 'video',
  'category_id': null,
  'language_code': 'en',
  'content_url': 'https://cdn.example.com/videos/counting.mp4',
  'thumbnail_url': null,
  'video_id': null,
  'collection_id': null,
  'requires_entitlement': false,
  'is_active': true,
});

final _quizResultFixture = QuizResult.fromJson(<String, Object?>{
  'attempt_id': 'attempt-1',
  'quiz_id': 'quiz-1',
  'quiz_title': 'Solar System & Planets Adventure Quiz',
  'score_percent': 80,
  'correct_count': 4,
  'incorrect_count': 1,
  'total_questions': 5,
  'passed': true,
  'pass_percent': 60,
  'stars_awarded': 20,
  'xp_awarded': 30,
  'can_retry': true,
  'review': <Object?>[],
});

final _cases = <_ScreenCase>[
  _ScreenCase(
    'email_verification',
    () => const EmailVerificationScreen(email: 'parent.long.name@example.com'),
  ),
  _ScreenCase(
    'login_code',
    () => const LoginCodeScreen(initialEmail: 'parent.long.name@example.com'),
  ),
  _ScreenCase(
    'forgot_password',
    () => const ForgotPasswordScreen(
      initialEmail: 'parent.long.name@example.com',
    ),
  ),
  _ScreenCase(
    'edit_mission',
    () => const EditMissionScreen(taskId: Fx.taskId),
    session: Fx.parentSession,
  ),
  _ScreenCase(
    'child_watch_history',
    () => const ChildWatchHistoryScreen(childId: Fx.childId),
    session: Fx.parentSession,
  ),
  _ScreenCase(
    'child_activity',
    () => const ChildActivityScreen(initialChildId: Fx.childId),
    session: Fx.parentSession,
  ),
  _ScreenCase(
    'notification_settings',
    () => const NotificationSettingsScreen(),
    session: Fx.parentSession,
  ),
  _ScreenCase(
    'panda_voice_consent',
    () => const PandaVoiceConsentScreen(),
    session: Fx.parentSession,
  ),
  _ScreenCase(
    'panda_chat_access',
    () => const PandaChatAccessScreen(),
    session: Fx.parentSession,
  ),
  _ScreenCase(
    'help_support',
    () => const HelpSupportScreen(),
    session: Fx.parentSession,
  ),
  _ScreenCase(
    'invite',
    () => const InviteScreen(),
    session: Fx.parentSession,
  ),
  _ScreenCase(
    'notification_center_parent',
    () => const NotificationCenterScreen(audience: NotificationAudience.parent),
    session: Fx.parentSession,
  ),
  _ScreenCase(
    'notification_center_child',
    () => const NotificationCenterScreen(audience: NotificationAudience.child),
    session: Fx.childSession,
  ),
  _ScreenCase(
    'learning_hub_videos',
    () => const ChildShell(
      location: '/child/learn',
      child: LearningHubScreen(initialTab: 'videos'),
    ),
    session: Fx.childSession,
  ),
  _ScreenCase(
    'learning_hub_quizzes',
    () => const ChildShell(
      location: '/child/learn',
      child: LearningHubScreen(initialTab: 'quizzes'),
    ),
    session: Fx.childSession,
  ),
  _ScreenCase(
    'learning_hub_shorts',
    () => const ChildShell(
      location: '/child/learn',
      child: LearningHubScreen(initialTab: 'shorts'),
    ),
    session: Fx.childSession,
  ),
  _ScreenCase(
    'quiz_intro',
    () => const QuizIntroScreen(quizId: 'quiz-1'),
    session: Fx.childSession,
  ),
  _ScreenCase(
    'quiz_take',
    () => const QuizTakeScreen(quizId: 'quiz-1'),
    session: Fx.childSession,
  ),
  _ScreenCase(
    'quiz_result',
    () => QuizResultScreen(
      attemptId: 'attempt-1',
      result: _quizResultFixture,
    ),
    session: Fx.childSession,
  ),
  _ScreenCase(
    'streak',
    () => const StreakScreen(childId: Fx.childId),
    session: Fx.childSession,
  ),
  _ScreenCase(
    'video_lock',
    () => VideoLockScreen(
      allowance: VideoAllowance.fromJson(Fx.allowance(remaining: 0)),
    ),
    session: Fx.childSession,
  ),
  _ScreenCase(
    'video_player_error',
    () => VideoPlayerScreen(item: _learningItemWithStream),
    session: Fx.childSession,
  ),
  _ScreenCase(
    'panda_talk_sheet',
    () => const Scaffold(body: SafeArea(child: PandaTalkSheet())),
    session: Fx.childSession,
  ),
];

Future<Harness> _buildHarness(Session? session) async {
  final h = await Harness.create(session: session, prefs: onboardedPrefs);
  h.backend
    ..reply('GET', '/api/v1/videos/feed', <Object?>[])
    ..reply('GET', '/api/v1/videos/shorts', <Object?>[])
    ..reply('GET', '/api/v1/videos/watch-history/continue-watching', <Object?>[])
    ..reply('GET', '/api/v1/video-access/allowance', Fx.allowance())
    ..reply(
      'GET',
      '/api/v1/families/${Fx.familyId}/children/${Fx.childId}/video-history',
      <Object?>[],
    )
    ..reply(
      'GET',
      '/api/v1/families/${Fx.familyId}/children/${Fx.childId}/video-summary',
      {
        'child_id': Fx.childId,
        'remaining_seconds': 900,
        'consumed_today_seconds': 300,
        'total_earned_today_seconds': 1200,
        'daily_limit_seconds': 3600,
        'recent_videos': <Object?>[],
      },
    )
    ..reply('GET', '/api/v1/families/${Fx.familyId}/activities', <Object?>[])
    ..reply('GET', '/api/v1/settings/me', Fx.userSettings())
    ..reply('GET', '/api/v1/settings/families/${Fx.familyId}', {
      'family_id': Fx.familyId,
      'default_language': 'en',
      'mission_settings': {'timezone': 'Asia/Kolkata'},
      'reward_settings': <String, Object?>{},
      'video_settings': <String, Object?>{},
      'updated_at': null,
    })
    ..reply(
      'GET',
      '/api/v1/settings/families/${Fx.familyId}/children/${Fx.childId}/panda-voice-consent',
      {'child_id': Fx.childId, 'granted': false, 'consent_version': '2026-10'},
    )
    ..reply(
      'GET',
      '/api/v1/settings/families/${Fx.familyId}/panda-chat-access',
      [
        {'child_id': Fx.childId, 'status': 'pending'},
      ],
    )
    ..reply('GET', '/api/v1/progress/children/${Fx.childId}/streak', {
      'child_id': Fx.childId,
      'current_streak': 4,
      'longest_streak': 9,
      'grace_active': false,
      'grace_expires_at': null,
      'last_activity_date': '2026-10-12',
    })
    ..reply('GET', '/api/v1/quizzes', [
      {
        'id': 'quiz-1',
        'title': 'Solar System & Planets Adventure Quiz',
        'description': 'Test your knowledge of the eight planets!',
        'question_count': 2,
        'pass_percent': 60,
        'star_reward': 20,
        'xp_reward': 30,
        'status': 'pending',
        'can_start': true,
        'retake_allowed': true,
      },
    ])
    ..reply('GET', '/api/v1/quizzes/quiz-1', {
      'id': 'quiz-1',
      'title': 'Solar System & Planets Adventure Quiz',
      'description': 'Test your knowledge of the eight planets!',
      'question_count': 2,
      'pass_percent': 60,
      'star_reward': 20,
      'xp_reward': 30,
      'status': 'pending',
      'can_start': true,
      'retake_allowed': true,
    })
    ..reply('GET', '/api/v1/quizzes/history/mine', <Object?>[])
    ..reply('POST', '/api/v1/quizzes/quiz-1/attempts', {
      'attempt_id': 'attempt-1',
      'quiz_id': 'quiz-1',
      'title': 'Solar System & Planets Adventure Quiz',
      'questions': [
        {
          'id': 'q1',
          'prompt': 'Which planet is closest to the Sun?',
          'question_type': 'single',
          'options': [
            {'id': 'o1', 'text': 'Mercury'},
            {'id': 'o2', 'text': 'Mars'},
          ],
        },
      ],
    });
  return h;
}

Future<void> _renderCase(
  WidgetTester tester,
  _ScreenCase c, {
  required Size size,
  double textScale = 1.0,
  Locale locale = const Locale('en'),
}) async {
  final session = c.session?.call();
  final h = await _buildHarness(session);
  final playback = PlaybackRegistry()
    ..failUrlsContaining = 'counting'
    ..aspect = 16 / 9;
  await pumpScreen(
    tester,
    c.build(),
    overrides: [
      ...h.overrides,
      videoPlaybackControllerFactoryProvider.overrideWithValue(playback.create),
    ],
    size: size,
    textScale: textScale,
    locale: locale,
  );
  expect(tester.takeException(), isNull);
}

void main() {
  for (final c in _cases) {
    group('Matrix: ${c.name}', () {
      for (final (label, size) in _matrix) {
        testWidgets('$label @ 1.0x', (tester) async {
          await _renderCase(tester, c, size: size);
        });
      }
      testWidgets('320x568 @ 2.0x text', (tester) async {
        await _renderCase(
          tester,
          c,
          size: const Size(320, 568),
          textScale: 2.0,
        );
      });
      testWidgets('800x360 landscape @ 2.0x text', (tester) async {
        await _renderCase(
          tester,
          c,
          size: const Size(800, 360),
          textScale: 2.0,
        );
      });
      for (final locale in const [Locale('hi'), Locale('gu')]) {
        testWidgets('320x568 in ${locale.languageCode}', (tester) async {
          await _renderCase(
            tester,
            c,
            size: const Size(320, 568),
            locale: locale,
          );
        });
      }
    });
  }

  group('Dialogs with keyboard & 2x text scale', () {
    testWidgets('forgot password dialog fits on 320x568 with keyboard & 2.0x', (
      tester,
    ) async {
      final h = await _buildHarness(null);
      await pumpScreen(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => Consumer(
              builder: (context, ref, _) => Center(
                child: ElevatedButton(
                  onPressed: () => showForgotPasswordDialog(context, ref),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
        overrides: h.overrides,
        size: const Size(320, 568),
        textScale: 2.0,
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('approvals note dialog fits on 800x360 landscape with keyboard', (
      tester,
    ) async {
      final h = await _buildHarness(Fx.parentSession());
      h.backend
        ..on('GET', '/api/v1/reviews/submissions', (req) {
          final statuses =
              req.uri.queryParametersAll['status'] ?? const <String>[];
          if (statuses.contains('pending')) {
            return FakeReply(200, [Fx.submission()]);
          }
          return const FakeReply(200, <Object?>[]);
        })
        ..reply('GET', '/api/v1/redemptions', <Object?>[]);
      await pumpScreen(
        tester,
        const ApprovalsScreen(),
        overrides: h.overrides,
        size: const Size(800, 360),
        textScale: 1.5,
      );
      final retryBtn = find.byKey(const Key('review.retry'));
      await tester.scrollUntilVisible(
        retryBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(retryBtn.first);
      await tester.pumpAndSettle();
      await tester.tap(retryBtn.first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('review.note')), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 180);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
