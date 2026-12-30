import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:personal_fitness_os/core/constants/app_config.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/core/constants/supabase_config.dart';
import 'package:personal_fitness_os/core/network/connectivity_providers.dart';
import 'package:personal_fitness_os/core/storage/shared_preferences_provider.dart';
import 'package:personal_fitness_os/features/body/data/repositories/weight_repository_impl.dart';
import 'package:personal_fitness_os/features/body/presentation/providers/weight_providers.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/progression/domain/services/plateau_deload_service.dart';
import 'package:personal_fitness_os/features/settings/presentation/providers/settings_providers.dart';
import 'package:personal_fitness_os/features/weekly_comparison/presentation/providers/weekly_comparison_providers.dart';
import 'package:personal_fitness_os/features/workout_session/data/datasources/session_local_datasource.dart';
import 'package:personal_fitness_os/features/workout_session/data/datasources/session_remote_datasource.dart';
import 'package:personal_fitness_os/features/workout_session/data/models/logged_set_model.dart';
import 'package:personal_fitness_os/features/workout_session/data/models/session_exercise_model.dart';
import 'package:personal_fitness_os/features/workout_session/data/models/workout_session_model.dart';
import 'package:personal_fitness_os/features/workout_session/data/repositories/session_repository_impl.dart';
import 'package:personal_fitness_os/features/workout_session/data/services/keep_awake_service.dart';
import 'package:personal_fitness_os/features/workout_session/data/services/rest_timer_alert_service.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/domain/repositories/session_repository.dart';
import 'package:personal_fitness_os/features/workout_session/domain/services/personal_record_service.dart';
import 'package:personal_fitness_os/features/workout_session/domain/usecases/abandon_workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/domain/usecases/add_exercise_to_session.dart';
import 'package:personal_fitness_os/features/workout_session/domain/usecases/delete_logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/domain/usecases/finish_workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/domain/usecases/get_active_workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/domain/usecases/get_workout_session_by_id.dart';
import 'package:personal_fitness_os/features/workout_session/domain/usecases/log_set.dart';
import 'package:personal_fitness_os/features/workout_session/domain/usecases/reorder_session_exercises.dart';
import 'package:personal_fitness_os/features/workout_session/domain/usecases/restore_logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/domain/usecases/start_workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/domain/usecases/swap_session_exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/usecases/update_session_superset.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/unilateral_load_provider.dart';
import 'package:personal_fitness_os/routing/app_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// --- Data Source & Repository Providers ---

class _OfflineSessionRemoteDataSource implements SessionRemoteDataSource {
  const _OfflineSessionRemoteDataSource();

  static const _err = SocketException('Supabase não configurado neste ambiente.');

  @override
  Future<WorkoutSessionModel?> fetchActiveSession() => Future.error(_err);

  @override
  Future<WorkoutSessionModel> fetchSessionById(String id) => Future.error(_err);

  @override
  Future<WorkoutSessionModel> insertSession(Map<String, dynamic> data) =>
      Future.error(_err);

  @override
  Future<SessionExerciseModel> insertSessionExercise(
    Map<String, dynamic> data,
  ) => Future.error(_err);

  @override
  Future<SessionExerciseModel> updateSessionExercise(
    String sessionExerciseId,
    Map<String, dynamic> data,
  ) => Future.error(_err);

  @override
  Future<LoggedSetModel> insertLoggedSet(Map<String, dynamic> data) =>
      Future.error(_err);

  @override
  Future<LoggedSetModel> updateLoggedSet(
    String setId,
    Map<String, dynamic> data,
  ) => Future.error(_err);

  @override
  Future<void> deleteLoggedSet(String setId) => Future.error(_err);

  @override
  Future<WorkoutSessionModel> updateSession(
    String sessionId,
    Map<String, dynamic> data,
  ) => Future.error(_err);
}

