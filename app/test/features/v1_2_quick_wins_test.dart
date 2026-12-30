import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/core/errors/failures.dart';
import 'package:personal_fitness_os/core/errors/result.dart';
import 'package:personal_fitness_os/core/network/connectivity_providers.dart';
import 'package:personal_fitness_os/core/providers/clock_provider.dart';
import 'package:personal_fitness_os/core/storage/shared_preferences_provider.dart';
import 'package:personal_fitness_os/core/theme/app_theme.dart';
import 'package:personal_fitness_os/features/dashboard/domain/entities/dashboard_data.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/history/domain/entities/exercise_history_record.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/progression/domain/entities/exercise_performance_history.dart';
import 'package:personal_fitness_os/features/progression/domain/repositories/progression_repository.dart';
import 'package:personal_fitness_os/features/progression/presentation/providers/progression_providers.dart';
import 'package:personal_fitness_os/features/training/domain/entities/set_template.dart';
import 'package:personal_fitness_os/features/training/domain/entities/training_plan.dart';
import 'package:personal_fitness_os/features/training/domain/entities/workout.dart';
import 'package:personal_fitness_os/features/training/domain/entities/workout_exercise.dart';
import 'package:personal_fitness_os/features/training/domain/repositories/training_repository.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/session_exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/domain/repositories/session_repository.dart';
import 'package:personal_fitness_os/features/workout_session/domain/services/warmup_generator.dart';
import 'package:personal_fitness_os/features/workout_session/domain/services/workout_template_sync_service.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/screens/workout_session_screen.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/finish_workout_modal.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/session_exercise_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockTrainingRepo extends Mock implements TrainingRepository {}

class _MockSessionRepo extends Mock implements SessionRepository {}

class _EmptyProgressionRepo implements ProgressionRepository {
  @override
  Future<Result<ExercisePerformanceHistory?, Failure>>
  getLastExercisePerformance(String exerciseId) async => const Success(null);

  @override
  Future<Result<List<ExercisePerformanceHistory>, Failure>>
  getRecentExercisePerformances(String exerciseId, {int limit = 2}) async =>
      const Success([]);
}

class _FixedLastWeightProgressionRepo implements ProgressionRepository {
  _FixedLastWeightProgressionRepo(this.weightKg);
  final double weightKg;

  @override
  Future<Result<ExercisePerformanceHistory?, Failure>>
  getLastExercisePerformance(String exerciseId) async => Success(
    ExercisePerformanceHistory(
      exerciseId: exerciseId,
      workoutSessionId: 'prev-1',
      date: DateTime(2026, 12, 20),
      loggedSets: [
        LoggedSet(
          id: 'prev-s1',
          sessionExerciseId: 'prev-se',
          setNumber: 1,
          weightKg: weightKg,
          repsCompleted: 8,
          rirActual: 2,
        ),
      ],
    ),
  );

  @override
  Future<Result<List<ExercisePerformanceHistory>, Failure>>
  getRecentExercisePerformances(String exerciseId, {int limit = 2}) async {
    final last = await getLastExercisePerformance(exerciseId);
    return last.fold(
      (value) => Success(value == null ? const [] : [value]),
      (failure) => Err(failure),
    );
  }
}

