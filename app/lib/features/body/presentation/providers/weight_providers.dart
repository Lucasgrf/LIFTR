import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:personal_fitness_os/core/network/connectivity_providers.dart';
import 'package:personal_fitness_os/core/storage/shared_preferences_provider.dart';
import 'package:personal_fitness_os/features/body/data/datasources/weight_local_datasource.dart';
import 'package:personal_fitness_os/features/body/data/datasources/weight_remote_datasource.dart';
import 'package:personal_fitness_os/features/body/data/repositories/weight_repository_impl.dart';
import 'package:personal_fitness_os/features/body/domain/entities/weight_entry.dart';
import 'package:personal_fitness_os/features/body/domain/entities/weight_stats.dart';
import 'package:personal_fitness_os/features/body/domain/repositories/weight_repository.dart';
import 'package:personal_fitness_os/features/body/domain/usecases/get_weight_history.dart';
import 'package:personal_fitness_os/features/body/domain/usecases/get_weight_stats.dart';
import 'package:personal_fitness_os/features/body/domain/usecases/upsert_daily_weight.dart';
import 'package:personal_fitness_os/features/progression/presentation/providers/progression_providers.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';
import 'package:personal_fitness_os/routing/app_router.dart';

final weightRemoteDataSourceProvider = Provider<WeightRemoteDataSource>((ref) {
  return SupabaseWeightRemoteDataSource(ref.watch(supabaseClientProvider));
});

final weightLocalDataSourceProvider = Provider<WeightLocalDataSource?>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  if (prefs == null) return null;
  final userId = ref.watch(activeUserIdProvider);
  return WeightLocalDataSource(prefs, userId: userId);
});

final weightRepositoryProvider = Provider<WeightRepository>((ref) {
  final remoteDataSource = ref.watch(weightRemoteDataSourceProvider);
  final localDataSource = ref.watch(weightLocalDataSourceProvider);
  final networkInfo = ref.watch(networkInfoProvider);

  return WeightRepositoryImpl(
    remoteDataSource,
    localDataSource: localDataSource,
    networkInfo: networkInfo,
    isOfflineMode: () => ref.read(isOfflineModeProvider),
    onConnectivityFallback: (offline) {
      Future.microtask(() {
        ref.read(runtimeOfflineDetectedProvider.notifier).state = offline;
      });
    },
    onPendingCountChanged: (weightPendingCount) {
      Future.microtask(() {
        final sessionPending =
            ref.read(sessionLocalDataSourceProvider)?.pendingCount ?? 0;
        ref.read(pendingSyncCountProvider.notifier).state =
            sessionPending + weightPendingCount;
      });
    },
  );
});

final getWeightHistoryUseCaseProvider =
    Provider<GetWeightHistoryUseCase>((ref) {
  return GetWeightHistoryUseCase(ref.watch(weightRepositoryProvider));
});

final getWeightStatsUseCaseProvider = Provider<GetWeightStatsUseCase>((ref) {
  return GetWeightStatsUseCase(ref.watch(weightRepositoryProvider));
});

/// Nullable provider so callers remain safe when Supabase is unconfigured
/// in isolated tests unless [weightRepositoryProvider] is explicitly overridden.
final upsertDailyWeightUseCaseProvider = Provider<UpsertDailyWeightUseCase?>((
  ref,
) {
  try {
    return UpsertDailyWeightUseCase(ref.watch(weightRepositoryProvider));
  } catch (_) {
    return null;
  }
});

final weightStatsProvider =
    FutureProvider.autoDispose<WeightStats>((ref) async {
  final useCase = ref.watch(getWeightStatsUseCaseProvider);
  final result = await useCase.execute();

  return result.fold(
    (stats) => stats,
    (failure) => throw failure,
  );
});

final weightHistoryProvider =
    FutureProvider.autoDispose<List<WeightEntry>>((ref) async {
  final useCase = ref.watch(getWeightHistoryUseCaseProvider);
  final result = await useCase.execute();

  return result.fold(
    (history) => history,
    (failure) => throw failure,
  );
});