final sessionRemoteDataSourceProvider = Provider<SessionRemoteDataSource>((ref) {
  if (AppConfig.isDemoMode || !SupabaseConfig.isConfigured) {
    return const _OfflineSessionRemoteDataSource();
  }
  try {
    return SupabaseSessionRemoteDataSource(Supabase.instance.client);
  } catch (_) {
    return const _OfflineSessionRemoteDataSource();
  }
});

final sessionLocalDataSourceProvider = Provider<SessionLocalDataSource?>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  if (prefs == null) return null;
  final userId = ref.watch(activeUserIdProvider);
  return SessionLocalDataSource(prefs, userId: userId);
});

final sessionRepositoryProvider = Provider<SessionRepository>((ref) {
  final remoteDataSource = ref.watch(sessionRemoteDataSourceProvider);
  final localDataSource = ref.watch(sessionLocalDataSourceProvider);
  final networkInfo = ref.watch(networkInfoProvider);

  return SessionRepositoryImpl(
    remoteDataSource,
    localDataSource: localDataSource,
    networkInfo: networkInfo,
    isOfflineMode: () =>
        remoteDataSource is _OfflineSessionRemoteDataSource ||
        ref.read(isOfflineModeProvider),
    onConnectivityFallback: (offline) {
      Future.microtask(() {
        ref.read(runtimeOfflineDetectedProvider.notifier).state = offline;
      });
    },
    onPendingCountChanged: (sessionPendingCount) {
      Future.microtask(() {
        final weightPending =
            ref.read(weightLocalDataSourceProvider)?.pendingCount ?? 0;
        ref.read(pendingSyncCountProvider.notifier).state =
            sessionPendingCount + weightPending;
      });
    },
  );
});

/// Watches connectivity and simulated offline changes to flush queued offline
/// workout and body-weight operations automatically on startup and whenever
/// connectivity returns.
final sessionAutoSyncProvider = Provider<void>((ref) {
  final sessionLocal = ref.watch(sessionLocalDataSourceProvider);
  final weightLocal = ref.watch(weightLocalDataSourceProvider);
  final initialPending =
      (sessionLocal?.pendingCount ?? 0) + (weightLocal?.pendingCount ?? 0);

  void triggerSyncIfReady() {
    if (AppConfig.isDemoMode || !SupabaseConfig.isConfigured) return;
    final isOnline = ref.read(isOnlineStreamProvider).asData?.value ?? true;
    final simulated = ref.read(simulatedOfflineProvider);
    if (!isOnline || simulated) return;

    try {
      final sessionRepo = ref.read(sessionRepositoryProvider);
      if (sessionRepo is SessionRepositoryImpl) {
        unawaited(
          sessionRepo.syncPendingOperations().then((synced) {
            if (synced) {
              ref.invalidate(dashboardDataProvider);
              ref.invalidate(historyListProvider);
              ref.invalidate(currentWeekSummaryProvider);
            }
          }),
        );
      }
    } catch (_) {}

    try {
      final weightRepo = ref.read(weightRepositoryProvider);
      if (weightRepo is WeightRepositoryImpl) {
        unawaited(
          weightRepo.syncPendingOperations().then((synced) {
            if (synced) {
              ref.invalidate(weightHistoryProvider);
              ref.invalidate(weightStatsProvider);
              ref.invalidate(dashboardDataProvider);
            }
          }),
        );
      }
    } catch (_) {}
  }

  if (sessionLocal != null || weightLocal != null) {
    Future.microtask(() {
      ref.read(pendingSyncCountProvider.notifier).state = initialPending;
      if (initialPending > 0) {
        triggerSyncIfReady();
      }
    });
  }

  ref.listen<AsyncValue<bool>>(isOnlineStreamProvider, (previous, next) {
    final online = next.asData?.value;
    if (online == true) {
      ref.read(runtimeOfflineDetectedProvider.notifier).state = false;
      triggerSyncIfReady();
    }
  });

  ref.listen<bool>(simulatedOfflineProvider, (previous, next) {
    if (!next) {
      triggerSyncIfReady();
    }
  });
});

