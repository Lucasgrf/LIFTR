import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/core/errors/failures.dart';
import 'package:personal_fitness_os/core/errors/result.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/storage/shared_preferences_provider.dart';
import 'package:personal_fitness_os/core/theme/app_theme.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/providers/exercise_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/progression/domain/entities/exercise_performance_history.dart';
import 'package:personal_fitness_os/features/progression/domain/repositories/progression_repository.dart';
import 'package:personal_fitness_os/features/progression/presentation/providers/progression_providers.dart';
import 'package:personal_fitness_os/features/workout_session/data/models/logged_set_model.dart';
import 'package:personal_fitness_os/features/workout_session/data/models/workout_session_model.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/session_exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/session_elapsed_text.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/session_exercise_card.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/set_row/logged_set_timed_row.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/set_row/plate_calculator_sheet.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/swap_exercise_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _EmptyProgressionRepo implements ProgressionRepository {
  @override
  Future<Result<ExercisePerformanceHistory?, Failure>>
      getLastExercisePerformance(String exerciseId) async =>
          const Success(null);

  @override
  Future<Result<List<ExercisePerformanceHistory>, Failure>>
      getRecentExercisePerformances(String exerciseId, {int limit = 2}) async =>
          const Success([]);
}

class _StubExerciseListNotifier extends ExerciseListNotifier {
  _StubExerciseListNotifier(super.ref, List<Exercise> exercises) {
    state = AsyncValue.data(exercises);
  }

  @override
  Future<void> loadExercises() async {}
}

