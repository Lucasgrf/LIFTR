import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:personal_fitness_os/core/errors/failures.dart';
import 'package:personal_fitness_os/core/errors/result.dart';
import 'package:personal_fitness_os/core/network/connectivity_providers.dart';
import 'package:personal_fitness_os/core/theme/app_theme.dart';
import 'package:personal_fitness_os/features/body/domain/entities/weight_stats.dart';
import 'package:personal_fitness_os/features/body/presentation/providers/weight_providers.dart';
import 'package:personal_fitness_os/features/dashboard/domain/entities/dashboard_data.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/weekly_comparison/domain/entities/weekly_comparison_data.dart';
import 'package:personal_fitness_os/features/weekly_comparison/domain/entities/weekly_snapshot.dart';
import 'package:personal_fitness_os/features/weekly_comparison/presentation/providers/weekly_comparison_providers.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/domain/repositories/session_repository.dart';
import 'package:personal_fitness_os/features/workout_session/domain/usecases/abandon_workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/screens/session_summary_screen.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/screens/workout_session_screen.dart';
import 'package:personal_fitness_os/routing/app_router.dart';

class _FakeAbandonSessionRepository implements SessionRepository {
  _FakeAbandonSessionRepository(this._onAbandon);

  final void Function(String sessionId) _onAbandon;

