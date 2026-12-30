import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/core/errors/failures.dart';
import 'package:personal_fitness_os/core/errors/result.dart';
import 'package:personal_fitness_os/core/network/connectivity_providers.dart';
import 'package:personal_fitness_os/core/storage/shared_preferences_provider.dart';
import 'package:personal_fitness_os/core/theme/app_theme.dart';
import 'package:personal_fitness_os/core/widgets/liftr_completion_stamp.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/progression/domain/entities/exercise_performance_history.dart';
import 'package:personal_fitness_os/features/progression/domain/repositories/progression_repository.dart';
import 'package:personal_fitness_os/features/progression/presentation/providers/progression_providers.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';
import 'package:personal_fitness_os/features/workout_session/data/models/logged_set_model.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/session_exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/domain/services/personal_record_service.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/unilateral_load_provider.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/screens/session_summary_screen.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/logged_set_row.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/session_exercise_card.dart';
import 'package:personal_fitness_os/routing/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _EmptyProgressionRepository implements ProgressionRepository {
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

  const dumbbellRow = Exercise(
    id: 'ex-row',
    name: 'Remada Serrote',
    primaryMuscleGroup: 'back',
    equipment: 'dumbbell',
  );

  final priorSession = WorkoutSession(
    id: 's-prev',
    userId: 'u-1',
    workoutId: 'w-a',
    workoutName: 'Upper A',
    startedAt: DateTime(2026, 12, 1, 10, 0),
    completedAt: DateTime(2026, 12, 1, 11, 0),
    status: SessionStatus.completed,
    durationSeconds: 3600,
    exercises: const [
      SessionExercise(
        id: 'se-prev',
        sessionId: 's-prev',
        exerciseId: 'ex-bench',
        exercise: bench,
        sets: [
          LoggedSet(
            id: 'ls-prev-1',
            sessionExerciseId: 'se-prev',
            setNumber: 1,
            weightKg: 80,
            repsCompleted: 8,
          ),
        ],
      ),
    ],
  );

  group('LoggedSetModel failure & myo_rep roundtrip (zero DB migration)', () {
    test('encodes isFailure via __FAIL__:1 keeping set_type working', () {
      const domain = LoggedSet(
        id: 'ls-1',
        sessionExerciseId: 'se-1',
        setNumber: 1,
        setType: SetType.working,
        weightKg: 80,
        repsCompleted: 10,
        rirActual: 0,
        isFailure: true,
        notes: 'Última travou',
      );
      final json = LoggedSetModel.fromDomain(domain).toJson();
      expect(json['set_type'], 'working');
      expect(json['set_type'], isNot('failure'));
      expect((json['notes'] as String), contains('__FAIL__:1'));

      final parsed = LoggedSetModel.fromJson(json).toDomain();
      expect(parsed.isFailure, isTrue);
      expect(parsed.setType, SetType.working);
      expect(parsed.notes, 'Última travou');
    });

    test('roundtrips myo_rep set_type cleanly', () {
      const domain = LoggedSet(
        id: 'ls-myo',
        sessionExerciseId: 'se-1',
        setNumber: 2,
        setType: SetType.myoRep,
        weightKg: 40,
        repsCompleted: 16,
      );
      final json = LoggedSetModel.fromDomain(domain).toJson();
      expect(json['set_type'], 'myo_rep');
      final parsed = LoggedSetModel.fromJson(json).toDomain();
      expect(parsed.setType, SetType.myoRep);
      expect(parsed.isWorkingSet, isTrue);
    });

    test('cleans failure, drops, and duration markers simultaneously', () {
      final raw = LoggedSetModel.attachFailureMarkerToNotes(
        LoggedSetModel.attachDropsMarkerToNotes(
          LoggedSetModel.attachDurationMarkerToNotes('Obs', 45),
          const [DropSetEntry(weightKg: 60, repsCompleted: 6)],
        ),
        true,
      );
      final parsed = LoggedSetModel.fromJson({
        'id': 'ls-mix',
        'session_exercise_id': 'se-1',
        'set_number': 1,
        'set_type': 'working',
        'weight_kg': 80,
        'reps_completed': 8,
        'notes': raw,
      }).toDomain();
      expect(parsed.isFailure, isTrue);
      expect(parsed.durationSeconds, 45);
      expect(parsed.dropSets.length, 1);
      expect(parsed.notes, 'Obs');
    });
  });

  group('Unilateral volume calculation', () {
    test('doubles volume when marked per side', () {
      const set = LoggedSet(
        id: 'ls-u',
        sessionExerciseId: 'se-u',
        setNumber: 1,
        weightKg: 24,
        repsCompleted: 10,
      );
      expect(set.volumeKg, 240);
      expect(set.effectiveVolumeKg(isPerSide: true), 480);

      final session = WorkoutSession(
        id: 's-u',
        userId: 'u-1',
        startedAt: DateTime(2026, 12, 2),
        exercises: const [
          SessionExercise(
            id: 'se-row',
            sessionId: 's-u',
            exerciseId: 'ex-row',
            exercise: dumbbellRow,
            sets: [set],
          ),
        ],
      );
      expect(session.totalVolumeKgWithUnilateral(const {}), 240);
      expect(session.totalVolumeKgWithUnilateral({'ex-row'}), 480);
    });

    test('detects likely unilateral exercises', () {
      expect(isLikelyUnilateralExercise(dumbbellRow), isTrue);
      expect(isLikelyUnilateralExercise(bench), isFalse);
    });
  });

  group('PersonalRecordService', () {
    test('estimates 1RM via Epley formula', () {
      expect(PersonalRecordService.estimate1Rm(100, 1), 100);
      expect(
        PersonalRecordService.estimate1Rm(80, 10),
        closeTo(80 * (1 + 10 / 30), 0.01),
      );
      expect(PersonalRecordService.estimate1Rm(0, 10), 0);
    });

    test('detects live PR hits and suppresses on first-ever session', () {
      const se = SessionExercise(
        id: 'se-1',
        sessionId: 's-2',
        exerciseId: 'ex-bench',
        exercise: bench,
      );
      const hitSet = LoggedSet(
        id: 'ls-1',
        sessionExerciseId: 'se-1',
        setNumber: 1,
        weightKg: 82.5,
        repsCompleted: 9,
      );
      expect(
        PersonalRecordService.evaluateSetPr(
          exercise: se,
          set: hitSet,
          baseline: null,
        ),
        isNull,
      );

      final baselines = PersonalRecordService.computeBaselines([priorSession]);
      final hit = PersonalRecordService.evaluateSetPr(
        exercise: se,
        set: hitSet,
        baseline: baselines['ex-bench'],
      );
      expect(hit, isNotNull);
      expect(
        hit!.kinds,
        containsAll([PrKind.maxWeight, PrKind.estimated1Rm, PrKind.setVolume]),
      );

      const warmup = LoggedSet(
        id: 'ls-w',
        sessionExerciseId: 'se-1',
        setNumber: 1,
        setType: SetType.warmup,
        isWarmup: true,
        weightKg: 100,
        repsCompleted: 10,
      );
      expect(
        PersonalRecordService.evaluateSetPr(
          exercise: se,
          set: warmup,
          baseline: baselines['ex-bench'],
        ),
        isNull,
      );
    });

    test('computes contextual goal hint within realistic rep range', () {
      final baselines = PersonalRecordService.computeBaselines([priorSession]);
      final hint = PersonalRecordService.computeGoalHint(
        weightKg: 80,
        targetRepsMin: 8,
        targetRepsMax: 12,
        baseline: baselines['ex-bench'],
      );
      expect(hint, isNotNull);
      expect(hint!.targetReps, 9);
      expect(hint.message, contains('9 reps'));
    });

    test('evaluateSessionPrs ignores sessions on or after current date', () {
      final current = WorkoutSession(
        id: 's-curr',
        userId: 'u-1',
        workoutId: 'w-a',
        workoutName: 'Upper A',
        startedAt: DateTime(2026, 12, 5, 10),
        completedAt: DateTime(2026, 12, 5, 11),
        status: SessionStatus.completed,
        exercises: const [
          SessionExercise(
            id: 'se-curr',
            sessionId: 's-curr',
            exerciseId: 'ex-bench',
            exercise: bench,
            sets: [
              LoggedSet(
                id: 'ls-c1',
                sessionExerciseId: 'se-curr',
                setNumber: 1,
                weightKg: 80,
                repsCompleted: 10,
              ),
            ],
          ),
        ],
      );
      final prs = PersonalRecordService.evaluateSessionPrs(
        session: current,
        historySessions: [priorSession, current],
      );
      expect(prs.length, 1);
      expect(prs.first.exerciseName, 'Supino Reto');
      expect(prs.first.kinds, contains(PrKind.estimated1Rm));
    });
  });

  group('v1.3.0 Widget Tests', () {
    testWidgets('LoggedSetRow picker exposes Falha (F) and Myo-Reps (MYO)',
        (tester) async {
      SetType? savedType;
      bool? savedFailure;
      int? savedRir;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: LoggedSetRow(
                setNumber: 1,
                defaultWeight: 60,
                defaultReps: 10,
                isExpanded: true,
                onSave: ({
                  required weightKg,
                  required repsCompleted,
                  durationSeconds,
                  rirActual,
                  required setType,
                  isFailure = false,
                  dropSets = const [],
                  existingSetId,
                }) async {
                  savedType = setType;
                  savedFailure = isFailure;
                  savedRir = rirActual;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open set type picker via long-press on set badge and select Falha (F)
      await tester.longPress(find.text('1'));
      await tester.pumpAndSettle();
      expect(find.text('Falha (F)'), findsOneWidget);
      expect(find.text('Myo-Reps / Rest-Pause (MYO)'), findsOneWidget);
      await tester.tap(find.text('Falha (F)'));
      await tester.pumpAndSettle();
      expect(find.text('F'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Marcar série 1 como concluída'));
      await tester.pumpAndSettle();
      expect(savedType, SetType.working);
      expect(savedFailure, isTrue);
      expect(savedRir, 0);

      // Tap badge to cycle directly from Falha (F) -> Myo-Reps (MYO)
      await tester.tap(find.text('F'));
      await tester.pumpAndSettle();
      expect(find.text('MYO'), findsOneWidget);

      // Also verify long-press picker shows Myo-Reps selected
      await tester.longPress(find.text('MYO'));
      await tester.pumpAndSettle();
      expect(find.text('Myo-Reps / Rest-Pause (MYO)'), findsOneWidget);
      await tester.tap(find.text('Myo-Reps / Rest-Pause (MYO)'));
      await tester.pumpAndSettle();
      expect(find.text('MYO'), findsOneWidget);
    });

    testWidgets(
      'SessionExerciseCard shows PR goal hint, PR badge, and unilateral toggle at 320dp @ 2.0x',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        tester.view.physicalSize = const Size(320, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        const se = SessionExercise(
          id: 'se-row',
          sessionId: 's-curr',
          exerciseId: 'ex-row',
          exercise: dumbbellRow,
          targetSetsCount: 2,
          targetRepsMin: 8,
          targetRepsMax: 12,
          sets: [
            LoggedSet(
              id: 'ls-1',
              sessionExerciseId: 'se-row',
              setNumber: 1,
              weightKg: 26,
              repsCompleted: 10,
            ),
          ],
        );
        const baseline = ExercisePrBaseline(
          bestWeightKg: 24,
          bestEstimated1Rm: 32,
          bestSetVolumeKg: 240,
          priorSessionsCount: 2,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              activeUserIdProvider.overrideWith((_) => 'u-1'),
              progressionRepositoryProvider
                  .overrideWithValue(_EmptyProgressionRepository()),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 900),
                  textScaler: TextScaler.linear(2.0),
                ),
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: SessionExerciseCard(
                      sessionExercise: se,
                      prBaseline: baseline,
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
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('PR'), findsOneWidget);
        expect(find.text('Novo PR batido neste exercício!'), findsOneWidget);
        expect(find.text('Carga total'), findsOneWidget);

        await tester.ensureVisible(find.text('Carga total'));
        await tester.tap(find.text('Carga total'));
        await tester.pumpAndSettle();
        expect(find.text('Por lado (×2)'), findsOneWidget);
        expect(find.text('KG/LADO'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'SessionSummaryScreen shows PR section without touching FEITO stamp',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final current = WorkoutSession(
          id: 's-curr',
          userId: 'u-1',
          workoutId: 'w-a',
          workoutName: 'Upper A',
          startedAt: DateTime(2026, 12, 5, 10),
          completedAt: DateTime(2026, 12, 5, 11),
          status: SessionStatus.completed,
          durationSeconds: 3600,
          exercises: const [
            SessionExercise(
              id: 'se-curr',
              sessionId: 's-curr',
              exerciseId: 'ex-bench',
              exercise: bench,
              targetSetsCount: 1,
              sets: [
                LoggedSet(
                  id: 'ls-c1',
                  sessionExerciseId: 'se-curr',
                  setNumber: 1,
                  weightKg: 85,
                  repsCompleted: 10,
                  isFailure: true,
                ),
              ],
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              activeUserIdProvider.overrideWith((_) => 'u-1'),
              liveSessionDetailProvider('s-curr')
                  .overrideWith((_) async => current),
              historyListProvider
                  .overrideWith((_) async => [priorSession, current]),
              isOnlineStreamProvider.overrideWith((_) => Stream.value(true)),
              trainingPlansStateProvider.overrideWith(
                (ref) => _EmptyPlansNotifier(ref),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const SessionSummaryScreen(sessionId: 's-curr'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LiftrCompletionStamp), findsOneWidget);
        expect(find.text('Recordes da sessão (1)'), findsOneWidget);
        expect(find.text('PR'), findsOneWidget);
        expect(find.textContaining('1 até a falha'), findsOneWidget);
      },
    );
  });
}

class _EmptyPlansNotifier extends TrainingPlansNotifier {
  _EmptyPlansNotifier(super.ref) {
    state = const AsyncValue.data([]);
  }

  @override
  Future<void> loadPlans() async {}
}
