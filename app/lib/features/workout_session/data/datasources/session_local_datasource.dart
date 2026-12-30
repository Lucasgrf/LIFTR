import 'dart:convert';

import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/features/workout_session/data/models/workout_session_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum PendingSessionOpType {
  startSession,
  logSet,
  updateSet,
  deleteSet,
  addExercise,
  swapExercise,
  finishSession,
  abandonSession,
}

class PendingSessionOp {
  const PendingSessionOp({
    required this.id,
    required this.type,
    required this.payload,
    required this.createdAt,
  });

  final String id;
  final PendingSessionOpType type;
  final Map<String, dynamic> payload;
  final DateTime createdAt;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type.name,
      'payload': payload,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory PendingSessionOp.fromJson(Map<String, dynamic> json) {
    final typeName = json['type'] as String? ?? 'logSet';
    final parsedType = PendingSessionOpType.values.firstWhere(
      (e) => e.name == typeName,
      orElse: () => PendingSessionOpType.logSet,
    );
    return PendingSessionOp(
      id: json['id'] as String,
      type: parsedType,
      payload: Map<String, dynamic>.from(
        json['payload'] as Map? ?? const {},
      ),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

/// Offline-first local cache and outbox queue for workout sessions backed by
/// [SharedPreferences], scoped per authenticated [userId] when present.
class SessionLocalDataSource {
  SessionLocalDataSource(
    this._prefs, {
    this.userId,
  });

  static const String _sessionsKey = 'liftr_cached_sessions_v1';
  static const String _outboxKey = 'liftr_session_outbox_v1';

  final SharedPreferences _prefs;
  final String? userId;
  final Set<String> _inFlightOpIds = <String>{};
  final Set<String> _inFlightDeleteSetIds = <String>{};

  void markOpInFlight(PendingSessionOp op) {
    _inFlightOpIds.add(op.id);
    if (op.type == PendingSessionOpType.deleteSet) {
      final setId = op.payload['set_id'] as String?;
      if (setId != null) _inFlightDeleteSetIds.add(setId);
    }
  }

  void clearOpInFlight(PendingSessionOp op) {
    _inFlightOpIds.remove(op.id);
    if (op.type == PendingSessionOpType.deleteSet) {
      final setId = op.payload['set_id'] as String?;
      if (setId != null) _inFlightDeleteSetIds.remove(setId);
    }
  }

  bool isDeleteInFlight(String setId) => _inFlightDeleteSetIds.contains(setId);

  bool hasPendingOp(String opId) => getPendingOps().any((o) => o.id == opId);

  String get _effectiveSessionsKey {
    final trimmed = userId?.trim() ?? '';
    if (trimmed.isEmpty) return _sessionsKey;
    return '${_sessionsKey}_$trimmed';
  }

  String get _effectiveOutboxKey {
    final trimmed = userId?.trim() ?? '';
    if (trimmed.isEmpty) return _outboxKey;
    return '${_outboxKey}_$trimmed';
  }

  bool _belongsToActiveUser(WorkoutSessionModel session) {
    final active = userId?.trim() ?? '';
    if (active.isEmpty) return true;
    final owner = session.userId.trim();
    if (owner.isEmpty || owner == 'offline_user') return true;
    return owner == active;
  }

  Map<String, Map<String, dynamic>> _readSessionsMap() {
    final raw = _prefs.getString(_effectiveSessionsKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final result = <String, Map<String, dynamic>>{};
      for (final entry in decoded.entries) {
        if (entry.key is String && entry.value is Map) {
          result[entry.key as String] =
              Map<String, dynamic>.from(entry.value as Map);
        }
      }
      return result;
    } catch (e, stack) {
      appErrorLogger(
        e,
        stackTrace: stack,
        context: 'SessionLocalDataSource._readSessionsMap',
      );
      return {};
    }
  }

  Set<String> _protectedSessionIds(Map<String, Map<String, dynamic>> map) {
    final protected = <String>{};
    for (final entry in map.entries) {
      if (entry.value['status'] == 'in_progress') {
        protected.add(entry.key);
      }
    }
    for (final op in getPendingOps()) {
      final sessionId = op.payload['session_id'] as String?;
      if (sessionId != null && sessionId.isNotEmpty) {
        protected.add(sessionId);
      }
      if (op.type == PendingSessionOpType.startSession ||
          op.type == PendingSessionOpType.finishSession ||
          op.type == PendingSessionOpType.abandonSession) {
        final id = op.payload['id'] as String?;
        if (id != null && id.isNotEmpty) {
          protected.add(id);
        }
      }
    }
    return protected;
  }

  Future<void> _writeSessionsMap(Map<String, Map<String, dynamic>> map) async {
    // Retain up to 20 most recent sessions while NEVER evicting active
    // sessions or any session that still has unsynced pending outbox ops.
    if (map.length > 20) {
      final protectedIds = _protectedSessionIds(map);
      final retained = <String, Map<String, dynamic>>{};
      final candidates = <MapEntry<String, Map<String, dynamic>>>[];
      for (final entry in map.entries) {
        if (protectedIds.contains(entry.key)) {
          retained[entry.key] = entry.value;
        } else {
          candidates.add(entry);
        }
      }
      candidates.sort((a, b) {
        final aTime = a.value['started_at'] as String? ?? '';
        final bTime = b.value['started_at'] as String? ?? '';
        return bTime.compareTo(aTime);
      });
      final remainingSlots = 20 - retained.length;
      if (remainingSlots > 0) {
        for (final entry in candidates.take(remainingSlots)) {
          retained[entry.key] = entry.value;
        }
      }
      map = retained;
    }
    await _prefs.setString(_effectiveSessionsKey, jsonEncode(map));
  }

  Future<void> saveSession(WorkoutSessionModel session) async {
    final map = _readSessionsMap();
    map[session.id] = session.toFullJson();
    await _writeSessionsMap(map);
  }

  WorkoutSessionModel? getSessionById(String sessionId) {
    final map = _readSessionsMap();
    final json = map[sessionId];
    if (json == null) return null;
    try {
      final model = WorkoutSessionModel.fromJson(json);
      if (!_belongsToActiveUser(model)) return null;
      return model;
    } catch (e, stack) {
      appErrorLogger(
        e,
        stackTrace: stack,
        context: 'SessionLocalDataSource.getSessionById',
      );
      return null;
    }
  }

  List<WorkoutSessionModel> getAllCachedSessions() {
    final map = _readSessionsMap();
    final sessions = <WorkoutSessionModel>[];
    for (final json in map.values) {
      try {
        final model = WorkoutSessionModel.fromJson(json);
        if (_belongsToActiveUser(model)) {
          sessions.add(model);
        }
      } catch (e, stack) {
        appErrorLogger(
          e,
          stackTrace: stack,
          context: 'SessionLocalDataSource.getAllCachedSessions.item',
        );
      }
    }
    return sessions;
  }

  WorkoutSessionModel? getActiveSession() {
    final sessions = getAllCachedSessions()
        .where((s) => s.status == 'in_progress')
        .toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return sessions.firstOrNull;
  }

  WorkoutSessionModel? getLastCompletedSession() {
    final sessions = getAllCachedSessions()
        .where((s) => s.status == 'completed')
        .toList()
      ..sort((a, b) {
        final aDate = a.completedAt ?? a.startedAt;
        final bDate = b.completedAt ?? b.startedAt;
        return bDate.compareTo(aDate);
      });
    return sessions.firstOrNull;
  }

  List<PendingSessionOp> getPendingOps() {
    final raw = _prefs.getString(_effectiveOutboxKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final ops = <PendingSessionOp>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          ops.add(PendingSessionOp.fromJson(Map<String, dynamic>.from(item)));
        } catch (e, stack) {
          appErrorLogger(
            e,
            stackTrace: stack,
            context: 'SessionLocalDataSource.getPendingOps.item',
          );
          // Skip a single malformed entry without discarding valid queued ops.
        }
      }
      return ops;
    } catch (e, stack) {
      appErrorLogger(
        e,
        stackTrace: stack,
        context: 'SessionLocalDataSource.getPendingOps',
      );
      return [];
    }
  }

  int get pendingCount => getPendingOps().length;

  Future<void> _writeChain = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final completer = Future<T>.sync(() => _writeChain.then((_) => action()));
    _writeChain = completer.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return completer;
  }

