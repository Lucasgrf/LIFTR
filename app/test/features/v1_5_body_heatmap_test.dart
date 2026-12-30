import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/core/network/connectivity_providers.dart';
import 'package:personal_fitness_os/core/storage/shared_preferences_provider.dart';
import 'package:personal_fitness_os/core/theme/app_theme.dart';
import 'package:personal_fitness_os/core/widgets/liftr_completion_stamp.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/history/domain/services/muscle_volume_heatmap_service.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/screens/history_screen.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/anatomical_body_heatmap.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/session_exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/screens/session_summary_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _EmptyPlansNotifier extends TrainingPlansNotifier {
  _EmptyPlansNotifier(super.ref) {
    state = const AsyncValue.data([]);
  }

  @override
  Future<void> loadPlans() async {}
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
  });

  final now = DateTime(2026, 12, 30, 12, 0);

  const bench = Exercise(
    id: 'ex-bench',
    name: 'Supino Reto',
    primaryMuscleGroup: 'chest',
    secondaryMuscles: ['triceps', 'shoulders'],
    equipment: 'barbell',
  );
  const row = Exercise(
    id: 'ex-row',
    name: 'Remada Curvada',
    primaryMuscleGroup: 'back',
    secondaryMuscles: ['biceps'],
    equipment: 'barbell',
  );
  const squat = Exercise(
    id: 'ex-squat',
    name: 'Agachamento Livre',
    primaryMuscleGroup: 'legs',
    secondaryMuscles: ['glutes'],
    equipment: 'barbell',
  );
  const stiff = Exercise(
    id: 'ex-stiff',
    name: 'Stiff com Barra',
    primaryMuscleGroup: 'legs',
    secondaryMuscles: ['glutes'],
    equipment: 'barbell',
  );

  WorkoutSession makeSession({
    required String id,
    required String name,
    required DateTime date,
    required List<SessionExercise> exercises,
  }) =>
      WorkoutSession(
        id: id,
        userId: 'u-1',
        workoutName: name,
        startedAt: date.subtract(const Duration(minutes: 50)),
        completedAt: date,
        durationSeconds: 3000,
        status: SessionStatus.completed,
        exercises: exercises,
      );

  final recentUpper = makeSession(
    id: 's-upper',
    name: 'Upper A',
    date: now.subtract(const Duration(days: 1)),
    exercises: const [
      SessionExercise(
        id: 'se-bench',
        sessionId: 's-upper',
        exerciseId: 'ex-bench',
        exercise: bench,
        sets: [
          LoggedSet(id: '1', sessionExerciseId: 'se-bench', setNumber: 1, setType: SetType.warmup, isWarmup: true, weightKg: 40, repsCompleted: 8),
          LoggedSet(id: '2', sessionExerciseId: 'se-bench', setNumber: 2, weightKg: 80, repsCompleted: 10),
          LoggedSet(id: '3', sessionExerciseId: 'se-bench', setNumber: 3, weightKg: 80, repsCompleted: 10),
          LoggedSet(id: '4', sessionExerciseId: 'se-bench', setNumber: 4, weightKg: 80, repsCompleted: 10),
          LoggedSet(id: '5', sessionExerciseId: 'se-bench', setNumber: 5, weightKg: 80, repsCompleted: 10),
        ],
      ),
      SessionExercise(
        id: 'se-row',
        sessionId: 's-upper',
        exerciseId: 'ex-row',
        exercise: row,
        sets: [
          LoggedSet(id: '6', sessionExerciseId: 'se-row', setNumber: 1, weightKg: 70, repsCompleted: 10),
          LoggedSet(id: '7', sessionExerciseId: 'se-row', setNumber: 2, weightKg: 70, repsCompleted: 10),
        ],
      ),
    ],
  );

  final olderLegs = makeSession(
    id: 's-legs',
    name: 'Lower A',
    date: now.subtract(const Duration(days: 14)),
    exercises: const [
      SessionExercise(
        id: 'se-squat',
        sessionId: 's-legs',
        exerciseId: 'ex-squat',
        exercise: squat,
        sets: [
          LoggedSet(id: '8', sessionExerciseId: 'se-squat', setNumber: 1, weightKg: 100, repsCompleted: 8),
          LoggedSet(id: '9', sessionExerciseId: 'se-squat', setNumber: 2, weightKg: 100, repsCompleted: 8),
        ],
      ),
      SessionExercise(
        id: 'se-stiff',
        sessionId: 's-legs',
        exerciseId: 'ex-stiff',
        exercise: stiff,
        sets: [
          LoggedSet(id: '10', sessionExerciseId: 'se-stiff', setNumber: 1, weightKg: 80, repsCompleted: 10),
        ],
      ),
    ],
  );

  group('MuscleVolumeHeatmapService', () {
    test('normalizes PT-BR/EN names and disambiguates legs & arms', () {
      expect(MuscleVolumeHeatmapService.resolveMuscle('chest'), AnatomicalMuscle.chest);
      expect(MuscleVolumeHeatmapService.resolveMuscle('Peitoral'), AnatomicalMuscle.chest);
      expect(MuscleVolumeHeatmapService.resolveMuscle('costas'), AnatomicalMuscle.lats);
      expect(MuscleVolumeHeatmapService.resolveMuscle('legs', exerciseName: 'Stiff com Barra'), AnatomicalMuscle.hamstrings);
      expect(MuscleVolumeHeatmapService.resolveMuscle('pernas', exerciseName: 'Agachamento Livre'), AnatomicalMuscle.quads);
      expect(MuscleVolumeHeatmapService.resolveMuscle('braços', exerciseName: 'Tríceps Corda'), AnatomicalMuscle.triceps);
    });

    test('weights 1.0x primary and 0.5x secondary excluding warmups', () {
      final report = MuscleVolumeHeatmapService.computeForPeriod(
        sessions: [recentUpper],
        period: HeatmapPeriod.day,
        referenceNow: now,
        singleSession: recentUpper,
      );
      expect(report.entriesByMuscle[AnatomicalMuscle.chest]!.effectiveSets, 4.0);
      expect(report.entriesByMuscle[AnatomicalMuscle.triceps]!.effectiveSets, 2.0);
      expect(report.entriesByMuscle[AnatomicalMuscle.shoulders]!.effectiveSets, 2.0);
      expect(report.entriesByMuscle[AnatomicalMuscle.lats]!.effectiveSets, 2.0);
      expect(report.entriesByMuscle[AnatomicalMuscle.biceps]!.effectiveSets, 1.0);
    });

    test('filters week vs month periods accurately and computes balance', () {
      final week = MuscleVolumeHeatmapService.computeForPeriod(
        sessions: [recentUpper, olderLegs],
        period: HeatmapPeriod.week,
        referenceNow: now,
      );
      expect(week.sessionsCount, 1);
      expect(week.entriesByMuscle[AnatomicalMuscle.quads]!.effectiveSets, 0.0);
      expect(week.entriesByMuscle[AnatomicalMuscle.chest]!.zone, MuscleVolumeZone.below);

      final month = MuscleVolumeHeatmapService.computeForPeriod(
        sessions: [recentUpper, olderLegs],
        period: HeatmapPeriod.month,
        referenceNow: now,
      );
      expect(month.sessionsCount, 2);
      expect(month.entriesByMuscle[AnatomicalMuscle.quads]!.effectiveSets, 2.0);
      expect(month.entriesByMuscle[AnatomicalMuscle.hamstrings]!.effectiveSets, 1.0);
      expect(month.pushSets, greaterThan(0));
      expect(month.pullSets, greaterThan(0));
      expect(month.upperSets, greaterThan(0));
      expect(month.lowerSets, greaterThan(0));
    });
  });

  group('v1.5.0 Widget Tests', () {
    testWidgets(
      'AnatomicalBodyHeatmap renders front & back and reports selection at 320dp @ 2.0x',
      (tester) async {
        tester.view.physicalSize = const Size(320, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final report = MuscleVolumeHeatmapService.computeForPeriod(
          sessions: [recentUpper],
          period: HeatmapPeriod.day,
          referenceNow: now,
          singleSession: recentUpper,
        );
        AnatomicalMuscle? tapped;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 900),
                textScaler: TextScaler.linear(2.0),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: AnatomicalBodyHeatmap(
                    report: report,
                    onSelectMuscle: (m) => tapped = m,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('FRENTE'), findsOneWidget);
        expect(find.text('COSTAS'), findsOneWidget);

        await tester.tap(find.text('Peitoral'));
        await tester.pumpAndSettle();
        expect(tapped, AnatomicalMuscle.chest);
      },
    );

    testWidgets(
      'HistoryScreen switches to Corpo tab and toggles Dia / Semana / Mês',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final todayUpper = makeSession(
          id: 's-today',
          name: 'Upper Today',
          date: DateTime.now().subtract(const Duration(hours: 2)),
          exercises: recentUpper.exercises,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              historyListProvider.overrideWith((_) async => [todayUpper]),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const HistoryScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Corpo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Corpo'));
        await tester.pumpAndSettle();

        expect(find.byType(AnatomicalBodyHeatmap), findsOneWidget);
        expect(find.text('Volume semanal vs. faixa MEV–MRV'), findsOneWidget);

        await tester.tap(find.text('Mês'));
        await tester.pumpAndSettle();
        expect(find.text('Equilíbrio do mês (30 dias)'), findsOneWidget);

        await tester.tap(find.text('Dia'));
        await tester.pumpAndSettle();
        expect(find.text('Impacto do treino'), findsOneWidget);
      },
    );

    testWidgets(
      'SessionSummaryScreen embeds compact day muscle heatmap below card without moving FEITO stamp',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              liveSessionDetailProvider('s-upper')
                  .overrideWith((_) async => recentUpper),
              historyListProvider.overrideWith((_) async => [recentUpper]),
              isOnlineStreamProvider.overrideWith((_) => Stream.value(true)),
              trainingPlansStateProvider.overrideWith(
                (ref) => _EmptyPlansNotifier(ref),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: const SessionSummaryScreen(sessionId: 's-upper'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LiftrCompletionStamp), findsOneWidget);
        expect(find.text('Músculos trabalhados'), findsOneWidget);
        expect(find.byType(AnatomicalBodyHeatmap), findsOneWidget);
      },
    );
  });
}