// --- Use Case Providers ---

final startWorkoutSessionUseCaseProvider = Provider<StartWorkoutSessionUseCase>((ref) {
  return StartWorkoutSessionUseCase(ref.watch(sessionRepositoryProvider));
});

final getActiveWorkoutSessionUseCaseProvider =
    Provider<GetActiveWorkoutSessionUseCase>((ref) {
  return GetActiveWorkoutSessionUseCase(ref.watch(sessionRepositoryProvider));
});

final getWorkoutSessionByIdUseCaseProvider =
    Provider<GetWorkoutSessionByIdUseCase>((ref) {
  return GetWorkoutSessionByIdUseCase(ref.watch(sessionRepositoryProvider));
});

final logSetUseCaseProvider = Provider<LogSetUseCase>((ref) {
  return LogSetUseCase(ref.watch(sessionRepositoryProvider));
});

final deleteLoggedSetUseCaseProvider = Provider<DeleteLoggedSetUseCase>((ref) {
  return DeleteLoggedSetUseCase(ref.watch(sessionRepositoryProvider));
});

final restoreLoggedSetUseCaseProvider =
    Provider<RestoreLoggedSetUseCase>((ref) {
  return RestoreLoggedSetUseCase(ref.watch(sessionRepositoryProvider));
});

final addExerciseToSessionUseCaseProvider =
    Provider<AddExerciseToSessionUseCase>((ref) {
  return AddExerciseToSessionUseCase(ref.watch(sessionRepositoryProvider));
});

final swapSessionExerciseUseCaseProvider =
    Provider<SwapSessionExerciseUseCase>((ref) {
  return SwapSessionExerciseUseCase(ref.watch(sessionRepositoryProvider));
});

final reorderSessionExercisesUseCaseProvider =
    Provider<ReorderSessionExercisesUseCase>((ref) {
  return ReorderSessionExercisesUseCase(ref.watch(sessionRepositoryProvider));
});

final updateSessionSupersetUseCaseProvider =
    Provider<UpdateSessionSupersetUseCase>((ref) {
  return UpdateSessionSupersetUseCase(ref.watch(sessionRepositoryProvider));
});

final finishWorkoutSessionUseCaseProvider =
    Provider<FinishWorkoutSessionUseCase>((ref) {
  return FinishWorkoutSessionUseCase(ref.watch(sessionRepositoryProvider));
});

final abandonWorkoutSessionUseCaseProvider =
    Provider<AbandonWorkoutSessionUseCase>((ref) {
  return AbandonWorkoutSessionUseCase(ref.watch(sessionRepositoryProvider));
});

// --- Rest Timer State & Notifier ---

final keepAwakeServiceProvider = Provider<KeepAwakeService>((ref) {
  return const KeepAwakeService();
});

final restTimerAlertServiceProvider = Provider<RestTimerAlertService>((ref) {
  return const RestTimerAlertService();
});

enum RestTimerStatus {
  idle,
  running,
  paused,
  completed,
  dismissed,
}

class RestTimerState {
  const RestTimerState({
    this.status = RestTimerStatus.idle,
    this.remainingSeconds = 0,
    this.totalSeconds = 0,
    this.endsAt,
    this.exerciseName,
    this.setNumber,
    this.isMinimized = false,
    this.completedInBackground = false,
  });

  final RestTimerStatus status;
  final int remainingSeconds;
  final int totalSeconds;
  final DateTime? endsAt;
  final String? exerciseName;
  final int? setNumber;
  final bool isMinimized;
  final bool completedInBackground;

  bool get isRunning => status == RestTimerStatus.running;
  bool get isPaused => status == RestTimerStatus.paused;
  bool get isCompleted => status == RestTimerStatus.completed;
  bool get isVisible =>
      status == RestTimerStatus.running ||
      status == RestTimerStatus.paused ||
      status == RestTimerStatus.completed;