  @override
  Future<Result<void, Failure>> abandonSession(String sessionId) async {
    _onAbandon(sessionId);
    return const Success(null);
  }
  @override
  Future<Result<void, Failure>> reorderSessionExercises({
    required String sessionId,
    required List<String> orderedSessionExerciseIds,
  }) async =>
      const Success(null);
  @override
  Future<Result<void, Failure>> updateSessionExerciseSuperset({
    required String sessionId,
    required Map<String, String?> supersetByExerciseId,
  }) async =>
      const Success(null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('pt_BR', null);
  });

  group('AppRouter Fase 0 orphan route cleanup', () {
    test('orphan and stub routes do not match in GoRouter configuration', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final router = container.read(goRouterProvider);

      const removedPaths = [
        '/nutrition',
        '/nutrition/meal/1',
        '/body',
        '/body/weight',
        '/body/measurements',
        '/body/photos',
        '/goals',
        '/goals/1',
        '/calendar',
      ];

      for (final path in removedPaths) {
        final matchList = router.configuration.findMatch(Uri.parse(path));
        expect(
          matchList.isEmpty,
          isTrue,
          reason: 'Rota removida $path ainda faz match no GoRouter',
        );
      }
    });

    test('active routes continue matching validly', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final router = container.read(goRouterProvider);

      const activePaths = [
        '/',
        '/login',
        '/register',
        '/reset-password',
        '/onboarding',
        '/training',
        '/history',
        '/profile',
        '/settings',
        '/weekly-comparison',
        '/exercises',
        '/session/s1',
        '/session/s1/summary',
      ];

      for (final path in activePaths) {
        final matchList = router.configuration.findMatch(Uri.parse(path));
        expect(
          matchList.isNotEmpty,
          isTrue,
          reason: 'Rota ativa $path deveria fazer match no GoRouter',
        );
      }
    });

    testWidgets(
      'unknown or removed routes redirect to home when logged in',
      (tester) async {
        final now = DateTime(2026, 8, 22);
        final emptyWeek = WeeklySnapshot(
          weekStart: now,
          weekEnd: now,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authStateProvider.overrideWith((_) => true),
              dashboardDataProvider.overrideWith(
                (_) async => const DashboardData(),
              ),
              currentWeekSummaryProvider.overrideWith(
                (_) async => WeeklyComparisonData(
                  currentWeek: emptyWeek,
                ),
              ),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                final router = ref.watch(goRouterProvider);
                return MaterialApp.router(
                  theme: AppTheme.dark(),
                  routerConfig: router,
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(MaterialApp)),
        );
        final router = container.read(goRouterProvider);

        for (final path in ['/nutrition', '/body/photos', '/rota-inexistente']) {
          router.go(path);
          await tester.pumpAndSettle();
          expect(
            router.routeInformationProvider.value.uri.path,
            '/',
            reason: '$path deve redirecionar para / via onException',
          );
        }
      },
    );

    testWidgets(
      'unknown or removed routes redirect to /login when logged out',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authStateProvider.overrideWith((_) => false),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                final router = ref.watch(goRouterProvider);
                return MaterialApp.router(
                  theme: AppTheme.dark(),
                  routerConfig: router,
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(MaterialApp)),
        );
        final router = container.read(goRouterProvider);

        router.go('/calendar');
        await tester.pumpAndSettle();
        expect(router.routeInformationProvider.value.uri.path, '/login');
      },
    );

    testWidgets(
      'redirects to /reset-password when passwordRecoveryPendingProvider is true',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authStateProvider.overrideWith((_) => true),
              passwordRecoveryPendingProvider.overrideWith((_) => true),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                final router = ref.watch(goRouterProvider);
                return MaterialApp.router(
                  theme: AppTheme.dark(),
                  routerConfig: router,
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(MaterialApp)),
        );
        final router = container.read(goRouterProvider);
        expect(
          router.routeInformationProvider.value.uri.path,
          '/reset-password',
        );

        router.go('/training');
        await tester.pumpAndSettle();
        expect(
          router.routeInformationProvider.value.uri.path,
          '/reset-password',
        );
      },
    );

    testWidgets(
      'system back on SessionSummaryScreen after finishing workout goes to Home and never returns to active session',
      (tester) async {
        final now = DateTime(2026, 8, 22, 10, 0);
        final session = WorkoutSession(
          id: 'sess-finish-1',
          userId: 'user-1',
          workoutId: 'wk-1',
          workoutName: 'Treino A',
          startedAt: now.subtract(const Duration(minutes: 45)),
          completedAt: now,
          durationSeconds: 2700,
          status: SessionStatus.completed,
        );
        final emptyWeek = WeeklySnapshot(weekStart: now, weekEnd: now);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authStateProvider.overrideWith((_) => true),
              isOnlineStreamProvider.overrideWith((_) => Stream.value(true)),
              sessionAutoSyncProvider.overrideWith((_) {}),
              dashboardDataProvider.overrideWith(
                (_) async => const DashboardData(),
              ),
              currentWeekSummaryProvider.overrideWith(
                (_) async => WeeklyComparisonData(currentWeek: emptyWeek),
              ),
              liveSessionDetailProvider(
                session.id,
              ).overrideWith((_) async => session),
              historyListProvider.overrideWith((_) async => [session]),
              weightHistoryProvider.overrideWith((_) async => const []),
              weightStatsProvider.overrideWith(
                (_) async => const WeightStats(),
              ),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                final router = ref.watch(goRouterProvider);
                return MaterialApp.router(
                  theme: AppTheme.dark(),
                  routerConfig: router,
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(MaterialApp)),
        );
        final router = container.read(goRouterProvider);

        // Simulate user entering active workout from Home, then finishing it
        // via context.go('/session/:id/summary').
        router.push('/session/${session.id}');
        await tester.pumpAndSettle();
        expect(find.byType(WorkoutSessionScreen), findsOneWidget);

        router.go('/session/${session.id}/summary');
        await tester.pumpAndSettle();
        expect(find.byType(SessionSummaryScreen), findsOneWidget);
        expect(find.byType(WorkoutSessionScreen), findsNothing);
        expect(router.canPop(), isFalse);

        // Pressing the phone's system Back button must go directly to Home ('/')
        // and never return to WorkoutSessionScreen.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(router.routeInformationProvider.value.uri.path, '/');
        expect(find.byType(WorkoutSessionScreen), findsNothing);
        expect(find.byType(SessionSummaryScreen), findsNothing);

        // Opening a completed session from History via push() still pops back to /history.
        router.go('/history');
        await tester.pumpAndSettle();
        router.push('/session/${session.id}/summary');
        await tester.pumpAndSettle();
        expect(find.byType(SessionSummaryScreen), findsOneWidget);
        expect(router.canPop(), isTrue);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(router.routeInformationProvider.value.uri.path, '/history');
      },
    );

    testWidgets(
      'discarding an active workout via top-left X immediately clears active session card on Home without pull-to-refresh',
      (tester) async {
        final now = DateTime(2026, 8, 22, 10, 0);
        WorkoutSession? activeSession = WorkoutSession(
          id: 'sess-abandon-1',
          userId: 'user-1',
          workoutId: 'wk-1',
          workoutName: 'Treino A',
          startedAt: now.subtract(const Duration(minutes: 10)),
          durationSeconds: 600,
          status: SessionStatus.inProgress,
        );
        final emptyWeek = WeeklySnapshot(weekStart: now, weekEnd: now);
        final fakeAbandonRepo = _FakeAbandonSessionRepository((id) {
          if (activeSession?.id == id) {
            activeSession = null;
          }
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authStateProvider.overrideWith((_) => true),
              isOnlineStreamProvider.overrideWith((_) => Stream.value(true)),
              sessionAutoSyncProvider.overrideWith((_) {}),
              dashboardDataProvider.overrideWith(
                (_) async => DashboardData(activeSession: activeSession),
              ),
              currentWeekSummaryProvider.overrideWith(
                (_) async => WeeklyComparisonData(currentWeek: emptyWeek),
              ),
              liveSessionDetailProvider(
                'sess-abandon-1',
              ).overrideWith((_) async => activeSession!),
              abandonWorkoutSessionUseCaseProvider.overrideWithValue(
                AbandonWorkoutSessionUseCase(fakeAbandonRepo),
              ),
              historyListProvider.overrideWith((_) async => const []),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                final router = ref.watch(goRouterProvider);
                return MaterialApp.router(
                  theme: AppTheme.dark(),
                  routerConfig: router,
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Home initially shows the in-progress workout CTA.
        expect(find.text('Continuar Treino A'), findsOneWidget);

        // Enter active workout session.
        await tester.tap(find.text('Continuar Treino A'));
        await tester.pumpAndSettle();
        expect(find.byType(WorkoutSessionScreen), findsOneWidget);

        // Open session overflow menu and discard workout.
        await tester.tap(find.byTooltip('Mais opções da sessão'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Descartar treino'));
        await tester.pumpAndSettle();
        expect(find.text('Descartar treino?'), findsOneWidget);

        await tester.tap(find.text('Descartar treino'));
        await tester.pumpAndSettle();

        // Returned to Home and active session card is gone immediately without pull-to-refresh.
        final container = ProviderScope.containerOf(
          tester.element(find.byType(MaterialApp)),
        );
        final router = container.read(goRouterProvider);
        expect(router.routeInformationProvider.value.uri.path, '/');
        expect(find.byType(WorkoutSessionScreen), findsNothing);
        expect(find.text('Continuar Treino A'), findsNothing);
      },
    );
  });
}
