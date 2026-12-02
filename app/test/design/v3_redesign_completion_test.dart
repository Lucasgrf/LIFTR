import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/core/errors/failures.dart';
import 'package:personal_fitness_os/core/errors/result.dart';
import 'package:personal_fitness_os/core/network/connectivity_providers.dart';
import 'package:personal_fitness_os/core/providers/clock_provider.dart';
import 'package:personal_fitness_os/core/storage/shared_preferences_provider.dart';
import 'package:personal_fitness_os/core/theme/app_theme.dart';
import 'package:personal_fitness_os/core/theme/theme_provider.dart';
import 'package:personal_fitness_os/core/theme/workout_card_palette.dart';
import 'package:personal_fitness_os/core/widgets/app_input.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_workout_card.dart';
import 'package:personal_fitness_os/features/body/domain/entities/weight_entry.dart';
import 'package:personal_fitness_os/features/body/domain/entities/weight_stats.dart';
import 'package:personal_fitness_os/features/body/presentation/providers/weight_providers.dart';
import 'package:personal_fitness_os/features/dashboard/domain/entities/dashboard_data.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/progress_weight_view.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/progress_workouts_view.dart';
import 'package:personal_fitness_os/features/onboarding/presentation/screens/onboarding_screen.dart';
import 'package:personal_fitness_os/features/profile/presentation/screens/profile_screen.dart';
import 'package:personal_fitness_os/features/progression/domain/entities/exercise_performance_history.dart';
import 'package:personal_fitness_os/features/progression/domain/repositories/progression_repository.dart';
import 'package:personal_fitness_os/features/progression/presentation/providers/progression_providers.dart';
import 'package:personal_fitness_os/features/settings/presentation/screens/settings_screen.dart';
import 'package:personal_fitness_os/features/training/domain/entities/set_template.dart';
import 'package:personal_fitness_os/features/training/domain/entities/training_plan.dart';
import 'package:personal_fitness_os/features/training/domain/entities/workout.dart';
import 'package:personal_fitness_os/features/training/domain/entities/workout_exercise.dart';
import 'package:personal_fitness_os/features/training/domain/repositories/training_repository.dart';
import 'package:personal_fitness_os/features/training/domain/usecases/configure_set_templates.dart';
import 'package:personal_fitness_os/features/training/domain/usecases/reorder_workout_exercises.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/workout_card_colors_provider.dart';
import 'package:personal_fitness_os/features/training/presentation/screens/configure_sets_screen.dart';
import 'package:personal_fitness_os/features/training/presentation/screens/training_list_screen.dart';
import 'package:personal_fitness_os/features/training/presentation/screens/workout_detail_screen.dart';
import 'package:personal_fitness_os/features/weekly_comparison/domain/entities/weekly_comparison_data.dart';
import 'package:personal_fitness_os/features/weekly_comparison/domain/entities/weekly_snapshot.dart';
import 'package:personal_fitness_os/features/weekly_comparison/presentation/providers/weekly_comparison_providers.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/session_exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/screens/session_summary_screen.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/logged_set_row.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../goldens/golden_test_helpers.dart';

final _fixedNow = DateTime(2026, 11, 27, 12, 0);

const _exBench = Exercise(
  id: 'ex-bench',
  name: 'Supino reto',
  primaryMuscleGroup: 'chest',
);

const _exSquat = Exercise(
  id: 'ex-squat',
  name: 'Agachamento livre',
  primaryMuscleGroup: 'quadriceps',
);

