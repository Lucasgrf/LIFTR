import 'dart:convert';

import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/utils/duration_formatter.dart';
import 'package:personal_fitness_os/features/weekly_comparison/data/models/cardio_log_model.dart';
import 'package:personal_fitness_os/features/weekly_comparison/data/models/weekly_snapshot_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Offline-first local cache for standalone cardio logs and weekly snapshots,
/// scoped per authenticated [userId] when present.
class WeeklyComparisonLocalDataSource {
  WeeklyComparisonLocalDataSource(
    this._prefs, {
    this.userId,
  });

  static const String _cardioLogsKey = 'liftr_cardio_logs_v1';
  static const String _weeklySnapshotsKey = 'liftr_weekly_snapshots_v1';

  final SharedPreferences _prefs;
  final String? userId;

  String get _effectiveCardioKey {
    final trimmed = userId?.trim() ?? '';
    if (trimmed.isEmpty) return _cardioLogsKey;
    return '${_cardioLogsKey}_$trimmed';
  }

  String get _effectiveSnapshotsKey {
    final trimmed = userId?.trim() ?? '';
    if (trimmed.isEmpty) return _weeklySnapshotsKey;
    return '${_weeklySnapshotsKey}_$trimmed';
  }

  bool _belongsToActiveUser(String? ownerId) {
    final active = userId?.trim() ?? '';
    if (active.isEmpty) return true;
    final owner = ownerId?.trim() ?? '';
    if (owner.isEmpty || owner == 'local_user') return true;
    return owner == active;
  }

  List<CardioLogModel> getAllCardioLogs() {
    final raw = _prefs.getString(_effectiveCardioKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final logs = <CardioLogModel>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          final model = CardioLogModel.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (_belongsToActiveUser(model.userId)) {
            logs.add(model);
          }
        } catch (e, stack) {
          appErrorLogger(
            e,
            stackTrace: stack,
            context: 'WeeklyComparisonLocalDataSource.getAllCardioLogs.item',
          );
        }
      }
      return logs;
    } catch (e, stack) {
      appErrorLogger(
        e,
        stackTrace: stack,
        context: 'WeeklyComparisonLocalDataSource.getAllCardioLogs',
      );
      return const [];
    }
  }

  Future<void> saveCardioLog(CardioLogModel log) async {
    final existing = getAllCardioLogs().where((c) => c.id != log.id).toList();
    existing.add(log);
    existing.sort((a, b) => b.performedAt.compareTo(a.performedAt));
    final trimmed = existing.take(120).toList();
    await _prefs.setString(
      _effectiveCardioKey,
      jsonEncode(trimmed.map((c) => c.toJson()).toList()),
    );
  }

  Future<void> saveAllCardioLogsInRange({
    required DateTime start,
    required DateTime end,
    required List<CardioLogModel> remoteLogs,
  }) async {
    final outside = getAllCardioLogs().where((c) {
      return c.performedAt.isBefore(start) || c.performedAt.isAfter(end);
    }).toList();
    final combined = [...outside, ...remoteLogs]
      ..sort((a, b) => b.performedAt.compareTo(a.performedAt));
    final seen = <String>{};
    final deduped = combined.where((c) => seen.add(c.id)).take(120).toList();
    await _prefs.setString(
      _effectiveCardioKey,
      jsonEncode(deduped.map((c) => c.toJson()).toList()),
    );
  }

  Future<void> deleteCardioLog(String id) async {
    final filtered = getAllCardioLogs().where((c) => c.id != id).toList();
    await _prefs.setString(
      _effectiveCardioKey,
      jsonEncode(filtered.map((c) => c.toJson()).toList()),
    );
  }

  List<CardioLogModel> getCardioLogsInRange({
    required DateTime start,
    required DateTime end,
  }) {
    return getAllCardioLogs()
        .where(
          (c) => !c.performedAt.isBefore(start) && !c.performedAt.isAfter(end),
        )
        .toList()
      ..sort((a, b) => b.performedAt.compareTo(a.performedAt));
  }

  List<WeeklySnapshotModel> getRecentWeeklySnapshots() {
    final raw = _prefs.getString(_effectiveSnapshotsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final list = <WeeklySnapshotModel>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          final model = WeeklySnapshotModel.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (_belongsToActiveUser(model.userId)) {
            list.add(model);
          }
        } catch (e, stack) {
          appErrorLogger(
            e,
            stackTrace: stack,
            context: 'WeeklyComparisonLocalDataSource.getRecentWeeklySnapshots.item',
          );
        }
      }
      list.sort((a, b) => b.weekStart.compareTo(a.weekStart));
      return list;
    } catch (e, stack) {
      appErrorLogger(
        e,
        stackTrace: stack,
        context: 'WeeklyComparisonLocalDataSource.getRecentWeeklySnapshots',
      );
      return const [];
    }
  }

  Future<void> saveWeeklySnapshot(WeeklySnapshotModel snapshot) async {
    final key = isoDateKey(snapshot.weekStart);
    final others = getRecentWeeklySnapshots()
        .where((s) => isoDateKey(s.weekStart) != key)
        .toList();
    others.add(snapshot);
    others.sort((a, b) => b.weekStart.compareTo(a.weekStart));
    await _prefs.setString(
      _effectiveSnapshotsKey,
      jsonEncode(others.take(24).map((s) => s.toJson()).toList()),
    );
  }

  Future<void> saveWeeklySnapshots(List<WeeklySnapshotModel> snapshots) async {
    final map = <String, WeeklySnapshotModel>{};
    for (final s in getRecentWeeklySnapshots()) {
      map[isoDateKey(s.weekStart)] = s;
    }
    for (final s in snapshots) {
      map[isoDateKey(s.weekStart)] = s;
    }
    final sorted = map.values.toList()
      ..sort((a, b) => b.weekStart.compareTo(a.weekStart));
    await _prefs.setString(
      _effectiveSnapshotsKey,
      jsonEncode(sorted.take(24).map((s) => s.toJson()).toList()),
    );
  }
}
