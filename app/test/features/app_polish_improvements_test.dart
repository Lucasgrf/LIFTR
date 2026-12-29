import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:personal_fitness_os/features/body/data/datasources/weight_local_datasource.dart';
import 'package:personal_fitness_os/features/body/data/datasources/weight_remote_datasource.dart';
import 'package:personal_fitness_os/features/body/data/models/weight_entry_model.dart';
import 'package:personal_fitness_os/features/body/data/repositories/weight_repository_impl.dart';
import 'package:personal_fitness_os/features/progression/domain/entities/exercise_performance_history.dart';
import 'package:personal_fitness_os/features/progression/domain/entities/progression_recommendation.dart';
import 'package:personal_fitness_os/features/progression/domain/services/progression_engine.dart';
import 'package:personal_fitness_os/features/workout_session/data/datasources/session_local_datasource.dart';
import 'package:personal_fitness_os/features/workout_session/data/models/workout_session_model.dart';
import 'package:personal_fitness_os/features/workout_session/data/services/rest_timer_alert_service.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRestTimerAlertService extends RestTimerAlertService {
  int scheduledCount = 0;
  int cancelledCount = 0;
  int feedbackPlayedCount = 0;
  Duration? lastScheduledDelay;

  @override
  Future<void> requestPermissionIfNeeded() async {}

  @override
  Future<void> scheduleCompletionAlert({
    required Duration delay,
    String? exerciseName,
  }) async {
    scheduledCount++;
    lastScheduledDelay = delay;
  }

  @override
  Future<void> cancelCompletionAlert() async {
    cancelledCount++;
  }

  @override
  Future<void> playCompletionFeedback({
    bool soundEnabled = true,
    bool vibrationEnabled = true,
  }) async {
    feedbackPlayedCount++;
  }
}

class _MockWeightRemoteDataSource extends Mock
    implements WeightRemoteDataSource {}