void main() {
  late SharedPreferences prefs;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    registerFallbackValue(
      const WorkoutExercise(
        id: 'fb',
        workoutId: 'w-1',
        exerciseId: 'ex-fb',
      ),
    );
  });

  group('v1.2.0 warmup_generator', () {
    test('returns empty for zero/negative working weight', () {
      expect(generateWarmupRamp(workingWeightKg: 0), isEmpty);
      expect(generateWarmupRamp(workingWeightKg: -20), isEmpty);
    });

    test('generates 1 set for < 25 kg', () {
      final ramp = generateWarmupRamp(
        workingWeightKg: 20,
        weightIncrementKg: 2.5,
      );
      expect(ramp, hasLength(1));
      expect(ramp.first.weightKg, 10.0);
      expect(ramp.first.reps, 10);
    });

    test('generates 2 sets for 25–59.9 kg', () {
      final ramp = generateWarmupRamp(
        workingWeightKg: 40,
        weightIncrementKg: 2.5,
      );
      expect(ramp.map((s) => (s.weightKg, s.reps)).toList(), [
        (20.0, 8),
        (30.0, 4),
      ]);
    });

    test('generates 3 deduplicated sets rounded to step for >= 60 kg', () {
      final ramp = generateWarmupRamp(
        workingWeightKg: 100,
        weightIncrementKg: 2.5,
      );
      expect(ramp.map((s) => (s.weightKg, s.reps)).toList(), [
        (50.0, 8),
        (75.0, 4),
        (90.0, 2),
      ]);
    });
  });

  group('v1.2.0 WorkoutTemplateSyncService', () {
    const bench = Exercise(
      id: 'ex-bench',
      name: 'Supino Reto',
      primaryMuscleGroup: 'chest',
      equipment: 'barbell',
    );
    const incline = Exercise(
      id: 'ex-incline',
      name: 'Supino Inclinado',
      primaryMuscleGroup: 'chest',
      equipment: 'dumbbell',
    );
    const fly = Exercise(
      id: 'ex-fly',
      name: 'Crucifixo',
      primaryMuscleGroup: 'chest',
      equipment: 'cable',
    );

    Workout buildWorkout() => const Workout(
      id: 'w-1',
      trainingPlanId: 'p-1',
      name: 'Upper A',
      exercises: [
        WorkoutExercise(
          id: 'we-1',
          workoutId: 'w-1',
          exerciseId: 'ex-bench',
          exercise: bench,
          sortOrder: 0,
          setTemplates: [
            SetTemplate(id: 'st-1', workoutExerciseId: 'we-1', setNumber: 1),
            SetTemplate(id: 'st-2', workoutExerciseId: 'we-1', setNumber: 2),
          ],
        ),
        WorkoutExercise(
          id: 'we-2',
          workoutId: 'w-1',
          exerciseId: 'ex-incline',
          exercise: incline,
          sortOrder: 1,
          setTemplates: [
            SetTemplate(id: 'st-3', workoutExerciseId: 'we-2', setNumber: 1),
            SetTemplate(id: 'st-4', workoutExerciseId: 'we-2', setNumber: 2),
          ],
        ),
      ],
    );

    test('detects no changes when session matches template', () {
      final workout = buildWorkout();
      final session = WorkoutSession(
        id: 's-1',
        userId: 'u-1',
        workoutId: 'w-1',
        startedAt: DateTime(2026, 12, 30, 10),
        exercises: const [
          SessionExercise(
            id: 'se-1',
            sessionId: 's-1',
            exerciseId: 'ex-bench',
            exercise: bench,
            sortOrder: 0,
            sets: [
              LoggedSet(
                id: 'ls-1',
                sessionExerciseId: 'se-1',
                setNumber: 1,
                weightKg: 80,
                repsCompleted: 10,
              ),
              LoggedSet(
                id: 'ls-2',
                sessionExerciseId: 'se-1',
                setNumber: 2,
                weightKg: 80,
                repsCompleted: 10,
              ),
            ],
          ),
          SessionExercise(
            id: 'se-2',
            sessionId: 's-1',
            exerciseId: 'ex-incline',
            exercise: incline,
            sortOrder: 1,
          ),
        ],
      );

      final diff = WorkoutTemplateSyncService.computeDiff(
        sourceWorkout: workout,
        session: session,
      );
      expect(diff.hasChanges, isFalse);
    });

    test('detects swap, add, reorder, and sets count change and applies', () async {
      final workout = buildWorkout();
      final session = WorkoutSession(
        id: 's-1',
        userId: 'u-1',
        workoutId: 'w-1',
        startedAt: DateTime(2026, 12, 30, 10),
        exercises: const [
          SessionExercise(
            id: 'se-2',
            sessionId: 's-1',
            exerciseId: 'ex-fly',
            replacedExerciseId: 'ex-incline',
            exercise: fly,
            sortOrder: 0,
          ),
          SessionExercise(
            id: 'se-1',
            sessionId: 's-1',
            exerciseId: 'ex-bench',
            exercise: bench,
            sortOrder: 1,
            sets: [
              LoggedSet(
                id: 'ls-1',
                sessionExerciseId: 'se-1',
                setNumber: 1,
                weightKg: 80,
                repsCompleted: 10,
              ),
              LoggedSet(
                id: 'ls-2',
                sessionExerciseId: 'se-1',
                setNumber: 2,
                weightKg: 80,
                repsCompleted: 10,
              ),
              LoggedSet(
                id: 'ls-3',
                sessionExerciseId: 'se-1',
                setNumber: 3,
                weightKg: 80,
                repsCompleted: 10,
              ),
            ],
          ),
        ],
      );

      final diff = WorkoutTemplateSyncService.computeDiff(
        sourceWorkout: workout,
        session: session,
      );
      expect(diff.hasChanges, isTrue);
      expect(diff.swappedCount, 1);
      expect(diff.reordered, isTrue);
      expect(diff.setsCountChangedCount, 1);
      expect(diff.summaryPtBr, contains('1 exercício trocado'));
      expect(diff.summaryPtBr, contains('1 alteração de séries'));
      expect(diff.summaryPtBr, contains('ordem alterada'));

      final mockTraining = _MockTrainingRepo();
      when(
        () => mockTraining.addExerciseToWorkout(
          workoutId: any(named: 'workoutId'),
          exerciseId: any(named: 'exerciseId'),
          sortOrder: any(named: 'sortOrder'),
          initialSetTemplates: any(named: 'initialSetTemplates'),
        ),
      ).thenAnswer(
        (_) async => const Success(
          WorkoutExercise(
            id: 'we-new',
            workoutId: 'w-1',
            exerciseId: 'ex-fly',
          ),
        ),
      );
      when(() => mockTraining.deleteWorkoutExercise('we-2'))
          .thenAnswer((_) async => const Success(null));
      when(
        () => mockTraining.configureSetTemplates(
          workoutExerciseId: 'we-1',
          setTemplates: any(named: 'setTemplates'),
        ),
      ).thenAnswer((_) async => const Success([]));
      when(
        () => mockTraining.reorderWorkoutExercises(
          workoutId: 'w-1',
          orderedWorkoutExerciseIds: ['we-new', 'we-1'],
        ),
      ).thenAnswer((_) async => const Success(null));

      final ok = await const WorkoutTemplateSyncService().applyChanges(
        trainingRepository: mockTraining,
        sourceWorkout: workout,
        session: session,
      );
      expect(ok, isTrue);
      verify(() => mockTraining.deleteWorkoutExercise('we-2')).called(1);
      verify(
        () => mockTraining.configureSetTemplates(
          workoutExerciseId: 'we-1',
          setTemplates: any(named: 'setTemplates'),
        ),
      ).called(1);
      verify(
        () => mockTraining.reorderWorkoutExercises(
          workoutId: 'w-1',
          orderedWorkoutExerciseIds: ['we-new', 'we-1'],
        ),
      ).called(1);
    });
  });

  group('v1.2.0 SessionExerciseCard quick wins', () {
    testWidgets(
      'displays pinned note, opens history, edits note, and Gerar AQ keeps working weight at 320dp@1.3x',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 820));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        String? savedNote;
        var historyOpened = false;

        const bench = Exercise(
          id: 'ex-bench',
          name: 'Supino Reto',
          primaryMuscleGroup: 'chest',
          equipment: 'barbell',
          personalNotes: 'Banco furo 4',
        );
        const se = SessionExercise(
          id: 'se-1',
          sessionId: 's-1',
          exerciseId: 'ex-bench',
          exercise: bench,
          targetSetsCount: 2,
          targetRepsMin: 8,
          targetRepsMax: 12,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              progressionRepositoryProvider.overrideWithValue(
                _FixedLastWeightProgressionRepo(100),
              ),
              exerciseHistoryProvider('ex-bench').overrideWith(
                (_) async => <ExerciseHistoryRecord>[],
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.3),
                ),
                child: child!,
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: SessionExerciseCard(
                    sessionExercise: se,
                    exerciseNoteOverride: savedNote,
                    onSaveExerciseNote: (n) async => savedNote = n,
                    onOpenHistory: () => historyOpened = true,
                    onLogSet: ({
                      required sessionExerciseId,
                      required setNumber,
                      required setType,
                      required weightKg,
                      required repsCompleted,
                      durationSeconds,
                      rirActual,
                      restSeconds = 180,
                      isFailure = false,
                      dropSets = const [],
                      existingSetId,
                    }) async {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Pinned note is visible without overflow at 320dp@1.3x
        expect(find.text('Banco furo 4'), findsOneWidget);
        expect(find.text('Histórico'), findsOneWidget);
        expect(find.text('Editar nota'), findsOneWidget);
        expect(find.text('Gerar AQ'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // History shortcut fires callback
        await tester.ensureVisible(find.text('Histórico'));
        await tester.tap(find.text('Histórico'));
        await tester.pump();
        expect(historyOpened, isTrue);

        // Note editor sheet saves cleanly without controller lifecycle errors
        await tester.ensureVisible(find.text('Editar nota'));
        await tester.tap(find.text('Editar nota'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextFormField),
          'Banco furo 5, pegada fechada',
        );
        await tester.tap(find.text('Salvar'));
        await tester.pumpAndSettle();
        expect(savedNote, 'Banco furo 5, pegada fechada');
        expect(tester.takeException(), isNull);

        // Gerar AQ creates 3 warmup rows (50, 75, 90) and keeps working set at 100
        await tester.ensureVisible(find.text('Gerar AQ'));
        await tester.tap(find.text('Gerar AQ'));
        await tester.pumpAndSettle();

        expect(find.text('50'), findsOneWidget);
        expect(find.text('75'), findsOneWidget);
        expect(find.text('90'), findsOneWidget);
        expect(find.text('100'), findsNWidgets(2));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'logging a warmup set does NOT overwrite working set #1 target weight',
      (tester) async {
        const squat = Exercise(
          id: 'ex-squat',
          name: 'Agachamento Livre',
          primaryMuscleGroup: 'legs',
          equipment: 'barbell',
        );
        const se = SessionExercise(
          id: 'se-sq',
          sessionId: 's-1',
          exerciseId: 'ex-squat',
          exercise: squat,
          targetSetsCount: 2,
          targetRepsMin: 8,
          targetRepsMax: 12,
          sets: [
            LoggedSet(
              id: 'ls-aq',
              sessionExerciseId: 'se-sq',
              setNumber: 1,
              setType: SetType.warmup,
              isWarmup: true,
              weightKg: 40,
              repsCompleted: 10,
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              progressionRepositoryProvider.overrideWithValue(
                _FixedLastWeightProgressionRepo(100),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: SessionExerciseCard(
                    sessionExercise: se,
                    onLogSet: ({
                      required sessionExerciseId,
                      required setNumber,
                      required setType,
                      required weightKg,
                      required repsCompleted,
                      durationSeconds,
                      rirActual,
                      restSeconds = 180,
                      isFailure = false,
                      dropSets = const [],
                      existingSetId,
                    }) async {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Working set #1 (row 2) must keep 100 kg instead of inheriting 40 kg from AQ!
        expect(find.text('40'), findsOneWidget);
        expect(find.text('100'), findsOneWidget);
      },
    );
  });

  group('v1.2.0 FinishWorkoutModal template sync toggle', () {
    testWidgets('shows opt-in sync toggle only when template differs', (
      tester,
    ) async {
      const bench = Exercise(
        id: 'ex-bench',
        name: 'Supino Reto',
        primaryMuscleGroup: 'chest',
        equipment: 'barbell',
      );
      const incline = Exercise(
        id: 'ex-incline',
        name: 'Supino Inclinado',
        primaryMuscleGroup: 'chest',
        equipment: 'dumbbell',
      );
      const plan = TrainingPlan(
        id: 'p-1',
        userId: 'u-1',
        name: 'Upper/Lower',
        isActive: true,
        workouts: [
          Workout(
            id: 'w-1',
            trainingPlanId: 'p-1',
            name: 'Upper A',
            exercises: [
              WorkoutExercise(
                id: 'we-1',
                workoutId: 'w-1',
                exerciseId: 'ex-bench',
                exercise: bench,
                setTemplates: [
                  SetTemplate(
                    id: 'st-1',
                    workoutExerciseId: 'we-1',
                    setNumber: 1,
                  ),
                ],
              ),
            ],
          ),
        ],
      );
      final changedSession = WorkoutSession(
        id: 's-1',
        userId: 'u-1',
        workoutId: 'w-1',
        workoutName: 'Upper A',
        startedAt: DateTime(2026, 12, 30, 10),
        exercises: const [
          SessionExercise(
            id: 'se-1',
            sessionId: 's-1',
            exerciseId: 'ex-incline',
            replacedExerciseId: 'ex-bench',
            exercise: incline,
          ),
        ],
      );

      final mockSession = _MockSessionRepo();
      when(
        () => mockSession.finishSession(
          sessionId: any(named: 'sessionId'),
          durationSeconds: any(named: 'durationSeconds'),
          perceivedExertion: any(named: 'perceivedExertion'),
          executionScore: any(named: 'executionScore'),
          mood: any(named: 'mood'),
          notes: any(named: 'notes'),
        ),
      ).thenAnswer((_) async => Success(changedSession));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            sessionRepositoryProvider.overrideWithValue(mockSession),
            dashboardDataProvider.overrideWith(
              (_) async => const DashboardData(activePlan: plan),
            ),
            sessionPreviousWeightsProvider('s-1').overrideWith(
              (_) async => const <String, double>{},
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: FinishWorkoutModal(
                  session: changedSession,
                  elapsedSeconds: 1800,
                  onFinished: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Atualizar ficha com as mudanças de hoje'),
        findsOneWidget,
      );
      expect(find.text('1 exercício trocado'), findsOneWidget);
    });
  });

  group('v1.2.0 WorkoutSessionScreen reorder sheet', () {
    testWidgets('reorders exercises from overflow menu and persists order', (
      tester,
    ) async {
      const exA = Exercise(
        id: 'ex-a',
        name: 'Supino Reto',
        primaryMuscleGroup: 'chest',
        equipment: 'barbell',
      );
      const exB = Exercise(
        id: 'ex-b',
        name: 'Remada Curvada',
        primaryMuscleGroup: 'back',
        equipment: 'barbell',
      );
      final session = WorkoutSession(
        id: 's-reorder',
        userId: 'u-1',
        workoutName: 'Upper A',
        startedAt: DateTime(2026, 12, 30, 10),
        exercises: const [
          SessionExercise(
            id: 'se-a',
            sessionId: 's-reorder',
            exerciseId: 'ex-a',
            exercise: exA,
            sortOrder: 0,
            targetSetsCount: 2,
          ),
          SessionExercise(
            id: 'se-b',
            sessionId: 's-reorder',
            exerciseId: 'ex-b',
            exercise: exB,
            sortOrder: 1,
            targetSetsCount: 2,
          ),
        ],
      );

      final mockSession = _MockSessionRepo();
      List<String>? capturedOrder;
      when(
        () => mockSession.reorderSessionExercises(
          sessionId: 's-reorder',
          orderedSessionExerciseIds: any(named: 'orderedSessionExerciseIds'),
        ),
      ).thenAnswer((inv) async {
        capturedOrder = List<String>.from(
          inv.namedArguments[#orderedSessionExerciseIds] as List,
        );
        return const Success(null);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appClockProvider.overrideWithValue(
              () => DateTime(2026, 12, 30, 10, 10),
            ),
            isOnlineStreamProvider.overrideWith((_) => Stream.value(true)),
            sessionRepositoryProvider.overrideWithValue(mockSession),
            liveSessionDetailProvider('s-reorder').overrideWith(
              (_) async => session,
            ),
            progressionRepositoryProvider.overrideWithValue(
              _EmptyProgressionRepo(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const WorkoutSessionScreen(sessionId: 's-reorder'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Mais opções da sessão'));
      await tester.pumpAndSettle();
      expect(find.text('Reordenar exercícios'), findsOneWidget);

      await tester.tap(find.text('Reordenar exercícios'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Subir Remada Curvada'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salvar ordem'));
      await tester.pumpAndSettle();

      expect(capturedOrder, ['se-b', 'se-a']);
    });
  });
}
