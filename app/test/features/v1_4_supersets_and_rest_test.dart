import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/core/errors/failures.dart';
import 'package:personal_fitness_os/core/errors/result.dart';
import 'package:personal_fitness_os/core/network/connectivity_providers.dart';
import 'package:personal_fitness_os/core/storage/shared_preferences_provider.dart';
import 'package:personal_fitness_os/core/theme/app_theme.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/providers/exercise_providers.dart';
import 'package:personal_fitness_os/features/progression/domain/entities/exercise_performance_history.dart';
import 'package:personal_fitness_os/features/progression/domain/repositories/progression_repository.dart';
import 'package:personal_fitness_os/features/progression/presentation/providers/progression_providers.dart';
import 'package:personal_fitness_os/features/workout_session/data/models/session_exercise_model.dart';
import 'package:personal_fitness_os/features/workout_session/data/services/rest_timer_alert_service.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/session_exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/domain/repositories/session_repository.dart';
import 'package:personal_fitness_os/features/workout_session/domain/services/superset_service.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/screens/workout_session_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingAlertService extends RestTimerAlertService {
  _RecordingAlertService();

  int startCalls = 0;
  int cancelCalls = 0;
  DateTime? lastStartedEndsAt;
  void Function(String action, DateTime? newEndsAt)? handler;
  ({DateTime? endsAt, bool skipped})? nativeState;

  @override
  void setNativeActionHandler(
    void Function(String action, DateTime? newEndsAt)? handler,
  ) {
    this.handler = handler;
  }

  @override
  Future<void> requestPermissionIfNeeded() async {}

  @override
  Future<void> startOngoingTimer({
    required DateTime endsAt,
    String? exerciseName,
  }) async {
    startCalls++;
    lastStartedEndsAt = endsAt;
  }

  @override
  Future<void> cancelOngoingTimer() async {
    cancelCalls++;
  }

  @override
  Future<void> scheduleCompletionAlert({
    required Duration delay,
    String? exerciseName,
  }) async {}

  @override
  Future<void> cancelCompletionAlert() async {}

  @override
  Future<({DateTime? endsAt, bool skipped})?> getNativeTimerState() async =>
      nativeState;
}

class _InMemorySessionRepo implements SessionRepository {
  _InMemorySessionRepo(this._session);

  WorkoutSession _session;
  final Map<String, String?> lastSupersetUpdate = {};

  @override
  Future<Result<WorkoutSession, Failure>> getSessionById(String id) async =>
      Success(_session);

  @override
  Future<Result<WorkoutSession?, Failure>> getActiveSession() async =>
      Success(_session);

  @override
  Future<Result<LoggedSet, Failure>> logSet({
    required String sessionExerciseId,
    required int setNumber,
    SetType setType = SetType.working,
    required double weightKg,
    required int repsCompleted,
    int? durationSeconds,
    int? rirActual,
    double? rpeActual,
    int? restSecondsActual,
    ExecutionQuality? executionQuality,
    bool isWarmup = false,
    String? notes,
    List<DropSetEntry> dropSets = const [],
    String? existingSetId,
  }) async {
    final created = LoggedSet(
      id: existingSetId ?? 'ls-$sessionExerciseId-$setNumber',
      sessionExerciseId: sessionExerciseId,
      setNumber: setNumber,
      setType: setType,
      weightKg: weightKg,
      repsCompleted: repsCompleted,
      durationSeconds: durationSeconds,
      rirActual: rirActual,
      isWarmup: isWarmup,
      dropSets: dropSets,
    );
    _session = _session.copyWith(
      exercises: _session.exercises.map((se) {
        if (se.id != sessionExerciseId) return se;
        return se.copyWith(sets: [...se.sets, created]);
      }).toList(),
    );
    return Success(created);
  }

  @override
  Future<Result<void, Failure>> updateSessionExerciseSuperset({
    required String sessionId,
    required Map<String, String?> supersetByExerciseId,
  }) async {
    lastSupersetUpdate.addAll(supersetByExerciseId);
    _session = _session.copyWith(
      exercises: _session.exercises.map((se) {
        if (!supersetByExerciseId.containsKey(se.id)) return se;
        final next = supersetByExerciseId[se.id];
        return se.copyWith(
          supersetGroupId: next,
          clearSupersetGroup: next == null,
        );
      }).toList(),
    );
    return const Success(null);
  }

  @override
  Future<Result<void, Failure>> reorderSessionExercises({
    required String sessionId,
    required List<String> orderedSessionExerciseIds,
  }) async =>
      const Success(null);

  @override
  Future<Result<void, Failure>> abandonSession(String sessionId) async =>
      const Success(null);

  @override
  Future<Result<SessionExercise, Failure>> addExerciseToSession({
    required String sessionId,
    required String exerciseId,
    int sortOrder = 0,
    String? notes,
    int targetRestSeconds = AppConstants.defaultRestSeconds,
    int targetSetsCount = 3,
  }) async =>
      Success(
        SessionExercise(
          id: 'se-new',
          sessionId: sessionId,
          exerciseId: exerciseId,
        ),
      );