void main() {
  group('RestTimerNotifier wall-clock endsAt & background sync', () {
    test('resyncs exact remaining seconds after phone lock / background pause', () {
      var now = DateTime.utc(2026, 12, 9, 10, 0, 0);
      final alerts = _FakeRestTimerAlertService();
      final notifier = RestTimerNotifier(
        now: () => now,
        alertService: alerts,
      );

      notifier.start(90, exerciseName: 'Supino Reto', setNumber: 1);
      expect(notifier.state.isRunning, isTrue);
      expect(notifier.state.remainingSeconds, 90);
      expect(notifier.state.endsAt, now.add(const Duration(seconds: 90)));
      expect(alerts.scheduledCount, 1);

      // Simulate 65 seconds passing while screen was locked (no Dart ticks).
      now = now.add(const Duration(seconds: 65));
      notifier.syncWithClock();

      expect(notifier.state.isRunning, isTrue);
      expect(notifier.state.remainingSeconds, 25);

      // Simulate another 30 seconds passing (>2s past expiry in background).
      now = now.add(const Duration(seconds: 30));
      notifier.syncWithClock();

      expect(notifier.state.isCompleted, isTrue);
      expect(notifier.state.completedInBackground, isTrue);
      expect(alerts.feedbackPlayedCount, 0);
      expect(alerts.cancelledCount, greaterThanOrEqualTo(1));

      notifier.dispose();
    });

    test('pausing cancels background alert and resuming reschedules', () {
      var now = DateTime.utc(2026, 12, 9, 10, 0, 0);
      final alerts = _FakeRestTimerAlertService();
      final notifier = RestTimerNotifier(
        now: () => now,
        alertService: alerts,
      );

      notifier.start(60, exerciseName: 'Agachamento');
      now = now.add(const Duration(seconds: 20));
      notifier.pause();

      expect(notifier.state.isPaused, isTrue);
      expect(notifier.state.remainingSeconds, 40);
      expect(notifier.state.endsAt, isNull);
      expect(alerts.cancelledCount, 1);

      notifier.resume();
      expect(notifier.state.isRunning, isTrue);
      expect(notifier.state.endsAt, now.add(const Duration(seconds: 40)));
      expect(alerts.scheduledCount, 2);
      expect(alerts.lastScheduledDelay, const Duration(seconds: 40));

      notifier.dispose();
    });
  });

  group('ProgressionEngine custom equipment increments', () {
    test('uses custom weightIncrementKg from settings instead of hardcoded default', () {
      const engine = ProgressionEngine();
      final prev = ExercisePerformanceHistory(
        exerciseId: 'ex-machine',
        workoutSessionId: 's-1',
        date: DateTime.utc(2026, 12, 1),
        loggedSets: const [
          LoggedSet(
            id: 'ls-1',
            sessionExerciseId: 'se-1',
            setNumber: 1,
            weightKg: 60,
            repsCompleted: 12,
            rirActual: 2,
          ),
        ],
      );
      final current = ExercisePerformanceHistory(
        exerciseId: 'ex-machine',
        workoutSessionId: 's-2',
        date: DateTime.utc(2026, 12, 8),
        loggedSets: const [
          LoggedSet(
            id: 'ls-2',
            sessionExerciseId: 'se-2',
            setNumber: 1,
            weightKg: 60,
            repsCompleted: 12,
            rirActual: 2,
          ),
        ],
      );

      final rec = engine.evaluate(
        history: current,
        previousHistories: [prev],
        targetRepsMin: 8,
        targetRepsMax: 12,
        equipment: 'machine',
        weightIncrementKg: 5.0,
      );

      expect(rec.type, ProgressionType.increase);
      expect(rec.weightDeltaKg, 5.0);
      expect(rec.suggestedWeightKg, 65.0);
    });
  });

  group('SessionLocalDataSource outbox resilience & eviction protection', () {
    test('skips a single malformed op without dropping valid pending ops', () async {
      SharedPreferences.setMockInitialValues({
        'liftr_session_outbox_v1_u1': jsonEncode([
          {'corrupt': true},
          {
            'id': 'op-valid',
            'type': 'logSet',
            'payload': {'session_id': 's-1'},
            'created_at': '2026-12-09T10:00:00.000Z',
          },
        ]),
      });
      final prefs = await SharedPreferences.getInstance();
      final local = SessionLocalDataSource(prefs, userId: 'u1');

      final ops = local.getPendingOps();
      expect(ops, hasLength(1));
      expect(ops.first.id, 'op-valid');
    });

    test('never evicts an older session that still has unsynced outbox ops', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final local = SessionLocalDataSource(prefs, userId: 'u1');

      final oldestUnsynced = WorkoutSessionModel(
        id: 'sess-oldest-unsynced',
        userId: 'u1',
        workoutName: 'Treino A',
        startedAt: DateTime.utc(2026, 1, 1),
        status: 'completed',
      );
      await local.saveSession(oldestUnsynced);
      await local.enqueueOp(
        PendingSessionOp(
          id: 'op-1',
          type: PendingSessionOpType.finishSession,
          payload: {'id': 'sess-oldest-unsynced'},
          createdAt: DateTime.utc(2026, 1, 1),
        ),
      );

      for (var i = 1; i <= 25; i++) {
        await local.saveSession(
          WorkoutSessionModel(
            id: 'sess-$i',
            userId: 'u1',
            workoutName: 'Treino $i',
            startedAt: DateTime.utc(2026, 2, i),
            status: 'completed',
          ),
        );
      }

      expect(local.getSessionById('sess-oldest-unsynced'), isNotNull);
    });
  });

  group('WeightRepositoryImpl offline-first queueing & sync', () {
    test('queues daily weight offline, serves locally, and flushes on sync', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final local = WeightLocalDataSource(prefs, userId: 'u1');
      final remote = _MockWeightRemoteDataSource();
      var offline = true;

      final repo = WeightRepositoryImpl(
        remote,
        localDataSource: local,
        isOfflineMode: () => offline,
      );

      final measured = DateTime.utc(2026, 12, 9, 8, 0);
      final saveRes = await repo.upsertDailyWeight(
        weightKg: 79.2,
        measuredAt: measured,
      );
      expect(saveRes.isSuccess, isTrue);
      expect(local.pendingCount, 1);

      final historyOffline = await repo.getWeightHistory();
      expect(historyOffline.isSuccess, isTrue);
      final offlineList = historyOffline.getOrElse((_) => const []);
      expect(offlineList, hasLength(1));
      expect(offlineList.first.weightKg, 79.2);

      // Go online and sync
      offline = false;
      when(
        () => remote.fetchWeightEntriesInRange(
          start: any(named: 'start'),
          end: any(named: 'end'),
        ),
      ).thenAnswer((_) async => []);
      when(() => remote.insertWeightEntry(any())).thenAnswer(
        (_) async => WeightEntryModel(
          id: 'server-w-1',
          userId: 'u1',
          weight: 79.2,
          measuredAt: measured,
        ),
      );

      final synced = await repo.syncPendingOperations();
      expect(synced, isTrue);
      expect(local.pendingCount, 0);
      expect(local.getAllEntries().first.id, 'server-w-1');
    });
  });
}
