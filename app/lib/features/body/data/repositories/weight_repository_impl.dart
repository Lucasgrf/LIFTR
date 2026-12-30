import 'dart:io';

import 'package:personal_fitness_os/core/errors/failures.dart';
import 'package:personal_fitness_os/core/errors/result.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/network/network_info.dart';
import 'package:personal_fitness_os/features/body/data/datasources/weight_local_datasource.dart';
import 'package:personal_fitness_os/features/body/data/datasources/weight_remote_datasource.dart';
import 'package:personal_fitness_os/features/body/data/models/weight_entry_model.dart';
import 'package:personal_fitness_os/features/body/domain/entities/weight_entry.dart';
import 'package:personal_fitness_os/features/body/domain/repositories/weight_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

class WeightRepositoryImpl implements WeightRepository {
  WeightRepositoryImpl(
    this._remoteDataSource, {
    this._localDataSource,
    this._networkInfo,
    this._isOfflineMode,
    this._onConnectivityFallback,
    this._onPendingCountChanged,
  });

  final WeightRemoteDataSource _remoteDataSource;
  final WeightLocalDataSource? _localDataSource;
  final NetworkInfo? _networkInfo;
  final bool Function()? _isOfflineMode;
  final void Function(bool offline)? _onConnectivityFallback;
  final void Function(int count)? _onPendingCountChanged;

  static const _uuid = Uuid();
  bool _isSyncing = false;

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

  bool _isNetworkLikeError(Object error) {
    if (error is SocketException || error is HttpException) return true;
    final msg = error.toString().toLowerCase();
    return msg.contains('socketexception') ||
        msg.contains('failed host lookup') ||
        msg.contains('network is unreachable') ||
        msg.contains('connection refused') ||
        msg.contains('connection closed') ||
        msg.contains('timed out') ||
        msg.contains('clientexception');
  }

  void _notifyPendingCount() {
    final local = _localDataSource;
    if (local == null) return;
    _onPendingCountChanged?.call(local.pendingCount);
  }

  Future<Result<WeightEntry, Failure>> _enqueueLocalWeight({
    required PendingWeightOpType opType,
    required double weightKg,
    required DateTime measuredAt,
    String? notes,
  }) async {
    final local = _localDataSource!;
    final localId = 'local-weight-${_uuid.v4()}';
    final model = WeightEntryModel(
      id: localId,
      userId: local.userId ?? 'offline_user',
      weight: weightKg,
      measuredAt: measuredAt.toUtc(),
      notes: notes,
      createdAt: DateTime.now().toUtc(),
    );
    await local.saveEntry(
      model,
      replaceSameLocalDay: opType == PendingWeightOpType.upsertDaily,
    );
    await local.enqueueOp(
      PendingWeightOp(
        id: _uuid.v4(),
        type: opType,
        payload: {
          'local_id': localId,
          'weight': weightKg,
          'measured_at': measuredAt.toUtc().toIso8601String(),
          'notes': ?notes,
        },
        createdAt: DateTime.now().toUtc(),
      ),
    );
    _notifyPendingCount();
    return Success(model.toDomain());
  }

  @override
  Future<Result<WeightEntry, Failure>> logWeight({
    required double weightKg,
    required DateTime measuredAt,
    String? notes,
  }) async {
    if (await _shouldUseOffline()) {
      return _enqueueLocalWeight(
        opType: PendingWeightOpType.logWeight,
        weightKg: weightKg,
        measuredAt: measuredAt,
        notes: notes,
      );
    }

    try {
      final model = await _remoteDataSource.insertWeightEntry({
        'weight': weightKg,
        'measured_at': measuredAt.toUtc().toIso8601String(),
        'notes': ?notes,
      });
      await _localDataSource?.saveEntry(model);
      return Success(model.toDomain());
    } on AuthException catch (e, stack) {
      return Err(AuthFailure(e.message, stack));
    } on PostgrestException catch (e, stack) {
      return Err(ServerFailure(e.message, stack));
    } catch (e, stack) {
      if (_localDataSource != null && _isNetworkLikeError(e)) {
        _onConnectivityFallback?.call(true);
        return _enqueueLocalWeight(
          opType: PendingWeightOpType.logWeight,
          weightKg: weightKg,
          measuredAt: measuredAt,
          notes: notes,
        );
      }
      if (e is SocketException) {
        return Err(NetworkFailure('Sem conexão com a internet.', stack));
      }
      return Err(UnexpectedFailure('Erro ao registrar peso: $e', stack));
    }
  }

