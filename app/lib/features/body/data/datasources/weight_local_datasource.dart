import 'dart:convert';

import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/features/body/data/models/weight_entry_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum PendingWeightOpType {
  logWeight,
  upsertDaily,
  deleteEntry,
}

class PendingWeightOp {
  const PendingWeightOp({
    required this.id,
    required this.type,
    required this.payload,
    required this.createdAt,
  });

  final String id;
  final PendingWeightOpType type;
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

  factory PendingWeightOp.fromJson(Map<String, dynamic> json) {
    final typeName = json['type'] as String? ?? 'upsertDaily';
    final parsedType = PendingWeightOpType.values.firstWhere(
      (e) => e.name == typeName,
      orElse: () => PendingWeightOpType.upsertDaily,
    );
    return PendingWeightOp(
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

/// Offline-first local cache and outbox queue for body weight entries backed
/// by [SharedPreferences], scoped per authenticated [userId] when present.
class WeightLocalDataSource {
  WeightLocalDataSource(
    this._prefs, {
    this.userId,
  });

  static const String _entriesKey = 'liftr_cached_weight_entries_v1';
  static const String _outboxKey = 'liftr_weight_outbox_v1';

  final SharedPreferences _prefs;
  final String? userId;

  String get _effectiveEntriesKey {
    final trimmed = userId?.trim() ?? '';
    if (trimmed.isEmpty) return _entriesKey;
    return '${_entriesKey}_$trimmed';
  }

  String get _effectiveOutboxKey {
    final trimmed = userId?.trim() ?? '';
    if (trimmed.isEmpty) return _outboxKey;
    return '${_outboxKey}_$trimmed';
  }

  bool _belongsToActiveUser(WeightEntryModel entry) {
    final active = userId?.trim() ?? '';
    if (active.isEmpty) return true;
    final owner = entry.userId?.trim() ?? '';
    if (owner.isEmpty || owner == 'offline_user') return true;
    return owner == active;
  }

  static bool _isSameLocalDay(DateTime a, DateTime b) {
    final al = a.toLocal();
    final bl = b.toLocal();
    return al.year == bl.year && al.month == bl.month && al.day == bl.day;
  }

  List<WeightEntryModel> getAllEntries() {
    final raw = _prefs.getString(_effectiveEntriesKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final entries = <WeightEntryModel>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          final model = WeightEntryModel.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (_belongsToActiveUser(model)) {
            entries.add(model);
          }
        } catch (e, stack) {
          appErrorLogger(
            e,
            stackTrace: stack,
            context: 'WeightLocalDataSource.getAllEntries.item',
          );
        }
      }
      entries.sort((a, b) => b.measuredAt.compareTo(a.measuredAt));
      return entries;
    } catch (e, stack) {
      appErrorLogger(
        e,
        stackTrace: stack,
        context: 'WeightLocalDataSource.getAllEntries',
      );
      return const [];
    }
  }

  Future<void> _writeEntries(List<WeightEntryModel> entries) async {
    final pendingLocalIds = <String>{};
    for (final op in getPendingOps()) {
      final localId = op.payload['local_id'] as String?;
      if (localId != null && localId.isNotEmpty) pendingLocalIds.add(localId);
    }
    entries.sort((a, b) => b.measuredAt.compareTo(a.measuredAt));
    final seen = <String>{};
    final deduped = entries.where((e) => seen.add(e.id)).toList();
    final protected = deduped.where((e) => pendingLocalIds.contains(e.id)).toList();
    final others = deduped
        .where((e) => !pendingLocalIds.contains(e.id))
        .take(365)
        .toList();
    final retained = [...protected, ...others]
      ..sort((a, b) => b.measuredAt.compareTo(a.measuredAt));
    await _prefs.setString(
      _effectiveEntriesKey,
      jsonEncode(retained.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> saveEntries(List<WeightEntryModel> remoteEntries) async {
    final pendingOps = getPendingOps();
    final pendingLocalIds = <String>{};
    final pendingDeletedIds = <String>{};
    for (final op in pendingOps) {
      if (op.type == PendingWeightOpType.deleteEntry) {
        final id = op.payload['entry_id'] as String?;
        if (id != null) pendingDeletedIds.add(id);
      } else {
        final localId = op.payload['local_id'] as String?;
        if (localId != null) pendingLocalIds.add(localId);
      }
    }

    final unsyncedLocals = getAllEntries()
        .where((e) => pendingLocalIds.contains(e.id))
        .toList();
    final filteredRemote = remoteEntries
        .where(
          (e) => _belongsToActiveUser(e) && !pendingDeletedIds.contains(e.id),
        )
        .toList();

    await _writeEntries([...unsyncedLocals, ...filteredRemote]);
  }

  Future<void> saveEntry(
    WeightEntryModel entry, {
    bool replaceSameLocalDay = false,
  }) async {
    final existing = List<WeightEntryModel>.from(getAllEntries());
    existing.removeWhere((e) {
      if (e.id == entry.id) return true;
      if (replaceSameLocalDay && _isSameLocalDay(e.measuredAt, entry.measuredAt)) {
        return true;
      }
      return false;
    });
    existing.add(entry);
    await _writeEntries(existing);
  }

  Future<void> replaceLocalEntry(
    String localId,
    WeightEntryModel synced,
  ) async {
    final existing = List<WeightEntryModel>.from(getAllEntries())
      ..removeWhere((e) => e.id == localId || e.id == synced.id)
      ..add(synced);
    await _writeEntries(existing);
  }

  Future<void> deleteLocalEntry(String entryId) async {
    final existing = List<WeightEntryModel>.from(getAllEntries())
      ..removeWhere((e) => e.id == entryId);
    await _writeEntries(existing);
  }

  List<PendingWeightOp> getPendingOps() {
    final raw = _prefs.getString(_effectiveOutboxKey);
    if (raw == null || raw.isEmpty) return <PendingWeightOp>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <PendingWeightOp>[];
      final ops = <PendingWeightOp>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          ops.add(PendingWeightOp.fromJson(Map<String, dynamic>.from(item)));
        } catch (e, stack) {
          appErrorLogger(
            e,
            stackTrace: stack,
            context: 'WeightLocalDataSource.getPendingOps.item',
          );
        }
      }
      return ops;
    } catch (e, stack) {
      appErrorLogger(
        e,
        stackTrace: stack,
        context: 'WeightLocalDataSource.getPendingOps',
      );
      return <PendingWeightOp>[];
    }
  }

  int get pendingCount => getPendingOps().length;

  Future<void> _writeOps(List<PendingWeightOp> ops) async {
    await _prefs.setString(
      _effectiveOutboxKey,
      jsonEncode(ops.map((o) => o.toJson()).toList()),
    );
  }

  Future<void> enqueueOp(PendingWeightOp op) async {
    final ops = getPendingOps().toList();
    // Coalesce multiple offline daily upserts for the same local calendar day.
    if (op.type == PendingWeightOpType.upsertDaily) {
      final measuredRaw = op.payload['measured_at'] as String?;
      final measured = measuredRaw != null ? DateTime.tryParse(measuredRaw) : null;
      if (measured != null) {
        ops.removeWhere((existing) {
          if (existing.type != PendingWeightOpType.upsertDaily) return false;
          final existingRaw = existing.payload['measured_at'] as String?;
          final existingDate =
              existingRaw != null ? DateTime.tryParse(existingRaw) : null;
          return existingDate != null && _isSameLocalDay(existingDate, measured);
        });
      }
    }
    ops.add(op);
    await _writeOps(ops);
  }

  Future<void> removeOp(String opId) async {
    final ops = getPendingOps().where((o) => o.id != opId).toList();
    await _writeOps(ops);
  }

  /// Drops an unsynced local insert/upsert op when the user deletes that entry
  /// before it ever synced to the server. Returns `true` if handled locally.
  Future<bool> cancelPendingInsertIfUnsynced(String entryId) async {
    final ops = getPendingOps().toList();
    final before = ops.length;
    ops.removeWhere(
      (o) =>
          (o.type == PendingWeightOpType.logWeight ||
              o.type == PendingWeightOpType.upsertDaily) &&
          o.payload['local_id'] == entryId,
    );
    if (ops.length == before) return false;
    await _writeOps(ops);
    return true;
  }
}