  @override
  Future<Result<void, Failure>> deleteLoggedSet(String setId) async =>
      const Success(null);

  @override
  Future<Result<LoggedSet, Failure>> restoreLoggedSet(LoggedSet set) async =>
      Success(set);

  @override
  Future<Result<WorkoutSession, Failure>> finishSession({
    required String sessionId,
    required int durationSeconds,
    double? perceivedExertion,
    int? executionScore,
    Mood? mood,
    String? notes,
  }) async =>
      Success(_session);

  @override
  Future<Result<WorkoutSession, Failure>> startSession({
    String? workoutId,
    String? workoutName,
    List<SessionExercise>? initialExercises,
  }) async =>
      Success(_session);

  @override
  Future<Result<SessionExercise, Failure>> swapSessionExercise({
    required String sessionExerciseId,
    required String newExerciseId,
    String? replacedExerciseId,
  }) async =>
      Success(
        SessionExercise(
          id: sessionExerciseId,
          sessionId: _session.id,
          exerciseId: newExerciseId,
        ),
      );
}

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

class _StubExercisesNotifier extends ExerciseListNotifier {
  _StubExercisesNotifier(super.ref, List<Exercise> list) {
    state = AsyncValue.data(list);
  }

  @override
  Future<void> loadExercises() async {}
}