  double get progress =>
      totalSeconds > 0 ? (totalSeconds - remainingSeconds) / totalSeconds : 0.0;

  String get formattedRemaining {
    final m = remainingSeconds ~/ 60;
    final s = remainingSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  RestTimerState copyWith({
    RestTimerStatus? status,
    int? remainingSeconds,
    int? totalSeconds,
    DateTime? endsAt,
    bool clearEndsAt = false,
    String? exerciseName,
    int? setNumber,
    bool? isMinimized,
    bool? completedInBackground,
  }) {
    return RestTimerState(
      status: status ?? this.status,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      totalSeconds: totalSeconds ?? this.totalSeconds,
      endsAt: clearEndsAt ? null : (endsAt ?? this.endsAt),
      exerciseName: exerciseName ?? this.exerciseName,
      setNumber: setNumber ?? this.setNumber,
      isMinimized: isMinimized ?? this.isMinimized,
      completedInBackground:
          completedInBackground ?? this.completedInBackground,
    );
  }
}

class RestTimerNotifier extends StateNotifier<RestTimerState> {
  RestTimerNotifier({
    DateTime Function()? now,
    RestTimerAlertService? alertService,
    bool Function()? isSoundEnabled,
    bool Function()? isVibrationEnabled,
  })  : _now = now ?? DateTime.now,
        _alertService = alertService ?? const RestTimerAlertService(),
        _isSoundEnabled = isSoundEnabled ?? _alwaysTrue,
        _isVibrationEnabled = isVibrationEnabled ?? _alwaysTrue,
        super(const RestTimerState()) {
    _alertService.setNativeActionHandler(_handleNativeAction);
  }

  void _handleNativeAction(String action, DateTime? newEndsAt) {
    if (action == 'skip') {
      stop();
    } else if (action == 'add15' && newEndsAt != null) {
      applyExternalEndsAt(newEndsAt);
    }
  }

  void applyExternalEndsAt(DateTime newEndsAt) {
    if (!state.isRunning && !state.isPaused) return;
    final remaining = _remainingFromWallClock(newEndsAt).clamp(1, 600);
    final nextTotal = math.max(state.totalSeconds, remaining);
    state = state.copyWith(
      status: RestTimerStatus.running,
      remainingSeconds: remaining,
      totalSeconds: nextTotal,
      endsAt: newEndsAt,
    );
    _startTicker();
  }

  Future<void> syncWithNativeState() async {
    if (!mounted || !state.isRunning) return;
    final native = await _alertService.getNativeTimerState();
    if (!mounted || native == null || !state.isRunning) return;
    if (native.skipped) {
      stop();
      return;
    }
    final nativeEndsAt = native.endsAt;
    if (nativeEndsAt != null &&
        (state.endsAt == null ||
            nativeEndsAt.difference(state.endsAt!).inMilliseconds.abs() >
                1500)) {
      final remainingMs = nativeEndsAt.difference(_now()).inMilliseconds;
      if (remainingMs <= 0) {
        _complete(completedInBackground: remainingMs < -2000);
      } else {
        applyExternalEndsAt(nativeEndsAt);
      }
    }
  }

  static bool _alwaysTrue() => true;

  final DateTime Function() _now;
  final RestTimerAlertService _alertService;
  final bool Function() _isSoundEnabled;
  final bool Function() _isVibrationEnabled;
  bool _permissionRequested = false;

  Timer? _timer;
  Timer? _autoDismissTimer;

  int _remainingFromWallClock(DateTime endsAt) {
    final remainingMs = endsAt.difference(_now()).inMilliseconds;
    if (remainingMs <= 0) return 0;
    return (remainingMs / 1000).ceil().clamp(0, 600);
  }