  @override
  Future<Result<WeightEntry, Failure>> upsertDailyWeight({
    required double weightKg,
    required DateTime measuredAt,
    String? notes,
  }) async {
    if (await _shouldUseOffline()) {
      return _enqueueLocalWeight(
        opType: PendingWeightOpType.upsertDaily,
        weightKg: weightKg,
        measuredAt: measuredAt,
        notes: notes,
      );
    }

    try {
      final model = await _performRemoteUpsertDailyWeight(
        weightKg: weightKg,
        measuredAt: measuredAt,
        notes: notes,
      );
      await _localDataSource?.saveEntry(model, replaceSameLocalDay: true);
      return Success(model.toDomain());
    } on AuthException catch (e, stack) {
      return Err(AuthFailure(e.message, stack));
    } on PostgrestException catch (e, stack) {
      return Err(ServerFailure(e.message, stack));
    } catch (e, stack) {
      if (_localDataSource != null && _isNetworkLikeError(e)) {
        _onConnectivityFallback?.call(true);
        return _enqueueLocalWeight(
          opType: PendingWeightOpType.upsertDaily,
          weightKg: weightKg,
          measuredAt: measuredAt,
          notes: notes,
        );
      }
      if (e is SocketException) {
        return Err(NetworkFailure('Sem conexão com a internet.', stack));
      }
      return Err(UnexpectedFailure('Erro ao registrar peso: $e', stack));
    }
  }

  Future<WeightEntryModel> _performRemoteUpsertDailyWeight({
    required double weightKg,
    required DateTime measuredAt,
    String? notes,
  }) async {
    final localTime = measuredAt.toLocal();
    final dayStartLocal = DateTime(
      localTime.year,
      localTime.month,
      localTime.day,
    );
    final dayEndLocal = DateTime(
      localTime.year,
      localTime.month,
      localTime.day,
      23,
      59,
      59,
      999,
    );
    final existing = await _remoteDataSource.fetchWeightEntriesInRange(
      start: dayStartLocal.toUtc(),
      end: dayEndLocal.toUtc(),
    );
    final payload = <String, dynamic>{
      'weight': weightKg,
      'measured_at': measuredAt.toUtc().toIso8601String(),
      'notes': ?notes,
    };
    return existing.isNotEmpty
        ? await _remoteDataSource.updateWeightEntry(existing.last.id, payload)
        : await _remoteDataSource.insertWeightEntry(payload);
  }

  @override
  Future<Result<List<WeightEntry>, Failure>> getWeightHistory({
    int limit = 100,
    int offset = 0,
  }) async {
    if (await _shouldUseOffline()) {
      final cached = _localDataSource!.getAllEntries();
      final slice = cached.skip(offset).take(limit).map((m) => m.toDomain()).toList();
      return Success(slice);
    }

    try {
      final models = await _remoteDataSource.fetchWeightHistory(
        limit: limit,
        offset: offset,
      );
      if (offset == 0 && _localDataSource != null) {
        await _localDataSource.saveEntries(models);
        final merged = _localDataSource
            .getAllEntries()
            .take(limit)
            .map((m) => m.toDomain())
            .toList();
        return Success(merged);
      }
      return Success(models.map((m) => m.toDomain()).toList());
    } on AuthException catch (e, stack) {
      return Err(AuthFailure(e.message, stack));
    } on PostgrestException catch (e, stack) {
      return Err(ServerFailure(e.message, stack));
    } catch (e, stack) {
      if (_localDataSource != null && _isNetworkLikeError(e)) {
        _onConnectivityFallback?.call(true);
        final cached = _localDataSource.getAllEntries();
        final slice =
            cached.skip(offset).take(limit).map((m) => m.toDomain()).toList();
        return Success(slice);
      }
      if (e is SocketException) {
        return Err(NetworkFailure('Sem conexão com a internet.', stack));
      }
      return Err(
        UnexpectedFailure('Erro ao carregar histórico de peso: $e', stack),
      );
    }
  }

  @override
  Future<Result<List<WeightEntry>, Failure>> getWeightEntriesInRange({
    required DateTime start,
    required DateTime end,
  }) async {
    if (await _shouldUseOffline()) {
      final filtered = _localDataSource!
          .getAllEntries()
          .where(
            (e) =>
                !e.measuredAt.isBefore(start) && !e.measuredAt.isAfter(end),
          )
          .map((m) => m.toDomain())
          .toList();
      return Success(filtered);
    }

    try {
      final models = await _remoteDataSource.fetchWeightEntriesInRange(
        start: start,
        end: end,
      );
      return Success(models.map((m) => m.toDomain()).toList());
    } on AuthException catch (e, stack) {
      return Err(AuthFailure(e.message, stack));
    } on PostgrestException catch (e, stack) {
      return Err(ServerFailure(e.message, stack));
    } catch (e, stack) {
      if (_localDataSource != null && _isNetworkLikeError(e)) {
        _onConnectivityFallback?.call(true);
        final filtered = _localDataSource
            .getAllEntries()
            .where(
              (e) =>
                  !e.measuredAt.isBefore(start) && !e.measuredAt.isAfter(end),
            )
            .map((m) => m.toDomain())
            .toList();
        return Success(filtered);
      }
      if (e is SocketException) {
        return Err(NetworkFailure('Sem conexão com a internet.', stack));
      }
      return Err(
        UnexpectedFailure(
          'Erro ao buscar registros de peso do período: $e',
          stack,
        ),
      );
    }
  }