  String get _effectiveDeadLetterKey {
    final trimmed = userId?.trim() ?? '';
    if (trimmed.isEmpty) return 'liftr_dead_letter_ops_v1';
    return 'liftr_dead_letter_ops_v1_$trimmed';
  }

  Future<void> quarantineOp(PendingSessionOp op, String reason) {
    return _serialized(() async {
      final raw = _prefs.getString(_effectiveDeadLetterKey);
      final list = <Map<String, dynamic>>[];
      if (raw != null && raw.isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is List) {
            for (final item in decoded) {
              if (item is Map) list.add(Map<String, dynamic>.from(item));
            }
          }
        } catch (e, stack) {
          appErrorLogger(
            e,
            stackTrace: stack,
            context: 'SessionLocalDataSource.quarantineOp.read',
          );
        }
      }
      list.add({
        ...op.toJson(),
        'quarantined_at': DateTime.now().toUtc().toIso8601String(),
        'reason': reason,
      });
      final trimmed = list.length > 50 ? list.sublist(list.length - 50) : list;
      await _prefs.setString(_effectiveDeadLetterKey, jsonEncode(trimmed));
      final ops = getPendingOps()..removeWhere((o) => o.id == op.id);
      await _writeOps(ops);
    });
  }

  Future<void> _writeOps(List<PendingSessionOp> ops) async {
    await _prefs.setString(
      _effectiveOutboxKey,
      jsonEncode(ops.map((o) => o.toJson()).toList()),
    );
  }

  Future<void> enqueueOp(PendingSessionOp op) {
    return _serialized(() async {
      final ops = getPendingOps()..add(op);
      await _writeOps(ops);
    });
  }

  Future<void> removeOp(String opId) {
    return _serialized(() async {
      final ops = getPendingOps()..removeWhere((o) => o.id == opId);
      await _writeOps(ops);
    });
  }

  /// If a set was logged offline and deleted before sync, drop its pending
  /// `logSet`/`updateSet` ops directly and return `true` so no remote delete is needed.
  Future<bool> cancelPendingSetOpsIfUnsynced(String setId) async {
    final ops = getPendingOps();
    final hasUnsyncedInsert = ops.any(
      (o) =>
          o.type == PendingSessionOpType.logSet &&
          o.payload['id'] == setId &&
          !_inFlightOpIds.contains(o.id),
    );
    if (!hasUnsyncedInsert) return false;
    ops.removeWhere(
      (o) =>
          !_inFlightOpIds.contains(o.id) &&
          ((o.type == PendingSessionOpType.logSet &&
                  o.payload['id'] == setId) ||
              (o.type == PendingSessionOpType.updateSet &&
                  o.payload['set_id'] == setId)),
    );
    await _writeOps(ops);
    return true;
  }

  /// If a set was deleted offline before sync, drop its pending `deleteSet` op
  /// directly and return `true` so restoring it requires no remote re-insert.
  /// Returns `false` if the delete is already in-flight so the caller enqueues
  /// a restore operation instead.
  Future<bool> cancelPendingDeleteOp(String setId) async {
    if (_inFlightDeleteSetIds.contains(setId)) return false;
    final ops = getPendingOps();
    final hasPendingDelete = ops.any(
      (o) =>
          o.type == PendingSessionOpType.deleteSet &&
          o.payload['set_id'] == setId &&
          !_inFlightOpIds.contains(o.id),
    );
    if (!hasPendingDelete) return false;
    ops.removeWhere(
      (o) =>
          o.type == PendingSessionOpType.deleteSet &&
          o.payload['set_id'] == setId &&
          !_inFlightOpIds.contains(o.id),
    );
    await _writeOps(ops);
    return true;
  }
}