  void _scheduleBackgroundAlert(int seconds, {String? exerciseName}) {
    if (!_permissionRequested) {
      _permissionRequested = true;
      unawaited(_alertService.requestPermissionIfNeeded());
    }
    final endsAt = state.endsAt ?? _now().add(Duration(seconds: seconds));
    unawaited(
      _alertService.startOngoingTimer(
        endsAt: endsAt,
        exerciseName: exerciseName,
      ),
    );
    unawaited(
      _alertService.scheduleCompletionAlert(
        delay: Duration(seconds: seconds),
        exerciseName: exerciseName,
      ),
    );
  }

  void start(
    int seconds, {
    String? exerciseName,
    int? setNumber,
  }) {
    final effectiveSeconds =
        seconds > 0 ? seconds : AppConstants.defaultRestSeconds;
    _timer?.cancel();
    _autoDismissTimer?.cancel();
    final endsAt = _now().add(Duration(seconds: effectiveSeconds));
    state = RestTimerState(
      status: RestTimerStatus.running,
      remainingSeconds: effectiveSeconds,
      totalSeconds: effectiveSeconds,
      endsAt: endsAt,
      exerciseName: exerciseName,
      setNumber: setNumber,
      isMinimized: false,
      completedInBackground: false,
    );
    _scheduleBackgroundAlert(effectiveSeconds, exerciseName: exerciseName);
    _startTicker();
  }

  /// Resynchronizes the running timer against wall-clock [endsAt].
  /// Called automatically on [AppLifecycleState.resumed] so locking the phone
  /// or switching apps mid-rest never drifts or freezes the countdown.
  void syncWithClock() {
    if (!state.isRunning || state.endsAt == null) return;
    final remainingMs = state.endsAt!.difference(_now()).inMilliseconds;
    if (remainingMs <= 0) {
      // If it already expired more than 2s ago while in background, the OS
      // notification already alerted the user — avoid double-chiming on return.
      final alreadyNotifiedInBg = remainingMs < -2000;
      _complete(completedInBackground: alreadyNotifiedInBg);
      return;
    }
    final wallRemaining = (remainingMs / 1000).ceil().clamp(1, 600);
    if (wallRemaining != state.remainingSeconds) {
      state = state.copyWith(remainingSeconds: wallRemaining);
    }
  }

  void minimize() {
    if (!state.isVisible || state.isMinimized) return;
    state = state.copyWith(isMinimized: true);
  }

  void expand() {
    if (!state.isVisible || !state.isMinimized) return;
    state = state.copyWith(isMinimized: false);
  }

  void toggleMinimized() {
    if (!state.isVisible) return;
    state = state.copyWith(isMinimized: !state.isMinimized);
  }