void main() {
  late SharedPreferences prefs;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('v1.1.0 UTC timestamps & elapsed time', () {
    test('WorkoutSessionModel and LoggedSetModel serialize timestamps in UTC', () {
      final localStarted = DateTime(2026, 12, 29, 10, 0, 0);
      final localCompleted = DateTime(2026, 12, 29, 11, 5, 0);

      final sessionJson = WorkoutSessionModel(
        id: 'ws-1',
        userId: 'u-1',
        startedAt: localStarted,
        completedAt: localCompleted,
      ).toJson();
      expect(sessionJson['started_at'], endsWith('Z'));
      expect(sessionJson['completed_at'], endsWith('Z'));
      expect(
        DateTime.parse(sessionJson['started_at'] as String),
        localStarted.toUtc(),
      );

      final setJson = LoggedSetModel(
        id: 'ls-1',
        sessionExerciseId: 'se-1',
        setNumber: 1,
        weightKg: 80,
        repsCompleted: 10,
        completedAt: localCompleted,
      ).toJson();
      expect(setJson['completed_at'], endsWith('Z'));
      expect(
        DateTime.parse(setJson['completed_at'] as String),
        localCompleted.toUtc(),
      );
    });

    test('SessionElapsedText computes exact diff across UTC and local times', () {
      final localStart = DateTime(2026, 12, 29, 10, 0, 0);
      final utcEquivalent = localStart.toUtc();
      final tenMinutesLaterLocal = DateTime(2026, 12, 29, 10, 10, 30);

      expect(
        SessionElapsedText.computeElapsedSeconds(
          utcEquivalent,
          now: tenMinutesLaterLocal,
        ),
        630,
      );
      expect(
        SessionElapsedText.computeElapsedSeconds(
          localStart,
          now: tenMinutesLaterLocal.toUtc(),
        ),
        630,
      );
      expect(SessionElapsedText.formatElapsed(630), '10:30');
    });
  });

  group('v1.1.0 timed isometric exercises', () {
    test('Exercise.isTimedIsometric matches static holds and ignores regular lifts', () {
      const staticGrip = Exercise(
        id: '1',
        name: 'Pegada Estática',
        primaryMuscleGroup: 'arms',
        equipment: 'barbell',
      );
      const plank = Exercise(
        id: '2',
        name: 'Prancha Abdominal',
        primaryMuscleGroup: 'core',
        equipment: 'bodyweight',
      );
      const deadHang = Exercise(
        id: '3',
        name: 'Dead Hang',
        primaryMuscleGroup: 'back',
        equipment: 'bodyweight',
      );
      const bench = Exercise(
        id: '4',
        name: 'Supino Reto',
        primaryMuscleGroup: 'chest',
        equipment: 'barbell',
      );

      expect(staticGrip.isTimedIsometric, isTrue);
      expect(staticGrip.isTimed, isTrue);
      expect(plank.isTimedIsometric, isTrue);
      expect(deadHang.isTimedIsometric, isTrue);
      expect(bench.isTimedIsometric, isFalse);
      expect(bench.isTimed, isFalse);
    });
  });

  group('v1.1.0 barbell plate calculator', () {
    test('calculatePlatesPerSide computes greedy breakdown accurately', () {
      final sixty = calculatePlatesPerSide(
        totalWeightKg: 60,
        barWeightKg: 20,
      );
      expect(sixty.platesPerSide, [20.0]);
      expect(sixty.achievedTotalKg, 60.0);
      expect(sixty.remainderKg, 0.0);

      final hundred = calculatePlatesPerSide(
        totalWeightKg: 100,
        barWeightKg: 20,
      );
      expect(hundred.platesPerSide, [25.0, 15.0]);
      expect(hundred.achievedTotalKg, 100.0);

      final belowBar = calculatePlatesPerSide(
        totalWeightKg: 15,
        barWeightKg: 20,
      );
      expect(belowBar.platesPerSide, isEmpty);
      expect(belowBar.achievedTotalKg, 20.0);
    });
  });

  group('v1.1.0 undo SnackBar', () {
    testWidgets('renders Desfazer, invokes callback, and auto-dismisses', (
      tester,
    ) async {
      var undone = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => context.showUndoSnackBar(
                  'Série 1 desmarcada',
                  duration: const Duration(seconds: 4),
                  onUndo: () => undone = true,
                ),
                child: const Text('Trigger'),
              ),
            ),
          ),
        ),
      );

      // Verify action triggers callback
      await tester.tap(find.text('Trigger'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Série 1 desmarcada'), findsOneWidget);
      expect(find.text('Desfazer'), findsOneWidget);
      await tester.tap(find.text('Desfazer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(undone, isTrue);

      // Verify auto-dismiss after duration
      await tester.tap(find.text('Trigger'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Série 1 desmarcada'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.text('Série 1 desmarcada'), findsNothing);
    });
  });

  group('v1.1.0 warmup (AQ) non-counting set numbers', () {
    testWidgets('displays AQ followed by 1 and 2 instead of 2 and 3', (
      tester,
    ) async {
      const bench = Exercise(
        id: 'ex-bench',
        name: 'Supino Reto',
        primaryMuscleGroup: 'chest',
        equipment: 'barbell',
      );
      final se = SessionExercise(
        id: 'se-1',
        sessionId: 's-1',
        exerciseId: 'ex-bench',
        exercise: bench,
        targetSetsCount: 3,
        sets: const [
          LoggedSet(
            id: 'ls-aq',
            sessionExerciseId: 'se-1',
            setNumber: 1,
            setType: SetType.warmup,
            isWarmup: true,
            weightKg: 40,
            repsCompleted: 10,
          ),
          LoggedSet(
            id: 'ls-1',
            sessionExerciseId: 'se-1',
            setNumber: 2,
            setType: SetType.working,
            weightKg: 80,
            repsCompleted: 10,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            progressionRepositoryProvider.overrideWithValue(
              _EmptyProgressionRepo(),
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

      expect(find.text('AQ'), findsWidgets);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('3'), findsNothing);
    });
  });

  group('v1.1.0 SwapExerciseSheet ordering', () {
    testWidgets('lists same-muscle exercises before other used and catalog', (
      tester,
    ) async {
      const current = Exercise(
        id: 'ex-current',
        name: 'Supino Reto',
        primaryMuscleGroup: 'chest',
        equipment: 'barbell',
      );
      const sameUnused = Exercise(
        id: 'ex-same-new',
        name: 'Crucifixo Cabo',
        primaryMuscleGroup: 'chest',
        equipment: 'cable',
      );
      const sameUsed = Exercise(
        id: 'ex-same-used',
        name: 'Supino Inclinado',
        primaryMuscleGroup: 'chest',
        equipment: 'dumbbell',
      );
      const otherUsed = Exercise(
        id: 'ex-other-used',
        name: 'Agachamento Livre',
        primaryMuscleGroup: 'legs',
        equipment: 'barbell',
      );
      const otherCatalog = Exercise(
        id: 'ex-other-new',
        name: 'Rosca Direta',
        primaryMuscleGroup: 'biceps',
        equipment: 'barbell',
      );

      final historySession = WorkoutSession(
        id: 'hist-1',
        userId: 'u-1',
        workoutName: 'Anterior',
        startedAt: DateTime(2026, 12, 20, 10),
        status: SessionStatus.completed,
        exercises: const [
          SessionExercise(
            id: 'hse-1',
            sessionId: 'hist-1',
            exerciseId: 'ex-same-used',
            exercise: sameUsed,
            sets: [
              LoggedSet(
                id: 'hls-1',
                sessionExerciseId: 'hse-1',
                setNumber: 1,
                weightKg: 30,
                repsCompleted: 10,
              ),
            ],
          ),
          SessionExercise(
            id: 'hse-2',
            sessionId: 'hist-1',
            exerciseId: 'ex-other-used',
            exercise: otherUsed,
            sets: [
              LoggedSet(
                id: 'hls-2',
                sessionExerciseId: 'hse-2',
                setNumber: 1,
                weightKg: 100,
                repsCompleted: 8,
              ),
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            exerciseListStateProvider.overrideWith(
              (ref) => _StubExerciseListNotifier(ref, const [
                current,
                otherCatalog,
                otherUsed,
                sameUnused,
                sameUsed,
              ]),
            ),
            historyListProvider.overrideWith((_) async => [historySession]),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: SizedBox(
                height: 700,
                child: SwapExerciseSheet(
                  currentExercise: current,
                  embedded: true,
                  onSelect: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final sameUsedY = tester.getTopLeft(find.text('Supino Inclinado')).dy;
      final sameUnusedY = tester.getTopLeft(find.text('Crucifixo Cabo')).dy;
      final otherUsedY = tester.getTopLeft(find.text('Agachamento Livre')).dy;
      final otherCatalogY = tester.getTopLeft(find.text('Rosca Direta')).dy;

      expect(sameUsedY, lessThan(sameUnusedY));
      expect(sameUnusedY, lessThan(otherUsedY));
      expect(otherUsedY, lessThan(otherCatalogY));
      expect(find.text('Mesmo grupo muscular'), findsOneWidget);
      expect(find.text('Outros usados por você'), findsOneWidget);
      expect(find.text('Catálogo completo'), findsOneWidget);
    });
  });

  group('v1.1.0 LoggedSetTimedRow live stopwatch', () {
    testWidgets('Start -> Pause -> Concluir logs elapsed seconds', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        int? completedSeconds;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: LoggedSetTimedRow(
                setNumber: 1,
                isCardio: false,
                isDone: false,
                hasPendingEdit: false,
                isSaving: false,
                durationSeconds: 45,
                targetSeconds: 45,
                weightKg: 0,
                onDurationChanged: (_) {},
                onStepDuration: (_) {},
                onEditDurationDialog: () {},
                onCheckPressed: () {},
                onCompleteWithDuration: (seconds) => completedSeconds = seconds,
              ),
            ),
          ),
        );

        expect(find.text('Start'), findsOneWidget);
        await tester.tap(find.text('Start'));
        await tester.pump();

        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 1100)),
        );
        await tester.pump();

        // Pause reveals Retomar + Concluir buttons
        await tester.tap(
          find.bySemanticsLabel(RegExp('Pausar temporizador da série 1')),
        );
        await tester.pump();
        expect(find.text('Concluir'), findsOneWidget);
        expect(find.textContaining('Retomar'), findsOneWidget);

        await tester.tap(find.text('Concluir'));
        await tester.pump();
        expect(completedSeconds, isNotNull);
        expect(completedSeconds!, greaterThanOrEqualTo(1));
      } finally {
        semanticsHandle.dispose();
      }
    });
  });
}