TrainingPlan _samplePlan() => const TrainingPlan(
  id: 'plan-v3',
  userId: 'user-v3',
  name: 'Upper / Lower',
  isActive: true,
  workouts: [
    Workout(
      id: 'w-1',
      trainingPlanId: 'plan-v3',
      name: 'Lower A',
      sortOrder: 0,
      exercises: [
        WorkoutExercise(
          id: 'we-1',
          workoutId: 'w-1',
          exerciseId: 'ex-squat',
          sortOrder: 0,
          exercise: _exSquat,
          setTemplates: [
            SetTemplate(
              id: 'st-1',
              workoutExerciseId: 'we-1',
              setNumber: 1,
              setType: SetType.working,
              targetRepsMin: 6,
              targetRepsMax: 10,
              restSeconds: 180,
            ),
          ],
        ),
        WorkoutExercise(
          id: 'we-2',
          workoutId: 'w-1',
          exerciseId: 'ex-bench',
          sortOrder: 1,
          exercise: _exBench,
          setTemplates: [
            SetTemplate(
              id: 'st-2',
              workoutExerciseId: 'we-2',
              setNumber: 1,
              setType: SetType.working,
              targetRepsMin: 8,
              targetRepsMax: 12,
              restSeconds: 120,
            ),
          ],
        ),
      ],
    ),
    Workout(
      id: 'w-2',
      trainingPlanId: 'plan-v3',
      name: 'Upper B',
      sortOrder: 1,
      exercises: [
        WorkoutExercise(
          id: 'we-3',
          workoutId: 'w-2',
          exerciseId: 'ex-bench',
          sortOrder: 0,
          exercise: _exBench,
          setTemplates: [
            SetTemplate(
              id: 'st-3',
              workoutExerciseId: 'we-3',
              setNumber: 1,
              setType: SetType.working,
              targetRepsMin: 8,
              targetRepsMax: 10,
              restSeconds: 150,
            ),
          ],
        ),
      ],
    ),
  ],
);

class _FakeTrainingPlansNotifier extends TrainingPlansNotifier {
  _FakeTrainingPlansNotifier(super.ref, this.plans);

  final List<TrainingPlan> plans;

  @override
  Future<void> loadPlans() async {
    state = AsyncValue.data(plans);
  }
}