  void _startTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!state.isRunning) return;
      final tickRemaining = state.remainingSeconds - 1;
      final wallRemaining = state.endsAt != null
          ? _remainingFromWallClock(state.endsAt!)
          : tickRemaining;
      final nextRemaining = math.min(tickRemaining, wallRemaining);
      if (nextRemaining > 0) {
        state = state.copyWith(remainingSeconds: nextRemaining);
      } else {
        _complete();
      }
    });
  }

  void _complete({bool completedInBackground = false}) {
    _timer?.cancel();
    _timer = null;
    _autoDismissTimer?.cancel();
    unawaited(_alertService.cancelOngoingTimer());
    unawaited(_alertService.cancelCompletionAlert());
    if (!completedInBackground) {
      unawaited(
        _alertService.playCompletionFeedback(
          soundEnabled: _isSoundEnabled(),
          vibrationEnabled: _isVibrationEnabled(),
        ),
      );
    }
    state = state.copyWith(
      status: RestTimerStatus.completed,
      remainingSeconds: 0,
      clearEndsAt: true,
      completedInBackground: completedInBackground,
    );
    _autoDismissTimer = Timer(const Duration(seconds: 4), stop);
  }

  void pause() {
    if (!state.isRunning) return;
    _timer?.cancel();
    _timer = null;
    unawaited(_alertService.cancelOngoingTimer());
    unawaited(_alertService.cancelCompletionAlert());
    final snappedRemaining = state.endsAt != null
        ? math.min(state.remainingSeconds, _remainingFromWallClock(state.endsAt!))
        : state.remainingSeconds;
    if (snappedRemaining <= 0) {
      _complete();
      return;
    }
    state = state.copyWith(
      status: RestTimerStatus.paused,
      remainingSeconds: snappedRemaining,
      clearEndsAt: true,
    );
  }

  void resume() {
    if (!state.isPaused) return;
    final remaining = state.remainingSeconds.clamp(1, 600);
    final endsAt = _now().add(Duration(seconds: remaining));
    state = state.copyWith(
      status: RestTimerStatus.running,
      remainingSeconds: remaining,
      endsAt: endsAt,
      completedInBackground: false,
    );
    _scheduleBackgroundAlert(remaining, exerciseName: state.exerciseName);
    _startTicker();
  }

  void togglePauseResume() {
    if (state.isRunning) {
      pause();
    } else if (state.isPaused) {
      resume();
    }
  }

  void addSeconds(int seconds) {
    if (!state.isRunning && !state.isPaused) return;
    final currentRemaining = state.isRunning && state.endsAt != null
        ? math.min(state.remainingSeconds, _remainingFromWallClock(state.endsAt!))
        : state.remainingSeconds;
    final newRemaining = (currentRemaining + seconds).clamp(1, 600).toInt();
    final newTotal = (state.totalSeconds + seconds)
        .clamp(math.max(1, newRemaining), 600)
        .toInt();
    if (state.isRunning) {
      final newEndsAt = _now().add(Duration(seconds: newRemaining));
      state = state.copyWith(
        remainingSeconds: newRemaining,
        totalSeconds: newTotal,
        endsAt: newEndsAt,
      );
      _scheduleBackgroundAlert(newRemaining, exerciseName: state.exerciseName);
    } else {
      state = state.copyWith(
        remainingSeconds: newRemaining,
        totalSeconds: newTotal,
      );
    }
  }

  void dismissCompleted() {
    _timer?.cancel();
    _timer = null;
    _autoDismissTimer?.cancel();
    _autoDismissTimer = null;
    unawaited(_alertService.cancelOngoingTimer());
    unawaited(_alertService.cancelCompletionAlert());
    state = const RestTimerState(status: RestTimerStatus.dismissed);
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _autoDismissTimer?.cancel();
    _autoDismissTimer = null;
    unawaited(_alertService.cancelOngoingTimer());
    unawaited(_alertService.cancelCompletionAlert());
    state = const RestTimerState();
  }

  @override
  void dispose() {
    _alertService.setNativeActionHandler(null);
    _timer?.cancel();
    _autoDismissTimer?.cancel();
    super.dispose();
  }
}

final restTimerNotifierProvider =
    StateNotifierProvider<RestTimerNotifier, RestTimerState>((ref) {
  return RestTimerNotifier(
    alertService: ref.watch(restTimerAlertServiceProvider),
    isSoundEnabled: () => ref.read(userSettingsProvider).restTimerSoundEnabled,
    isVibrationEnabled: () =>
        ref.read(userSettingsProvider).restTimerVibrationEnabled,
  );
});

// --- Active Live Session Detail State ---

final liveSessionDetailProvider = FutureProvider.autoDispose
    .family<WorkoutSession, String>((ref, sessionId) async {
  final useCase = ref.watch(getWorkoutSessionByIdUseCaseProvider);
  final result = await useCase.execute(sessionId);

  return result.fold(
    (session) => session,
    (failure) => throw Exception(failure.message),
  );
});