void main() {
  const ex1 = Exercise(
    id: 'ex-biceps',
    name: 'Rosca Direta',
    primaryMuscleGroup: 'biceps',
    equipment: 'barbell',
  );
  const ex2 = Exercise(
    id: 'ex-triceps',
    name: 'Tríceps Corda',
    primaryMuscleGroup: 'triceps',
    equipment: 'cable',
  );

  group('SupersetService & SessionExerciseModel (__SS__ marker)', () {
    test('roundtrips superset marker preserving clean user notes', () {
      const entity = SessionExercise(
        id: 'se-1',
        sessionId: 's-1',
        exerciseId: 'ex-biceps',
        notes: 'Cotovelo fixo',
        supersetGroupId: 'A',
      );
      final json = SessionExerciseModel.fromDomain(entity).toJson();
      expect(json['notes'], 'Cotovelo fixo\n__SS__:A');

      final parsed = SessionExerciseModel.fromJson(json).toDomain();
      expect(parsed.notes, 'Cotovelo fixo');
      expect(parsed.supersetGroupId, 'A');
    });

    test('assigns next unused group letter', () {
      expect(SupersetService.nextAvailableGroupId(const []), 'A');
      expect(
        SupersetService.nextAvailableGroupId(const [
          SessionExercise(
            id: 'se-1',
            sessionId: 's-1',
            exerciseId: 'e1',
            supersetGroupId: 'A',
          ),
        ]),
        'B',
      );
    });

    test('defers rest timer until superset round completes', () {
      const pair = [
        SessionExercise(
          id: 'se-1',
          sessionId: 's-1',
          exerciseId: 'ex-biceps',
          exercise: ex1,
          supersetGroupId: 'A',
          targetSetsCount: 3,
        ),
        SessionExercise(
          id: 'se-2',
          sessionId: 's-1',
          exerciseId: 'ex-triceps',
          exercise: ex2,
          supersetGroupId: 'A',
          targetSetsCount: 3,
        ),
      ];

      // Logging set 1 of exercise 1 -> defer rest and focus partner 1
      final afterFirst = SupersetService.resolvePostSetAction(
        exercises: pair,
        currentIndex: 0,
        loggedSetType: SetType.working,
      );
      expect(afterFirst.shouldStartRestTimer, isFalse);
      expect(afterFirst.nextPartnerIndex, 1);

      // Logging warmup never defers rest
      final afterWarmup = SupersetService.resolvePostSetAction(
        exercises: pair,
        currentIndex: 0,
        loggedSetType: SetType.warmup,
      );
      expect(afterWarmup.shouldStartRestTimer, isTrue);

      // Exercise 1 already has set 1 logged; now logging set 1 of exercise 2
      final pairAfter1 = [
        pair[0].copyWith(
          sets: const [
            LoggedSet(
              id: 'ls-1',
              sessionExerciseId: 'se-1',
              setNumber: 1,
              weightKg: 30,
              repsCompleted: 10,
            ),
          ],
        ),
        pair[1],
      ];
      final afterSecond = SupersetService.resolvePostSetAction(
        exercises: pairAfter1,
        currentIndex: 1,
        loggedSetType: SetType.working,
      );
      expect(afterSecond.shouldStartRestTimer, isTrue);
      expect(afterSecond.nextPartnerIndex, 0);
    });
  });

  group('RestTimerNotifier native lockscreen sync', () {
    test('starts/cancels ongoing notification and handles +15s / skip', () async {
      final fixedNow = DateTime(2026, 12, 30, 12, 0, 0);
      final alertService = _RecordingAlertService();
      final notifier = RestTimerNotifier(
        now: () => fixedNow,
        alertService: alertService,
      );

      notifier.start(60, exerciseName: 'Supino Reto', setNumber: 1);
      expect(alertService.startCalls, 1);
      expect(notifier.state.remainingSeconds, 60);

      // Simulate native +15s button tap on lockscreen
      final extendedEndsAt = fixedNow.add(const Duration(seconds: 75));
      alertService.handler?.call('add15', extendedEndsAt);
      expect(notifier.state.remainingSeconds, 75);

      // Simulate native skip on lockscreen while backgrounded
      alertService.nativeState = (endsAt: null, skipped: true);
      await notifier.syncWithNativeState();
      expect(notifier.state.status, RestTimerStatus.idle);
      expect(alertService.cancelCalls, greaterThanOrEqualTo(1));

      notifier.dispose();
    });
  });

  group('WorkoutSessionScreen Bi-set UI & deferred rest timer', () {
    testWidgets(
      'displays BI-SET A badge, defers rest on first exercise, starts rest on second',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        final alertService = _RecordingAlertService();
        final session = WorkoutSession(
          id: 's-ss',
          userId: 'u-1',
          workoutName: 'Braços',
          startedAt: DateTime(2026, 12, 30, 10, 0),
          exercises: const [
            SessionExercise(
              id: 'se-1',
              sessionId: 's-ss',
              exerciseId: 'ex-biceps',
              exercise: ex1,
              supersetGroupId: 'A',
              targetSetsCount: 2,
              targetRepsMin: 10,
              targetRepsMax: 12,
              targetRestSeconds: 90,
            ),
            SessionExercise(
              id: 'se-2',
              sessionId: 's-ss',
              exerciseId: 'ex-triceps',
              exercise: ex2,
              supersetGroupId: 'A',
              targetSetsCount: 2,
              targetRepsMin: 10,
              targetRepsMax: 12,
              targetRestSeconds: 90,
            ),
          ],
        );
        final repo = _InMemorySessionRepo(session);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              sessionRepositoryProvider.overrideWithValue(repo),
              progressionRepositoryProvider.overrideWithValue(_EmptyProgRepo()),
              restTimerAlertServiceProvider.overrideWithValue(alertService),
              exerciseListStateProvider.overrideWith(
                (ref) => _StubExercisesNotifier(ref, const [ex1, ex2]),
              ),
              isOnlineStreamProvider.overrideWith((_) => Stream.value(true)),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: const WorkoutSessionScreen(sessionId: 's-ss'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Bi-set A'), findsOneWidget);
        expect(find.text('BI-SET A'), findsOneWidget);

        // Log set 1 of exercise 1 -> should switch to exercise 2 WITHOUT starting rest timer
        await tester.tap(find.bySemanticsLabel('Marcar série 1 como concluída'));
        await tester.pumpAndSettle();
        expect(alertService.startCalls, 0);

        // Log set 1 of exercise 2 -> round complete, NOW rest timer starts!
        final secondCheck = find.bySemanticsLabel(
          'Marcar série 1 como concluída',
        );
        await tester.ensureVisible(secondCheck);
        await tester.pumpAndSettle();
        await tester.tap(secondCheck);
        await tester.pump();
        expect(alertService.startCalls, 1);

        // Dispose active Timer.periodic cleanly
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'Bi-sets sheet opens from overflow menu and unlinks existing group',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        final session = WorkoutSession(
          id: 's-ss-sheet',
          userId: 'u-1',
          workoutName: 'Braços',
          startedAt: DateTime(2026, 12, 30, 10, 0),
          exercises: const [
            SessionExercise(
              id: 'se-1',
              sessionId: 's-ss-sheet',
              exerciseId: 'ex-biceps',
              exercise: ex1,
              supersetGroupId: 'A',
              targetSetsCount: 2,
            ),
            SessionExercise(
              id: 'se-2',
              sessionId: 's-ss-sheet',
              exerciseId: 'ex-triceps',
              exercise: ex2,
              supersetGroupId: 'A',
              targetSetsCount: 2,
            ),
          ],
        );
        final repo = _InMemorySessionRepo(session);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              sessionRepositoryProvider.overrideWithValue(repo),
              progressionRepositoryProvider.overrideWithValue(_EmptyProgRepo()),
              exerciseListStateProvider.overrideWith(
                (ref) => _StubExercisesNotifier(ref, const [ex1, ex2]),
              ),
              isOnlineStreamProvider.overrideWith((_) => Stream.value(true)),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: const WorkoutSessionScreen(sessionId: 's-ss-sheet'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Mais opções da sessão'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bi-sets / Superséries'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Bi-set A (2 exercícios)'), findsOneWidget);
        await tester.tap(find.text('Desfazer'));
        await tester.pumpAndSettle();

        expect(repo.lastSupersetUpdate['se-1'], isNull);
        expect(repo.lastSupersetUpdate['se-2'], isNull);
      },
    );
  });
}
