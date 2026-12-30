import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:personal_fitness_os/core/errors/failures.dart';
import 'package:personal_fitness_os/core/errors/result.dart';
import 'package:personal_fitness_os/core/storage/shared_preferences_provider.dart';
import 'package:personal_fitness_os/core/theme/app_theme.dart';
import 'package:personal_fitness_os/features/body/domain/entities/body_measurement_entry.dart';
import 'package:personal_fitness_os/features/body/domain/entities/weight_entry.dart';
import 'package:personal_fitness_os/features/body/domain/entities/weight_stats.dart';
import 'package:personal_fitness_os/features/body/presentation/providers/body_measurements_provider.dart';
import 'package:personal_fitness_os/features/body/presentation/providers/weight_providers.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/progress_exercises_view.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/progress_weight_view.dart';
import 'package:personal_fitness_os/features/progression/domain/entities/exercise_performance_history.dart';
import 'package:personal_fitness_os/features/progression/domain/repositories/progression_repository.dart';
import 'package:personal_fitness_os/features/progression/domain/services/plateau_deload_service.dart';
import 'package:personal_fitness_os/features/progression/presentation/providers/progression_providers.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/session_exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/session_exercise_card.dart';
import 'package:personal_fitness_os/routing/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _EmptyProgRepo implements ProgressionRepository {
  @override
  Future<Result<ExercisePerformanceHistory?, Failure>>
      getLastExercisePerformance(String exerciseId) async =>
          const Success(null);

  @override
  Future<Result<List<ExercisePerformanceHistory>, Failure>>
      getRecentExercisePerformances(String exerciseId, {int limit = 2}) async =>
          const Success([]);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
  });

  const bench = Exercise(
    id: 'ex-bench',
    name: 'Supino Reto',
    primaryMuscleGroup: 'chest',
    equipment: 'barbell',
  );

  WorkoutSession makeSession({
    required String id,
    required DateTime date,
    required double weightKg,
    required int reps,
    double? rpe,
    bool isFailure = false,
  }) =>
      WorkoutSession(
        id: id,
        userId: 'u-1',
        workoutName: 'Upper A',
        startedAt: date.subtract(const Duration(minutes: 45)),
        completedAt: date,
        durationSeconds: 2700,
        status: SessionStatus.completed,
        perceivedExertion: rpe,
        exercises: [
          SessionExercise(
            id: 'se-$id',
            sessionId: id,
            exerciseId: 'ex-bench',
            exercise: bench,
            targetSetsCount: 3,
            targetRepsMin: 8,
            targetRepsMax: 12,
            sets: [
              LoggedSet(
                id: 'ls-$id-1',
                sessionExerciseId: 'se-$id',
                setNumber: 1,
                weightKg: weightKg,
                repsCompleted: reps,
                isFailure: isFailure,
              ),
              LoggedSet(
                id: 'ls-$id-2',
                sessionExerciseId: 'se-$id',
                setNumber: 2,
                weightKg: weightKg,
                repsCompleted: reps,
              ),
            ],
          ),
        ],
      );

  group('PlateauDeloadService', () {
    test('flags 3 stalled sessions and suggests -12.5% rounded deload weight',
        () {
      final sessions = [
        makeSession(id: 's3', date: DateTime(2026, 12, 20), weightKg: 80, reps: 9),
        makeSession(id: 's2', date: DateTime(2026, 12, 16), weightKg: 80, reps: 9),
        makeSession(id: 's1', date: DateTime(2026, 12, 12), weightKg: 80, reps: 9),
      ];
      final summary = PlateauDeloadService.analyze(sessions);
      expect(summary.plateauedExercises.length, 1);
      final insight = summary.plateauedExercises.first;
      expect(insight.stalledSessionsCount, 3);
      expect(insight.suggestedDeloadWeightKg, 70.0); // 80 * 0.875
      expect(insight.tips.length, 3);
    });

    test('flags performance drop with elevated effort (RPE >= 8.5)', () {
      final sessions = [
        makeSession(
          id: 's2',
          date: DateTime(2026, 12, 20),
          weightKg: 80,
          reps: 7,
          rpe: 9.0,
        ),
        makeSession(
          id: 's1',
          date: DateTime(2026, 12, 16),
          weightKg: 80,
          reps: 10,
          rpe: 8.5,
        ),
      ];
      final summary = PlateauDeloadService.analyze(sessions);
      expect(summary.plateauedExercises.length, 1);
      expect(summary.plateauedExercises.first.isPerformanceDrop, isTrue);
      expect(summary.shouldSuggestDeloadWeek, isTrue);
    });

    test('ignores exercises that are progressing normally', () {
      final sessions = [
        makeSession(id: 's3', date: DateTime(2026, 12, 20), weightKg: 80, reps: 11),
        makeSession(id: 's2', date: DateTime(2026, 12, 16), weightKg: 80, reps: 10),
        makeSession(id: 's1', date: DateTime(2026, 12, 12), weightKg: 80, reps: 9),
      ];
      final summary = PlateauDeloadService.analyze(sessions);
      expect(summary.plateauedExercises, isEmpty);
      expect(summary.shouldSuggestDeloadWeek, isFalse);
    });
  });

  group('BodyMeasurementsEntry & Notifier', () {
    test('roundtrips JSON and persists/computes deltas/deletes', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final notifier = BodyMeasurementsNotifier(prefs: prefs, userId: 'u-1');

      await notifier.addEntry(
        measuredAt: DateTime(2026, 12, 1),
        waistCm: 84.0,
        armCm: 37.5,
      );
      await notifier.addEntry(
        measuredAt: DateTime(2026, 12, 15),
        waistCm: 82.5,
        armCm: 38.0,
      );

      final waist = notifier.metricSummary((e) => e.waistCm);
      expect(waist.latest, 82.5);
      expect(waist.delta, closeTo(-1.5, 0.01));

      final reloaded = BodyMeasurementsNotifier(prefs: prefs, userId: 'u-1');
      expect(reloaded.state.length, 2);
      final encoded = BodyMeasurementEntry.fromJson(reloaded.state.first.toJson());
      expect(encoded.waistCm, 82.5);

      await reloaded.deleteEntry(reloaded.state.first.id);
      expect(reloaded.state.length, 1);
    });
  });

  group('v1.6.0 Widget Tests', () {
    testWidgets(
      'ProgressExercisesView displays plateau card and opens deload plan sheet',
      (tester) async {
        final sessions = [
          makeSession(id: 's3', date: DateTime(2026, 12, 20), weightKg: 80, reps: 9),
          makeSession(id: 's2', date: DateTime(2026, 12, 16), weightKg: 80, reps: 9),
          makeSession(id: 's1', date: DateTime(2026, 12, 12), weightKg: 80, reps: 9),
        ];

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              historyListProvider.overrideWith((_) async => sessions),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: const Scaffold(
                body: SingleChildScrollView(
                  child: ProgressExercisesView(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('1 exercício em platô'), findsOneWidget);
        await tester.tap(find.text('Ver plano de deload'));
        await tester.pumpAndSettle();

        expect(find.text('Plano de deload'), findsOneWidget);
        expect(find.textContaining('70 kg'), findsOneWidget);
      },
    );

    testWidgets(
      'SessionExerciseCard renders plateau banner and opens deload sheet',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        const insight = ExercisePlateauInsight(
          exerciseId: 'ex-bench',
          exerciseName: 'Supino Reto',
          stalledSessionsCount: 3,
          latestWeightKg: 80,
          suggestedDeloadWeightKg: 70,
          isPerformanceDrop: false,
          reason: 'Sem evolução há 3 sessões.',
          tips: [
            DeloadActionTip(
              kind: DeloadActionKind.reduceWeight,
              title: 'Deload de carga (−12%)',
              subtitle: 'Use 70 kg por 1 semana.',
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              progressionRepositoryProvider.overrideWithValue(_EmptyProgRepo()),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: SessionExerciseCard(
                    sessionExercise: const SessionExercise(
                      id: 'se-1',
                      sessionId: 's-now',
                      exerciseId: 'ex-bench',
                      exercise: bench,
                    ),
                    plateauInsight: insight,
                    onLogSet: ({
                      required sessionExerciseId,
                      required setNumber,
                      required setType,
                      required weightKg,
                      required repsCompleted,
                      durationSeconds,
                      rirActual,
                      restSeconds = 90,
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

        expect(find.textContaining('Platô detectado'), findsOneWidget);
        await tester.tap(find.text('Opções'));
        await tester.pumpAndSettle();
        expect(find.text('Sugestão de deload'), findsOneWidget);
        expect(find.text('Use 70 kg por 1 semana.'), findsOneWidget);
      },
    );

    testWidgets(
      'ProgressWeightView logs body measurements at 320dp @ 2.0x without overflow',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        tester.view.physicalSize = const Size(320, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              activeUserIdProvider.overrideWith((_) => 'u-1'),
              weightHistoryProvider.overrideWith(
                (_) async => [
                  WeightEntry(
                    id: 'w-1',
                    weightKg: 78.4,
                    measuredAt: DateTime(2026, 12, 29),
                  ),
                ],
              ),
              weightStatsProvider.overrideWith(
                (_) async => const WeightStats(deltaVsPreviousWeekKg: -0.2),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 900),
                  textScaler: TextScaler.linear(2.0),
                ),
                child: const Scaffold(
                  body: SingleChildScrollView(
                    child: ProgressWeightView(),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Medidas corporais'), findsOneWidget);

        await tester.ensureVisible(find.text('Registrar medidas'));
        await tester.tap(find.text('Registrar medidas'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, '82,5');
        await tester.ensureVisible(find.text('Salvar medidas'));
        await tester.tap(find.text('Salvar medidas'));
        await tester.pumpAndSettle();

        expect(find.text('82,5 cm'), findsOneWidget);
        expect(find.text('Histórico'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