/// Resolves the most recent working max weight per `exerciseId` from completed
/// sessions prior to [currentSessionId], used for automatic Execution Score / RPE.
final sessionPreviousWeightsProvider = FutureProvider.autoDispose
    .family<Map<String, double>, String>((ref, currentSessionId) async {
  final sessions = <WorkoutSession>[];

  try {
    final historyRepo = ref.watch(historyRepositoryProvider);
    final result = await historyRepo.getCompletedSessions(limit: 25);
    result.fold(
      sessions.addAll,
      (_) {},
    );
  } catch (_) {}

  try {
    final local = ref.watch(sessionLocalDataSourceProvider);
    if (local != null) {
      final cached = local
          .getAllCachedSessions()
          .where((s) => s.status == 'completed')
          .map((m) => m.toDomain());
      final seenIds = sessions.map((s) => s.id).toSet();
      for (final s in cached) {
        if (seenIds.add(s.id)) {
          sessions.add(s);
        }
      }
    }
  } catch (_) {}

  final completed = sessions
      .where((s) => s.id != currentSessionId && s.isCompleted)
      .toList()
    ..sort((a, b) {
      final aDate = a.completedAt ?? a.startedAt;
      final bDate = b.completedAt ?? b.startedAt;
      return bDate.compareTo(aDate);
    });

  final weightsByExercise = <String, double>{};
  for (final session in completed) {
    for (final se in session.exercises) {
      if (se.isCardio || weightsByExercise.containsKey(se.exerciseId)) {
        continue;
      }
      final workingWeights = se.sets
          .where((s) => s.isWorkingSet && s.weightKg > 0)
          .map((s) => s.weightKg);
      if (workingWeights.isEmpty) continue;
      final maxWeight = workingWeights.reduce(math.max);
      if (maxWeight > 0) {
        weightsByExercise[se.exerciseId] = maxWeight;
      }
    }
  }
  return weightsByExercise;
});

/// Computes historical personal-record baselines per `exerciseId` from
/// completed sessions prior to [currentSessionId] (online + local cache).
final sessionPrBaselinesProvider = FutureProvider.autoDispose
    .family<Map<String, ExercisePrBaseline>, String>(
  (ref, currentSessionId) async {
    final perSideIds = ref.watch(unilateralLoadProvider);
    final sessions = <WorkoutSession>[];

    try {
      final historyRepo = ref.watch(historyRepositoryProvider);
      final result = await historyRepo.getCompletedSessions(limit: 50);
      result.fold(sessions.addAll, (_) {});
    } catch (_) {}

    try {
      final local = ref.watch(sessionLocalDataSourceProvider);
      if (local != null) {
        final cached = local
            .getAllCachedSessions()
            .where((s) => s.status == 'completed')
            .map((m) => m.toDomain());
        final seenIds = sessions.map((s) => s.id).toSet();
        for (final s in cached) {
          if (seenIds.add(s.id)) {
            sessions.add(s);
          }
        }
      }
    } catch (_) {}

    return PersonalRecordService.computeBaselines(
      sessions,
      excludeSessionId: currentSessionId,
      perSideExerciseIds: perSideIds,
    );
  },
);

/// Detects plateaued exercises (3+ stalled sessions or high-effort performance
/// drop) prior to [currentSessionId] for non-intrusive deload guidance.
final sessionPlateauInsightsProvider = FutureProvider.autoDispose
    .family<Map<String, ExercisePlateauInsight>, String>(
  (ref, currentSessionId) async {
    final sessions = <WorkoutSession>[];

    try {
      final historyRepo = ref.watch(historyRepositoryProvider);
      final result = await historyRepo.getCompletedSessions(limit: 50);
      result.fold(sessions.addAll, (_) {});
    } catch (_) {}

    try {
      final local = ref.watch(sessionLocalDataSourceProvider);
      if (local != null) {
        final cached = local
            .getAllCachedSessions()
            .where((s) => s.status == 'completed')
            .map((m) => m.toDomain());
        final seenIds = sessions.map((s) => s.id).toSet();
        for (final s in cached) {
          if (seenIds.add(s.id)) {
            sessions.add(s);
          }
        }
      }
    } catch (_) {}

    return PlateauDeloadService.analyzeByExerciseId(
      sessions,
      excludeSessionId: currentSessionId,
    );
  },
);