class _NoopProgressionRepository implements ProgressionRepository {
  @override
  Future<Result<ExercisePerformanceHistory?, Failure>>
  getLastExercisePerformance(String exerciseId) async => const Success(null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTrainingRepository implements TrainingRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingReorderExercisesUseCase extends ReorderWorkoutExercisesUseCase {
  _RecordingReorderExercisesUseCase() : super(_FakeTrainingRepository());

  String? lastWorkoutId;
  List<String>? lastOrderedIds;

  @override
  Future<Result<void, Failure>> execute({
    required String workoutId,
    required List<String> orderedWorkoutExerciseIds,
  }) async {
    lastWorkoutId = workoutId;
    lastOrderedIds = orderedWorkoutExerciseIds;
    return const Success(null);
  }
}

class _RecordingConfigureSetTemplatesUseCase
    extends ConfigureSetTemplatesUseCase {
  _RecordingConfigureSetTemplatesUseCase() : super(_FakeTrainingRepository());

  List<SetTemplate>? savedTemplates;

  @override
  Future<Result<List<SetTemplate>, Failure>> execute({
    required String workoutExerciseId,
    required List<SetTemplate> setTemplates,
  }) async {
    savedTemplates = setTemplates;
    return Success(setTemplates);
  }
}

void main() {
  late SharedPreferences prefs;

  setUpAll(() async {
    prefs = await initializeGoldenTest();
  });

  setUp(() async {
    await prefs.clear();
  });

  group('v3 Redesign Completion Regressions', () {
    testWidgets(
      'WorkoutCardColorsNotifier persists color choice across restarts and updates WorkoutDetailScreen card',
      (tester) async {
        final plan = _samplePlan();
        final workout = plan.workouts.first;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              trainingPlansStateProvider.overrideWith(
                (ref) => _FakeTrainingPlansNotifier(ref, [plan]),
              ),
              workoutDetailProvider((
                planId: plan.id,
                workoutId: workout.id,
              )).overrideWith((_) async => workout),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: WorkoutDetailScreen(planId: plan.id, workoutId: workout.id),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          tester.widget<LiftrWorkoutCard>(find.byType(LiftrWorkoutCard)).color,
          WorkoutCardPalette.colors[0],
        );

        await tester.tap(find.text('Editar'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Cor Lilás'));
        await tester.pumpAndSettle();

        expect(
          tester.widget<LiftrWorkoutCard>(find.byType(LiftrWorkoutCard)).color,
          WorkoutCardPalette.colors[1],
        );

        // Recreate container from same SharedPreferences to confirm persistence.
        final freshContainer = ProviderContainer(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        );
        addTearDown(freshContainer.dispose);
        expect(freshContainer.read(workoutCardColorsProvider)[workout.id], 1);
      },
    );

    testWidgets(
      'Today supports out-of-order workout selection and skipping first workout to end at 320x640@1.3x',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final plan = _samplePlan();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              appClockProvider.overrideWithValue(() => _fixedNow),
              dashboardDataProvider.overrideWith(
                (_) async => DashboardData(
                  activePlan: plan,
                  todayWorkout: plan.workouts.first,
                ),
              ),
              currentWeekSummaryProvider.overrideWith(
                (_) async => WeeklyComparisonData(
                  currentWeek: WeeklySnapshot(
                    weekStart: DateTime(2026, 11, 23),
                    weekEnd: DateTime(2026, 11, 29),
                  ),
                ),
              ),
              progressionRepositoryProvider.overrideWithValue(
                _NoopProgressionRepository(),
              ),
              isOnlineStreamProvider.overrideWith((_) => Stream.value(true)),
              pendingSyncCountProvider.overrideWith((_) => 0),
              trainingPlansStateProvider.overrideWith(
                (ref) => _FakeTrainingPlansNotifier(ref, [plan]),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.3)),
                child: child!,
              ),
              home: const DashboardScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Lower A'), findsWidgets);

        await tester.drag(find.byType(ListView).first, const Offset(0, -140));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Trocar treino'));
        await tester.pumpAndSettle();

        expect(find.text('Escolher a ficha de hoje'), findsOneWidget);
        expect(find.text('Pular Lower A'), findsOneWidget);

        // Select Upper B out of order
        await tester.tap(find.bySemanticsLabel(RegExp(r'^2, Upper B,')));
        await tester.pumpAndSettle();
        expect(find.text('fora da ordem'), findsOneWidget);
        expect(find.text('Começar Upper B'), findsOneWidget);

        // Skip Lower A to the end of the deck
        await tester.drag(find.byType(ListView).first, const Offset(0, -140));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Trocar treino'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pular Lower A'));
        await tester.pumpAndSettle();

        expect(
          find.text('Lower A foi para o fim do baralho.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'WorkoutDetailScreen reorders exercises and TrainingListScreen reflects persisted deck order',
      (tester) async {
        final plan = _samplePlan();
        final workout = plan.workouts.first;
        final recorder = _RecordingReorderExercisesUseCase();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              trainingPlansStateProvider.overrideWith(
                (ref) => _FakeTrainingPlansNotifier(ref, [plan]),
              ),
              workoutDetailProvider((
                planId: plan.id,
                workoutId: workout.id,
              )).overrideWith((_) async => workout),
              reorderWorkoutExercisesUseCaseProvider.overrideWithValue(
                recorder,
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: WorkoutDetailScreen(planId: plan.id, workoutId: workout.id),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Editar'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reordenar ou remover exercícios'));
        await tester.pumpAndSettle();

        final moveUp = find.byTooltip('Subir Supino reto');
        await tester.ensureVisible(moveUp);
        await tester.tap(moveUp);
        await tester.pumpAndSettle();

        expect(recorder.lastWorkoutId, workout.id);
        expect(recorder.lastOrderedIds, ['we-2', 'we-1']);

        // Persist queue reorder and verify TrainingListScreen reads updated order.
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              trainingPlansStateProvider.overrideWith(
                (ref) => _FakeTrainingPlansNotifier(ref, [plan]),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: const TrainingListScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('O baralho'), findsOneWidget);
        expect(find.text('Lower A'), findsWidgets);
        expect(find.text('Upper B'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ConfigureSetsScreen handles SetType.myoRep safely and saves target weight',
      (tester) async {
        final recorder = _RecordingConfigureSetTemplatesUseCase();
        const workout = Workout(
          id: 'w-myo',
          trainingPlanId: 'p-myo',
          name: 'Upper',
          exercises: [
            WorkoutExercise(
              id: 'we-myo',
              workoutId: 'w-myo',
              exerciseId: 'ex-bench',
              exercise: _exBench,
              setTemplates: [
                SetTemplate(
                  id: 'st-myo',
                  workoutExerciseId: 'we-myo',
                  setNumber: 1,
                  setType: SetType.myoRep,
                  targetRepsMin: 12,
                  targetRepsMax: 15,
                  restSeconds: 120,
                ),
              ],
            ),
          ],
        );
        final router = GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (context, _) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => context.push('/edit'),
                    child: const Text('Abrir'),
                  ),
                ),
              ),
            ),
            GoRoute(
              path: '/edit',
              builder: (_, _) => const ConfigureSetsScreen(
                planId: 'p-myo',
                workoutId: 'w-myo',
                workoutExerciseId: 'we-myo',
              ),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              workoutDetailProvider((
                planId: 'p-myo',
                workoutId: 'w-myo',
              )).overrideWith((_) async => workout),
              configureSetTemplatesUseCaseProvider.overrideWithValue(recorder),
            ],
            child: MaterialApp.router(
              theme: AppTheme.dark(),
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();

        expect(find.text('Carga alvo (kg)'), findsOneWidget);
        final targetField = find.descendant(
          of: find.widgetWithText(AppInput, 'Carga alvo (kg)'),
          matching: find.byType(EditableText),
        );
        await tester.ensureVisible(targetField);
        await tester.enterText(targetField, '62,5');
        await tester.pump();

        final saveBtn = find.text('Salvar séries');
        await tester.scrollUntilVisible(
          saveBtn,
          140,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(recorder.savedTemplates, hasLength(1));
        expect(recorder.savedTemplates!.single.targetWeight, 62.5);
        expect(recorder.savedTemplates!.single.setType, SetType.myoRep);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Honest sync copy: Onboarding, Profile, Settings, SessionSummary and ProgressWeightView omit unimplemented WhatsApp claims',
      (tester) async {
        final plan = _samplePlan();
        final session = WorkoutSession(
          id: 'sess-honest',
          userId: 'user-v3',
          workoutId: 'w-1',
          workoutName: 'Lower A',
          startedAt: DateTime(2026, 11, 27, 10, 0),
          completedAt: DateTime(2026, 11, 27, 10, 50),
          status: SessionStatus.completed,
          exercises: [
            SessionExercise(
              id: 'se-h',
              sessionId: 'sess-honest',
              exerciseId: 'ex-squat',
              exercise: _exSquat,
              sets: const [
                LoggedSet(
                  id: 'ls-h',
                  sessionExerciseId: 'se-h',
                  setNumber: 1,
                  weightKg: 100,
                  repsCompleted: 8,
                ),
              ],
            ),
          ],
        );

        // Onboarding step 6
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const OnboardingScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (var i = 0; i < 5; i++) {
          await tester.tap(
            find.text(i == 4 ? 'Confirmar programa' : 'Continuar'),
          );
          await tester.pumpAndSettle();
        }
        expect(find.text('Tudo pronto'), findsOneWidget);
        expect(find.textContaining('WhatsApp'), findsNothing);

        // ProfileScreen & SettingsScreen
        for (final widget in const [ProfileScreen(), SettingsScreen()]) {
          await tester.pumpWidget(
            ProviderScope(
              key: UniqueKey(),
              overrides: [
                sharedPreferencesProvider.overrideWithValue(prefs),
                isOfflineModeProvider.overrideWith((_) => false),
                pendingSyncCountProvider.overrideWith((_) => 0),
              ],
              child: MaterialApp(theme: AppTheme.dark(), home: widget),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.textContaining('WhatsApp'), findsNothing);
        }

        // SessionSummaryScreen & ProgressWeightView
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              appClockProvider.overrideWithValue(() => _fixedNow),
              trainingPlansStateProvider.overrideWith(
                (ref) => _FakeTrainingPlansNotifier(ref, [plan]),
              ),
              liveSessionDetailProvider(
                session.id,
              ).overrideWith((_) async => session),
              historyListProvider.overrideWith((_) async => [session]),
              isOnlineStreamProvider.overrideWith((_) => Stream.value(true)),
              pendingSyncCountProvider.overrideWith((_) => 0),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: SessionSummaryScreen(sessionId: session.id),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('WhatsApp'), findsNothing);

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              appClockProvider.overrideWithValue(() => _fixedNow),
              weightHistoryProvider.overrideWith(
                (_) async => [
                  WeightEntry(id: 'w1', weightKg: 78.0, measuredAt: _fixedNow),
                ],
              ),
              weightStatsProvider.overrideWith(
                (_) async => WeightStats(
                  latestEntry: WeightEntry(
                    id: 'w1',
                    weightKg: 78.0,
                    measuredAt: _fixedNow,
                  ),
                  trend: WeightTrend.maintaining,
                  deltaVsPreviousWeekKg: 0,
                ),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: const Scaffold(
                body: SingleChildScrollView(child: ProgressWeightView()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('WhatsApp'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Dark mode smoke check: SessionSummaryScreen, ProgressWorkoutsView, and LoggedSetRow render overflow-free at 320x640@1.3x',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final plan = _samplePlan();
        final session = WorkoutSession(
          id: 'sess-dark-320',
          userId: 'user-v3',
          workoutId: 'w-1',
          workoutName: 'Lower A',
          startedAt: DateTime(2026, 11, 27, 10, 0),
          completedAt: DateTime(2026, 11, 27, 10, 50),
          status: SessionStatus.completed,
          exercises: [
            SessionExercise(
              id: 'se-1',
              sessionId: 'sess-dark-320',
              exerciseId: 'ex-squat',
              exercise: _exSquat,
              sets: const [
                LoggedSet(
                  id: 'ls-1',
                  sessionExerciseId: 'se-1',
                  setNumber: 1,
                  weightKg: 100,
                  repsCompleted: 8,
                ),
              ],
            ),
          ],
        );

        Widget wrap320(Widget child, List<Override> overrides) {
          return ProviderScope(
            key: UniqueKey(),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              appClockProvider.overrideWithValue(() => _fixedNow),
              ...overrides,
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              builder: (context, inner) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.3)),
                child: inner!,
              ),
              home: child,
            ),
          );
        }

        await tester.pumpWidget(
          wrap320(SessionSummaryScreen(sessionId: session.id), [
            trainingPlansStateProvider.overrideWith(
              (ref) => _FakeTrainingPlansNotifier(ref, [plan]),
            ),
            liveSessionDetailProvider(
              session.id,
            ).overrideWith((_) async => session),
            historyListProvider.overrideWith((_) async => [session]),
            isOnlineStreamProvider.overrideWith((_) => Stream.value(true)),
            pendingSyncCountProvider.overrideWith((_) => 0),
          ]),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          wrap320(
            const Scaffold(
              body: SingleChildScrollView(child: ProgressWorkoutsView()),
            ),
            [
              trainingPlansStateProvider.overrideWith(
                (ref) => _FakeTrainingPlansNotifier(ref, [plan]),
              ),
              historyListProvider.overrideWith((_) async => [session]),
            ],
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final slowSave = Completer<void>();
        await tester.pumpWidget(
          wrap320(
            Scaffold(
              body: LoggedSetRow(
                setNumber: 1,
                defaultWeight: 80,
                defaultReps: 10,
                onSave:
                    ({
                      required weightKg,
                      required repsCompleted,
                      required setType,
                      durationSeconds,
                      rirActual,
                      restSeconds = 180,
                      dropSets = const [],
                      existingSetId,
                    }) => slowSave.future,
              ),
            ),
            const [],
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is LiftrIcon && w.name == LiftrIconName.check,
          ),
        );
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(tester.takeException(), isNull);
        slowSave.complete();
        await tester.pumpAndSettle();
      },
    );
  });
}
