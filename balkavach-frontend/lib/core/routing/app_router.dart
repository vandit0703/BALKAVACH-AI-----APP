import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/approvals/presentation/approvals_screen.dart';
import '../../features/authentication/presentation/child_login_screen.dart';
import '../../features/authentication/presentation/email_verification_screen.dart';
import '../../features/authentication/presentation/forgot_password_screen.dart';
import '../../features/authentication/presentation/login_code_screen.dart';
import '../../features/authentication/presentation/parent_auth_screen.dart';
import '../../features/authentication/presentation/parent_mode_screen.dart';
import '../../features/authentication/presentation/parent_pin_reset_screen.dart';
import '../../features/authentication/presentation/reset_password_screen.dart';
import '../../features/authentication/presentation/session_controller.dart';
import '../../features/child_profile/presentation/child_home_profile_screen.dart';
import '../../features/child_profile/presentation/child_profile_screen.dart';
import '../../features/child_profile/presentation/child_watch_history_screen.dart';
import '../../features/child_profile/presentation/create_child_screen.dart';
import '../../features/companion/presentation/panda_chat_access_screen.dart';
import '../../features/companion/presentation/panda_voice_consent_screen.dart';
import '../../features/garden/presentation/garden_screen.dart';
import '../../features/learning/data/learning_repository.dart';
import '../../features/learning/data/playable_video.dart';
import '../../features/learning/data/video_feed_repository.dart';
import '../../features/learning/presentation/learning_hub_screen.dart';
import '../../features/learning/presentation/learning_screen.dart';
import '../../features/learning/presentation/video_detail_player_screen.dart';
import '../../features/learning/presentation/video_feed_screen.dart';
import '../../features/learning/presentation/video_player_screen.dart';
import '../../features/learning/presentation/watch_home_screen.dart';
import '../../features/learning/presentation/youtube_player_screen.dart';
import '../../features/missions/presentation/child_shell.dart';
import '../../features/missions/presentation/mission_detail_screen.dart';
import '../../features/missions/presentation/mission_submit_screen.dart';
import '../../features/missions/presentation/mission_waiting_screen.dart';
import '../../features/missions/presentation/missions_screen.dart';
import '../../features/notifications/presentation/notification_settings_screen.dart';
import '../../features/onboarding/presentation/consent_screen.dart';
import '../../features/onboarding/presentation/onboarding_controller.dart';
import '../../features/onboarding/presentation/role_selection_screen.dart';
import '../../features/onboarding/presentation/splash_screen.dart';
import '../../features/onboarding/presentation/welcome_screen.dart';
import '../../features/parent_dashboard/presentation/child_activity_screen.dart';
import '../../features/parent_dashboard/presentation/create_mission_screen.dart';
import '../../features/parent_dashboard/presentation/parent_home_screen.dart';
import '../../features/progress/presentation/streak_screen.dart';
import '../../features/progress/presentation/weekly_report_screen.dart';
import '../../features/quizzes/data/quiz_repository.dart' show QuizResult;
import '../../features/quizzes/presentation/quiz_intro_screen.dart';
import '../../features/quizzes/presentation/quiz_result_screen.dart';
import '../../features/quizzes/presentation/quiz_take_screen.dart';
import '../../features/rewards/presentation/parent_rewards_screen.dart';
import '../../features/rewards/presentation/reward_form_screen.dart';
import '../../features/rewards/presentation/rewards_screen.dart';
import '../../features/settings/presentation/help_support_screen.dart';
import '../../features/settings/presentation/parent_settings_screen.dart';
import '../../shared/diag/video_diag.dart';
import 'app_routes.dart';
import 'route_guard.dart';

final _rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// Notifies [RouteAware] screens when a pushed [PageRoute] is popped back to
/// them (ignoring dialogs/bottom sheets, which are [PopupRoute]s).
final appRouteObserver = RouteObserver<PageRoute<dynamic>>();

