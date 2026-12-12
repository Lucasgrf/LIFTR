import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:personal_fitness_os/core/constants/app_config.dart';
import 'package:personal_fitness_os/core/constants/supabase_config.dart';
import 'package:personal_fitness_os/core/network/connectivity_providers.dart';
import 'package:personal_fitness_os/features/progression/data/datasources/progression_remote_datasource.dart';
import 'package:personal_fitness_os/features/progression/data/repositories/progression_repository_impl.dart';
import 'package:personal_fitness_os/features/progression/domain/entities/exercise_performance_history.dart';
import 'package:personal_fitness_os/features/progression/domain/entities/progression_recommendation.dart';
import 'package:personal_fitness_os/features/progression/domain/repositories/progression_repository.dart';
import 'package:personal_fitness_os/features/progression/domain/usecases/calculate_progression.dart';
import 'package:personal_fitness_os/features/settings/presentation/providers/settings_providers.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

class _OfflineProgressionRemoteDataSource
    implements ProgressionRemoteDataSource {
  const _OfflineProgressionRemoteDataSource();

  static const _err = SocketException('Supabase não configurado neste ambiente.');

  @override
  Future<ExercisePerformanceHistory?> fetchLastExercisePerformance(
    String exerciseId,
  ) => Future.error(_err);

  @override
  Future<List<ExercisePerformanceHistory>> fetchRecentExercisePerformances(
    String exerciseId, {
    int limit = 2,
  }) => Future.error(_err);
}

final progressionRemoteDataSourceProvider =
    Provider<ProgressionRemoteDataSource>((ref) {
  if (AppConfig.isDemoMode || !SupabaseConfig.isConfigured) {
    return const _OfflineProgressionRemoteDataSource();
  }
  try {
    return SupabaseProgressionRemoteDataSource(ref.watch(supabaseClientProvider));
  } catch (_) {
    return const _OfflineProgressionRemoteDataSource();
  }
});

final progressionRepositoryProvider = Provider<ProgressionRepository>((ref) {
  final remoteDataSource = ref.watch(progressionRemoteDataSourceProvider);
  return ProgressionRepositoryImpl(
    remoteDataSource,
    localSessionDataSource: ref.watch(sessionLocalDataSourceProvider),
    networkInfo: ref.watch(networkInfoProvider),
    isOfflineMode: () =>
        remoteDataSource is _OfflineProgressionRemoteDataSource ||
        ref.read(isOfflineModeProvider),
    onConnectivityFallback: (offline) {
      Future.microtask(() {
        ref.read(runtimeOfflineDetectedProvider.notifier).state = offline;
      });
    },
  );
});

final calculateProgressionUseCaseProvider =
    Provider<CalculateProgressionUseCase>((ref) {
  return CalculateProgressionUseCase(
    repository: ref.watch(progressionRepositoryProvider),
  );
});

class ExerciseProgressionParams {
  const ExerciseProgressionParams({
    required this.exerciseId,
    required this.targetRepsMin,
    required this.targetRepsMax,
    this.targetRir = 2,
    this.equipment,
    this.weightIncrementKg,
  });

  final String exerciseId;
  final int targetRepsMin;
  final int targetRepsMax;
  final int targetRir;
  final String? equipment;
  final double? weightIncrementKg;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ExerciseProgressionParams &&
        other.exerciseId == exerciseId &&
        other.targetRepsMin == targetRepsMin &&
        other.targetRepsMax == targetRepsMax &&
        other.targetRir == targetRir &&
        other.equipment == equipment &&
        other.weightIncrementKg == weightIncrementKg;
  }

  @override
  int get hashCode => Object.hash(
        exerciseId,
        targetRepsMin,
        targetRepsMax,
        targetRir,
        equipment,
        weightIncrementKg,
      );
}

final exerciseProgressionProvider = FutureProvider.autoDispose
    .family<ProgressionRecommendation, ExerciseProgressionParams>(
        (ref, params) async {
  final useCase = ref.watch(calculateProgressionUseCaseProvider);
  final configuredIncrement = params.weightIncrementKg ??
      ref.watch(
        userSettingsProvider.select(
          (s) => s.incrementForEquipment(params.equipment),
        ),
      );
  final result = await useCase.execute(
    exerciseId: params.exerciseId,
    targetRepsMin: params.targetRepsMin,
    targetRepsMax: params.targetRepsMax,
    targetRir: params.targetRir,
    equipment: params.equipment,
    weightIncrementKg: configuredIncrement,
  );

  return result.fold(
    (recommendation) => recommendation,
    (failure) => throw failure,
  );
});