  @override
  Future<Result<void, Failure>> deleteWeightEntry(String entryId) async {
    if (await _shouldUseOffline()) {
      return _enqueueLocalDelete(entryId);
    }

    try {
      await _remoteDataSource.deleteWeightEntry(entryId);
      await _localDataSource?.deleteLocalEntry(entryId);
      return const Success(null);
    } on AuthException catch (e, stack) {
      return Err(AuthFailure(e.message, stack));
    } on PostgrestException catch (e, stack) {
      return Err(ServerFailure(e.message, stack));
    } catch (e, stack) {
      if (_localDataSource != null && _isNetworkLikeError(e)) {
        _onConnectivityFallback?.call(true);
        return _enqueueLocalDelete(entryId);
      }
      if (e is SocketException) {
        return Err(NetworkFailure('Sem conexão com a internet.', stack));
      }
      return Err(
        UnexpectedFailure('Erro ao excluir registro de peso: $e', stack),
      );
    }
  }

  Future<Result<void, Failure>> _enqueueLocalDelete(String entryId) async {
    final local = _localDataSource!;
    await local.deleteLocalEntry(entryId);
    final canceled = await local.cancelPendingInsertIfUnsynced(entryId);
    if (!canceled) {
      await local.enqueueOp(
        PendingWeightOp(
          id: _uuid.v4(),
          type: PendingWeightOpType.deleteEntry,
          payload: {'entry_id': entryId},
          createdAt: DateTime.now().toUtc(),
        ),
      );
    }
    _notifyPendingCount();
    return const Success(null);
  }

  /// Flushes queued offline weight operations to Supabase when online.
  /// Returns `true` if at least one operation synced successfully.
  Future<bool> syncPendingOperations() async {
    final local = _localDataSource;
    if (local == null || _isSyncing) return false;
    final ops = local.getPendingOps();
    if (ops.isEmpty) return false;

    _isSyncing = true;
    var anySynced = false;
    try {
      for (final op in ops) {
        try {
          switch (op.type) {
            case PendingWeightOpType.logWeight:
              final weight = (op.payload['weight'] as num).toDouble();
              final measuredAt = DateTime.parse(
                op.payload['measured_at'] as String,
              );
              final notes = op.payload['notes'] as String?;
              final localId = op.payload['local_id'] as String?;
              final synced = await _remoteDataSource.insertWeightEntry({
                'weight': weight,
                'measured_at': measuredAt.toUtc().toIso8601String(),
                'notes': ?notes,
              });
              if (localId != null) {
                await local.replaceLocalEntry(localId, synced);
              } else {
                await local.saveEntry(synced);
              }
              await local.removeOp(op.id);
              anySynced = true;

            case PendingWeightOpType.upsertDaily:
              final weight = (op.payload['weight'] as num).toDouble();
              final measuredAt = DateTime.parse(
                op.payload['measured_at'] as String,
              );
              final notes = op.payload['notes'] as String?;
              final localId = op.payload['local_id'] as String?;
              final synced = await _performRemoteUpsertDailyWeight(
                weightKg: weight,
                measuredAt: measuredAt,
                notes: notes,
              );
              if (localId != null) {
                await local.replaceLocalEntry(localId, synced);
              } else {
                await local.saveEntry(synced, replaceSameLocalDay: true);
              }
              await local.removeOp(op.id);
              anySynced = true;

            case PendingWeightOpType.deleteEntry:
              final entryId = op.payload['entry_id'] as String?;
              if (entryId != null && entryId.isNotEmpty) {
                await _remoteDataSource.deleteWeightEntry(entryId);
              }
              await local.removeOp(op.id);
              anySynced = true;
          }
        } catch (e, stack) {
          if (_isNetworkLikeError(e)) {
            break;
          }
          appErrorLogger(
            e,
            stackTrace: stack,
            context: 'WeightRepositoryImpl.syncPendingOperations(${op.type.name})',
          );
          // Only drop permanent malformed-payload errors or idempotent deletes
          // for rows that no longer exist. Preserve auth/401/403/429/5xx ops!
          final isPermanentMalformed =
              e is PostgrestException && (e.code == '22P02' || e.code == '23503');
          final isAlreadyGoneDelete =
              op.type == PendingWeightOpType.deleteEntry &&
                  e is PostgrestException &&
                  (e.code == 'PGRST116' || e.code == '404');
          if (isPermanentMalformed || isAlreadyGoneDelete) {
            await local.removeOp(op.id);
          } else {
            break;
          }
        }
      }
    } finally {
      _isSyncing = false;
      _notifyPendingCount();
    }
    return anySynced;
  }
}
