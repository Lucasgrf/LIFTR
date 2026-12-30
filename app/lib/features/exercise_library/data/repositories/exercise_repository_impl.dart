import 'dart:io';

import 'package:personal_fitness_os/core/errors/failures.dart';
import 'package:personal_fitness_os/core/errors/result.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/network/network_info.dart';
import 'package:personal_fitness_os/features/exercise_library/data/datasources/exercise_local_datasource.dart';
import 'package:personal_fitness_os/features/exercise_library/data/datasources/exercise_remote_datasource.dart';
import 'package:personal_fitness_os/features/exercise_library/data/models/exercise_model.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/repositories/exercise_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Implementation of the ExerciseRepository using Supabase remote data source
/// with offline-first local cache fallback.
class ExerciseRepositoryImpl implements ExerciseRepository {
  const ExerciseRepositoryImpl(
    this._remoteDataSource, {
    this._localDataSource,
    this._networkInfo,
    this._isOfflineMode,
    this._onConnectivityFallback,
  });

  final ExerciseRemoteDataSource _remoteDataSource;
  final ExerciseLocalDataSource? _localDataSource;
  final NetworkInfo? _networkInfo;
  final bool Function()? _isOfflineMode;
  final void Function(bool offline)? _onConnectivityFallback;

  Future<bool> _shouldUseOffline() async {
    if (_localDataSource == null) return false;
    if (_isOfflineMode?.call() == true) return true;
    if (_networkInfo != null) {
      try {
        final connected = await _networkInfo.isConnected;
        if (!connected) {
          _onConnectivityFallback?.call(true);
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  @override
  Future<Result<List<Exercise>, Failure>> getExercises() async {
    final local = _localDataSource;
    if (local != null && await _shouldUseOffline()) {
      try {
        return Success(local.getExercises().map((m) => m.toDomain()).toList());
      } catch (e, stack) {
        return Err(
          CacheFailure('Erro ao ler cache local de exercícios: $e', stack),
        );
      }
    }

    try {
      if (local != null) {
        await _flushPendingNotes(local);
      }
      final models = await _remoteDataSource.fetchExercises();
      if (local != null) {
        try {
          await local.saveExercises(models);
        } catch (e, stack) {
          return Err(
            CacheFailure('Erro ao salvar cache local de exercícios: $e', stack),
          );
        }
      }
      final pending = local?.getPendingNotes() ?? const <String, String>{};
      final entities = models
          .map(
            (m) => pending.containsKey(m.id)
                ? m.toDomain().copyWith(personalNotes: pending[m.id])
                : m.toDomain(),
          )
          .toList();
      return Success(entities);
    } on PostgrestException catch (e, stack) {
      if (local != null && isNetworkError(e)) {
        _onConnectivityFallback?.call(true);
        try {
          return Success(
            local.getExercises().map((m) => m.toDomain()).toList(),
          );
        } catch (cacheErr, cacheStack) {
          return Err(
            CacheFailure(
              'Erro ao ler cache local de exercícios: $cacheErr',
              cacheStack,
            ),
          );
        }
      }
      return Err(ServerFailure(e.message, stack));
    } catch (e, stack) {
      if (local != null && isNetworkError(e)) {
        _onConnectivityFallback?.call(true);
        try {
          return Success(
            local.getExercises().map((m) => m.toDomain()).toList(),
          );
        } catch (cacheErr, cacheStack) {
          return Err(
            CacheFailure(
              'Erro ao ler cache local de exercícios: $cacheErr',
              cacheStack,
            ),
          );
        }
      }
      if (e is SocketException) {
        return Err(NetworkFailure('Sem conexão com a internet. Verifique sua rede.', stack));
      }
      return Err(UnexpectedFailure('Erro inesperado ao carregar exercícios: $e', stack));
    }
  }

  @override
  Future<Result<Exercise, Failure>> getExerciseById(String id) async {
    final local = _localDataSource;
    if (local != null && await _shouldUseOffline()) {
      try {
        final cached = local.getExerciseById(id);
        if (cached != null) return Success(cached.toDomain());
      } catch (e, stack) {
        return Err(
          CacheFailure('Erro ao ler exercício no cache local: $e', stack),
        );
      }
    }

    try {
      final model = await _remoteDataSource.fetchExerciseById(id);
      if (local != null) {
        try {
          await local.upsertExercise(model);
        } catch (e, stack) {
          return Err(
            CacheFailure('Erro ao salvar exercício no cache local: $e', stack),
          );
        }
      }
      return Success(model.toDomain());
    } on PostgrestException catch (e, stack) {
      if (local != null && isNetworkError(e)) {
        _onConnectivityFallback?.call(true);
        try {
          final cached = local.getExerciseById(id);
          if (cached != null) return Success(cached.toDomain());
        } catch (cacheErr, cacheStack) {
          return Err(
            CacheFailure(
              'Erro ao ler exercício no cache local: $cacheErr',
              cacheStack,
            ),
          );
        }
      }
      return Err(ServerFailure(e.message, stack));
    } catch (e, stack) {
      if (local != null && isNetworkError(e)) {
        _onConnectivityFallback?.call(true);
        try {
          final cached = local.getExerciseById(id);
          if (cached != null) return Success(cached.toDomain());
        } catch (cacheErr, cacheStack) {
          return Err(
            CacheFailure(
              'Erro ao ler exercício no cache local: $cacheErr',
              cacheStack,
            ),
          );
        }
      }
      if (e is SocketException) {
        return Err(NetworkFailure('Sem conexão com a internet.', stack));
      }
      return Err(UnexpectedFailure('Erro ao buscar exercício: $e', stack));
    }
  }

  @override
  Future<Result<Exercise, Failure>> createCustomExercise({
    required String name,
    required String primaryMuscleGroup,
    List<String>? secondaryMuscles,
    String? equipment,
    String? movementPattern,
    String? instructions,
    String? commonMistakes,
    String? videoUrl,
    String? personalNotes,
  }) async {
    try {
      final data = {
        'name': name,
        'primary_muscle_group': primaryMuscleGroup,
        if (secondaryMuscles != null && secondaryMuscles.isNotEmpty)
          'secondary_muscles': secondaryMuscles,
        if (equipment != null && equipment.isNotEmpty) 'equipment': equipment,
        if (movementPattern != null && movementPattern.isNotEmpty)
          'movement_pattern': movementPattern,
        if (instructions != null && instructions.isNotEmpty)
          'instructions': instructions,
        if (commonMistakes != null && commonMistakes.isNotEmpty)
          'common_mistakes': commonMistakes,
        if (videoUrl != null && videoUrl.isNotEmpty) 'video_url': videoUrl,
        if (personalNotes != null && personalNotes.isNotEmpty)
          'personal_notes': personalNotes,
      };

      final model = await _remoteDataSource.insertCustomExercise(data);
      return Success(model.toDomain());
    } on PostgrestException catch (e, stack) {
      return Err(ServerFailure(e.message, stack));
    } on SocketException catch (e, stack) {
      return Err(NetworkFailure('Sem conexão com a internet ao salvar exercício.', stack));
    } catch (e, stack) {
      return Err(UnexpectedFailure('Erro ao criar exercício customizado: $e', stack));
    }
  }

  Future<void> _flushPendingNotes(ExerciseLocalDataSource local) async {
    final pending = local.getPendingNotes();
    if (pending.isEmpty) return;
    for (final entry in pending.entries) {
      try {
        final model = await _remoteDataSource.updateExerciseNotes(
          entry.key,
          entry.value,
        );
        await local.clearPendingNote(entry.key);
        await local.upsertExercise(model);
      } catch (e, stack) {
        appErrorLogger(
          e,
          stackTrace: stack,
          context: 'ExerciseRepositoryImpl._flushPendingNotes(${entry.key})',
        );
        if (isNetworkError(e)) break;
      }
    }
  }

  @override
  Future<Result<Exercise, Failure>> updateExerciseNotes({
    required String exerciseId,
    required String notes,
  }) async {
    Future<Result<Exercise, Failure>?> saveLocally() async {
      final local = _localDataSource;
      if (local == null) return null;
      await local.setPendingNote(exerciseId, notes);
      final cached = local.getExerciseById(exerciseId);
      if (cached == null) return null;
      final updated = cached.toDomain().copyWith(personalNotes: notes);
      final updatedModel = ExerciseModel.fromDomain(updated);
      await local.upsertExercise(updatedModel);
      return Success(updated);
    }

    if (await _shouldUseOffline()) {
      final localRes = await saveLocally();
      if (localRes != null) return localRes;
      return const Err(NetworkFailure('Sem conexão com a internet.'));
    }

    try {
      final model = await _remoteDataSource.updateExerciseNotes(exerciseId, notes);
      await _localDataSource?.clearPendingNote(exerciseId);
      await _localDataSource?.upsertExercise(model);
      return Success(model.toDomain());
    } on PostgrestException catch (e, stack) {
      return Err(ServerFailure(e.message, stack));
    } on SocketException catch (_, stack) {
      final localRes = await saveLocally();
      if (localRes != null) {
        _onConnectivityFallback?.call(true);
        return localRes;
      }
      return Err(NetworkFailure('Sem conexão com a internet.', stack));
    } catch (e, stack) {
      return Err(UnexpectedFailure('Erro ao atualizar notas: $e', stack));
    }
  }

  @override
  Future<Result<void, Failure>> deleteCustomExercise(String id) async {
    try {
      await _remoteDataSource.softDeleteExercise(id);
      return const Success(null);
    } on PostgrestException catch (e, stack) {
      return Err(ServerFailure(e.message, stack));
    } on SocketException catch (e, stack) {
      return Err(NetworkFailure('Sem conexão com a internet.', stack));
    } catch (e, stack) {
      return Err(UnexpectedFailure('Erro ao deletar exercício: $e', stack));
    }
  }
}
