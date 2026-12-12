import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:personal_fitness_os/core/constants/app_config.dart';
import 'package:personal_fitness_os/core/constants/supabase_config.dart';
import 'package:personal_fitness_os/core/network/connectivity_providers.dart';
import 'package:personal_fitness_os/features/dashboard/domain/entities/dashboard_data.dart';
import 'package:personal_fitness_os/features/dashboard/domain/usecases/get_dashboard_data.dart';
import 'package:personal_fitness_os/features/history/data/datasources/history_remote_datasource.dart';
import 'package:personal_fitness_os/features/history/data/repositories/history_repository_impl.dart';
import 'package:personal_fitness_os/features/history/domain/entities/exercise_history_record.dart';
import 'package:personal_fitness_os/features/history/domain/repositories/history_repository.dart';
import 'package:personal_fitness_os/features/history/domain/usecases/get_workout_history.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';
import 'package:personal_fitness_os/features/workout_session/data/models/workout_session_model.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';
import 'package:personal_fitness_os/routing/app_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// --- History Providers ---

class _OfflineHistoryRemoteDataSource implements HistoryRemoteDataSource {
  const _OfflineHistoryRemoteDataSource();

  static const _err = SocketException('Supabase não configurado neste ambiente.');

  @override
  Future<List<WorkoutSessionModel>> fetchCompletedSessions({
    int limit = 50,
    int offset = 0,
  }) => Future.error(_err);

  @override
  Future<List<WorkoutSessionModel>> fetchSessionsInRange({
    required DateTime start,
    required DateTime end,
  }) => Future.error(_err);

  @override
  Future<List<ExerciseHistoryRecord>> fetchExerciseHistory(
    String exerciseId, {
    int limit = 30,
  }) => Future.error(_err);
}

final historyRemoteDataSourceProvider = Provider<HistoryRemoteDataSource>((ref) {
  if (AppConfig.isDemoMode || !SupabaseConfig.isConfigured) {
    return const _OfflineHistoryRemoteDataSource();
  }
  try {
    return SupabaseHistoryRemoteDataSource(Supabase.instance.client);
  } catch (_) {
    return const _OfflineHistoryRemoteDataSource();
  }
});

final historyRepositoryProvider = Provider<HistoryRepository>((ref) {
  final remoteDataSource = ref.watch(historyRemoteDataSourceProvider);
  return HistoryRepositoryImpl(
    remoteDataSource,
    localSessionDataSource: ref.watch(sessionLocalDataSourceProvider),
    networkInfo: ref.watch(networkInfoProvider),
    isOfflineMode: () =>
        remoteDataSource is _OfflineHistoryRemoteDataSource ||
        ref.read(isOfflineModeProvider),
    onConnectivityFallback: (offline) {
      Future.microtask(() {
        ref.read(runtimeOfflineDetectedProvider.notifier).state = offline;
      });
    },
  );
});

final getWorkoutHistoryUseCaseProvider = Provider<GetWorkoutHistoryUseCase>((ref) {
  return GetWorkoutHistoryUseCase(ref.watch(historyRepositoryProvider));
});

// --- Dashboard Providers ---

final getDashboardDataUseCaseProvider = Provider<GetDashboardDataUseCase>((ref) {
  return GetDashboardDataUseCase(
    trainingRepository: ref.watch(trainingRepositoryProvider),
    sessionRepository: ref.watch(sessionRepositoryProvider),
    historyRepository: ref.watch(historyRepositoryProvider),
    localSessionDataSource: ref.watch(sessionLocalDataSourceProvider),
  );
});

final dashboardDataProvider =
    FutureProvider.autoDispose<DashboardData>((ref) async {
  ref.watch(activeUserIdProvider);
  final useCase = ref.watch(getDashboardDataUseCaseProvider);
  final result = await useCase.execute();

  return result.fold(
    (data) => data,
    (failure) => throw Exception(failure.message),
  );
});