/// Re-runs redirects whenever the session or onboarding state changes.
class _RouterRefresh extends ChangeNotifier {
  _RouterRefresh(Ref ref) {
    ref
      ..listen(sessionControllerProvider, (_, _) => notifyListeners())
      ..listen(onboardingControllerProvider, (_, _) => notifyListeners());
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh(ref);
  final router = GoRouter(
    navigatorKey: _rootKey,
    observers: [VideoDiagNavigatorObserver(), appRouteObserver],
    initialLocation: AppRoutes.splash,
    refreshListenable: refresh,
    redirect: (context, state) {
      final session = ref.read(sessionControllerProvider);
      return resolveRedirect(
        location: state.matchedLocation,
        sessionResolved: !session.isLoading || session.hasValue,
        onboarding: ref.read(onboardingControllerProvider),
        session: session.value,
      );
    },
    routes: [
      GoRoute(path: AppRoutes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(
        path: AppRoutes.welcome,
        builder: (_, _) => const WelcomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.consent,
        builder: (_, _) => const ConsentScreen(),
      ),
      GoRoute(
        path: AppRoutes.role,
        builder: (_, _) => const RoleSelectionScreen(),
      ),
      GoRoute(
        path: AppRoutes.childStart,
        redirect: (_, _) => AppRoutes.childLogin,
      ),
      GoRoute(
        path: AppRoutes.childLogin,
        builder: (_, _) => const ChildLoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.parentAuth,
        builder: (_, _) => const ParentAuthScreen(),
      ),
      GoRoute(
        path: AppRoutes.verifyEmail,
        builder: (_, state) => EmailVerificationScreen(
          email: state.uri.queryParameters['email'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.loginCode,
        builder: (_, state) => LoginCodeScreen(
          initialEmail: state.uri.queryParameters['email'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (_, state) => ForgotPasswordScreen(
          initialEmail: state.uri.queryParameters['email'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.resetParentPin,
        builder: (_, state) => ParentPinResetScreen(
          token: state.uri.queryParameters['token'],
        ),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        builder: (_, state) =>
            ResetPasswordScreen(token: state.uri.queryParameters['token']),
      ),
      GoRoute(
        path: AppRoutes.parentHome,
        builder: (_, _) => const ParentHomeScreen(),
        routes: [
          GoRoute(
            path: 'children/new',
            builder: (_, _) => const CreateChildScreen(),
          ),
          // After `children/new` so "new" is not read as an id.
          GoRoute(
            path: 'children/:childId',
            builder: (_, state) =>
                ChildProfileScreen(childId: state.pathParameters['childId']!),
            routes: [
              GoRoute(
                path: 'watch-history',
                builder: (_, state) => ChildWatchHistoryScreen(
                  childId: state.pathParameters['childId']!,
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'missions/new',
            builder: (_, _) => const CreateMissionScreen(),
          ),
          GoRoute(
            path: 'missions/:taskId/edit',
            builder: (_, state) =>
                EditMissionScreen(taskId: state.pathParameters['taskId']!),
          ),
          GoRoute(
            path: 'approvals',
            builder: (_, _) => const ApprovalsScreen(),
          ),
          GoRoute(
            path: 'reports',
            builder: (_, state) => WeeklyReportScreen(
              initialChildId: state.uri.queryParameters['child'],
            ),
          ),
          GoRoute(
            path: 'activity',
            builder: (_, state) => ChildActivityScreen(
              initialChildId: state.uri.queryParameters['childId'],
            ),
          ),
          GoRoute(
            path: 'settings',
            builder: (_, _) => const ParentSettingsScreen(),
            routes: [
              GoRoute(
                path: 'notifications',
                builder: (_, _) => const NotificationSettingsScreen(),
              ),
              GoRoute(
                path: 'panda-voice',
                builder: (_, _) => const PandaVoiceConsentScreen(),
              ),
              GoRoute(
                path: 'panda-chat',
                builder: (_, _) => const PandaChatAccessScreen(),
              ),
              GoRoute(
                path: 'help',
                builder: (_, _) => const HelpSupportScreen(),
              ),
            ],
          ),
          GoRoute(
            path: 'rewards',
            builder: (_, _) => const ParentRewardsScreen(),
            routes: [
              GoRoute(path: 'new', builder: (_, _) => const RewardFormScreen()),
              GoRoute(
                path: ':rewardId/edit',
                builder: (_, state) => RewardFormScreen(
                  rewardId: state.pathParameters['rewardId'],
                ),
              ),
            ],
          ),
        ],
      ),
      ShellRoute(
        builder: (context, state, child) =>
            ChildShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(
            path: AppRoutes.childHome,
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: WatchHomeScreen()),
            routes: [
              GoRoute(
                path: 'missions',
                pageBuilder: (_, _) =>
                    const NoTransitionPage(child: MissionsScreen()),
                routes: [
                  // Mission screens cover the shell (no bottom bar).
                  GoRoute(
                    path: ':taskId',
                    parentNavigatorKey: _rootKey,
                    builder: (_, state) => MissionDetailScreen(
                      taskId: state.pathParameters['taskId']!,
                    ),
                    routes: [
                      GoRoute(
                        path: 'submit',
                        parentNavigatorKey: _rootKey,
                        builder: (_, state) => MissionSubmitScreen(
                          taskId: state.pathParameters['taskId']!,
                        ),
                      ),
                      GoRoute(
                        path: 'waiting',
                        parentNavigatorKey: _rootKey,
                        builder: (_, state) => MissionWaitingScreen(
                          taskId: state.pathParameters['taskId']!,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              GoRoute(
                path: 'rewards',
                pageBuilder: (_, _) =>
                    const NoTransitionPage(child: RewardsScreen()),
              ),
              GoRoute(
                path: 'garden',
                pageBuilder: (_, _) =>
                    const NoTransitionPage(child: GardenScreen()),
              ),
              GoRoute(
                path: 'profile',
                pageBuilder: (_, _) =>
                    const NoTransitionPage(child: ChildHomeProfileScreen()),
              ),
              // Parent sign-in to leave child mode; covers the shell.
              GoRoute(
                path: 'parent-gate',
                parentNavigatorKey: _rootKey,
                builder: (_, _) => const ParentModeScreen(),
              ),
              // Players cover the shell (no bottom bar). Both need the
              // video list they were opened from; a bare deep link has
              // nothing approved to play and returns Home.
              GoRoute(
                path: 'shorts',
                parentNavigatorKey: _rootKey,
                builder: (_, state) => ShortsFeedScreen(
                  launch: state.extra is ShortsLaunch
                      ? state.extra! as ShortsLaunch
                      : const ShortsLaunch(),
                ),
              ),
              GoRoute(
                path: 'watch',
                parentNavigatorKey: _rootKey,
                redirect: (_, state) =>
                    state.extra is VideoLaunch ? null : AppRoutes.childHome,
                builder: (_, state) => VideoDetailPlayerScreen(
                  launch: state.extra! as VideoLaunch,
                ),
              ),
              GoRoute(
                path: 'videos',
                parentNavigatorKey: _rootKey,
                builder: (_, _) => const VideoFeedScreen(),
                routes: [
                  GoRoute(
                    path: 'play',
                    parentNavigatorKey: _rootKey,
                    // Only an approved YouTube item from the feed can play; a
                    // bare deep link has nothing to play.
                    redirect: (_, state) =>
                        state.extra is FeedVideo &&
                            (state.extra! as FeedVideo).isYouTube
                        ? null
                        : AppRoutes.childVideos,
                    builder: (_, state) =>
                        YouTubePlayerScreen(video: state.extra! as FeedVideo),
                  ),
                ],
              ),
              // Quiz screens cover the shell (no bottom bar). The result route
              // is declared first so "result" is never read as a quiz id.
              GoRoute(
                path: 'quizzes/result/:attemptId',
                parentNavigatorKey: _rootKey,
                builder: (_, state) => QuizResultScreen(
                  attemptId: state.pathParameters['attemptId']!,
                  result: state.extra is QuizResult
                      ? state.extra! as QuizResult
                      : null,
                ),
              ),
              GoRoute(
                path: 'quizzes/:quizId',
                parentNavigatorKey: _rootKey,
                builder: (_, state) =>
                    QuizIntroScreen(quizId: state.pathParameters['quizId']!),
                routes: [
                  GoRoute(
                    path: 'take',
                    parentNavigatorKey: _rootKey,
                    builder: (_, state) => QuizTakeScreen(
                      quizId: state.pathParameters['quizId']!,
                    ),
                  ),
                ],
              ),
              GoRoute(
                path: 'learn',
                pageBuilder: (_, state) => NoTransitionPage(
                  child: LearningHubScreen(
                    initialTab: state.uri.queryParameters['tab'] ?? 'videos',
                  ),
                ),
                routes: [
                  GoRoute(
                    path: ':itemId',
                    parentNavigatorKey: _rootKey,
                    // The list passes the item along; a deep link without it
                    // returns to the list.
                    redirect: (_, state) => state.extra is LearningItem
                        ? null
                        : AppRoutes.childLearn,
                    builder: (_, state) => LearningDetailScreen(
                      item: state.extra! as LearningItem,
                    ),
                    routes: [
                      GoRoute(
                        path: 'play',
                        parentNavigatorKey: _rootKey,
                        // Like the detail route, the item travels with the
                        // navigation; a bare deep link has nothing to play.
                        redirect: (_, state) => state.extra is LearningItem
                            ? null
                            : AppRoutes.childLearn,
                        // A YouTube link is a web page, not a media stream:
                        // it plays in the official embed, everything else in
                        // the native player.
                        builder: (_, state) {
                          final item = state.extra! as LearningItem;
                          return item.isYouTubeEmbeddable
                              ? YouTubePlayerScreen.curated(item: item)
                              : VideoPlayerScreen(item: item);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.streakScreen,
            builder: (_, state) =>
                StreakScreen(childId: state.uri.queryParameters['childId']!),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});
