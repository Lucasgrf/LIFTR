import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:personal_fitness_os/core/storage/shared_preferences_provider.dart';
import 'package:personal_fitness_os/core/theme/app_theme.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/history/data/services/recap_export_service.dart';
import 'package:personal_fitness_os/features/history/domain/services/liftr_recap_service.dart';
import 'package:personal_fitness_os/features/history/domain/services/muscle_volume_heatmap_service.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/screens/history_screen.dart';
import 'package:personal_fitness_os/features/history/presentation/screens/liftr_recap_screen.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/anatomical_body_heatmap.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/session_exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRecapExportService extends RecapExportService {
  _FakeRecapExportService();

  int exportCalls = 0;
  String? lastSlug;

  @override
  Future<RecapExportResult> captureAndShareResult({
    required GlobalKey boundaryKey,
    required String slug,
    String? shareText,
  }) async {
    exportCalls++;
    lastSlug = slug;
    return RecapExportResult(
      status: RecapExportStatus.shared,
      filePath: '/tmp/recaps/liftr_recap_$slug.png',
    );
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
  });

  final now = DateTime.now();
  const bench = Exercise(
    id: 'ex-bench',
    name: 'Supino Reto',
    primaryMuscleGroup: 'chest',
    secondaryMuscles: ['triceps'],
    equipment: 'barbell',
  );
  const squat = Exercise(
    id: 'ex-squat',
    name: 'Agachamento Livre',
    primaryMuscleGroup: 'legs',
    equipment: 'barbell',
  );

  WorkoutSession makeSession({
    required String id,
    required DateTime date,
    required double benchKg,
    required double squatKg,
  }) =>
      WorkoutSession(
        id: id,
        userId: 'u-1',
        workoutName: 'Full Body',
        startedAt: date.subtract(const Duration(minutes: 60)),
        completedAt: date,
        durationSeconds: 3600,
        status: SessionStatus.completed,
        exercises: [
          SessionExercise(
            id: 'se-b-$id',
            sessionId: id,
            exerciseId: 'ex-bench',
            exercise: bench,
            sets: [
              LoggedSet(
                id: 'ls-b1-$id',
                sessionExerciseId: 'se-b-$id',
                setNumber: 1,
                weightKg: benchKg,
                repsCompleted: 10,
              ),
              LoggedSet(
                id: 'ls-b2-$id',
                sessionExerciseId: 'se-b-$id',
                setNumber: 2,
                weightKg: benchKg,
                repsCompleted: 10,
              ),
            ],
          ),
          SessionExercise(
            id: 'se-s-$id',
            sessionId: id,
            exerciseId: 'ex-squat',
            exercise: squat,
            sets: [
              LoggedSet(
                id: 'ls-s1-$id',
                sessionExerciseId: 'se-s-$id',
                setNumber: 1,
                weightKg: squatKg,
                repsCompleted: 8,
              ),
            ],
          ),
        ],
      );

  final sampleSessions = [
    makeSession(
      id: 's-1',
      date: DateTime(now.year, now.month, 2, 10),
      benchKg: 70,
      squatKg: 100,
    ),
    makeSession(
      id: 's-2',
      date: DateTime(now.year, now.month, 3, 10),
      benchKg: 80,
      squatKg: 115,
    ),
    makeSession(
      id: 's-other-month',
      date: DateTime(now.year, now.month == 1 ? 2 : 1, 10, 10),
      benchKg: 60,
      squatKg: 90,
    ),
  ];

  group('LiftrRecapService', () {
    test('aggregates annual vs monthly totals, streaks, analogy and evolutions',
        () {
      final annual = LiftrRecapService.build(
        sessions: sampleSessions,
        period: RecapPeriod.annual,
        year: now.year,
      );
      expect(annual.totalWorkouts, 3);
      expect(annual.totalHours, closeTo(3.0, 0.01));
      expect(annual.longestStreakDays, 2);
      expect(annual.topMuscle, AnatomicalMuscle.chest);
      expect(annual.signatureExerciseName, 'Supino Reto');
      expect(annual.topEvolutions.first.exerciseName, 'Agachamento Livre');
      expect(annual.topEvolutions.first.weightDeltaKg, 25);

      final monthly = LiftrRecapService.build(
        sessions: sampleSessions,
        period: RecapPeriod.monthly,
        year: now.year,
        month: now.month,
      );
      expect(monthly.totalWorkouts, 2);
      expect(monthly.totalVolumeKg, greaterThan(0));
      expect(monthly.tonnageAnalogy, isNotEmpty);
    });

    test('formats tonnage analogies across ranges', () {
      expect(LiftrRecapService.formatTonnageAnalogy(1200), contains('moto'));
      expect(LiftrRecapService.formatTonnageAnalogy(12000), contains('carro'));
      expect(LiftrRecapService.formatTonnageAnalogy(60000), contains('elefante'));
      expect(LiftrRecapService.formatTonnageAnalogy(180000), contains('aviões'));
    });
  });

  group('v1.7.0 Widget Tests', () {
    testWidgets(
      'LiftrRecapScreen navigates all 5 slides, toggles Anual/Mensal, exports PNG at 320dp @ 2.0x',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final fakeExporter = _FakeRecapExportService();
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
              historyListProvider.overrideWith((_) async => sampleSessions),
              recapExportServiceProvider.overrideWithValue(fakeExporter),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(320, 900),
                  textScaler: TextScaler.linear(2.0),
                ),
                child: LiftrRecapScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('1 / 5'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);

        // Slide 2: Tonelagem
        await tester.tap(find.text('Próximo'));
        await tester.pumpAndSettle();
        expect(find.text('2 / 5'), findsOneWidget);
        expect(find.text('Tonelagem total'), findsOneWidget);

        // Slide 3: Mapa Corporal
        await tester.tap(find.text('Próximo'));
        await tester.pumpAndSettle();
        expect(find.text('3 / 5'), findsOneWidget);
        expect(find.byType(AnatomicalBodyHeatmap), findsOneWidget);

        // Slide 4: Top 3 Evoluções
        await tester.tap(find.text('Próximo'));
        await tester.pumpAndSettle();
        expect(find.text('4 / 5'), findsOneWidget);
        expect(find.text('Top 3 evoluções'), findsOneWidget);

        // Slide 5: Poster 9:16 + Export PNG
        await tester.tap(find.text('Próximo'));
        await tester.pumpAndSettle();
        expect(find.text('5 / 5'), findsOneWidget);

        await tester.tap(find.text('Exportar PNG (Stories)'));
        await tester.pumpAndSettle();
        expect(fakeExporter.exportCalls, 1);

        // Switch to Mensal resets to slide 1
        await tester.ensureVisible(find.text('Mensal'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mensal'));
        await tester.pumpAndSettle();
        expect(find.text('1 / 5'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('LiftrRecapScreen shows empty state when no workouts exist',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            historyListProvider.overrideWith((_) async => const []),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const LiftrRecapScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Sem treinos em'), findsOneWidget);
    });

    testWidgets('HistoryScreen displays accessible Recap button in header',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            historyListProvider.overrideWith((_) async => sampleSessions),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const HistoryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Recap'), findsOneWidget);
    });
  });
}
