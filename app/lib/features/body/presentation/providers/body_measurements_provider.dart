import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/storage/shared_preferences_provider.dart';
import 'package:personal_fitness_os/features/body/domain/entities/body_measurement_entry.dart';
import 'package:personal_fitness_os/routing/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Persists body circumference measurements (waist, arm, chest, thigh) per user
/// locally in `SharedPreferences` (zero DB migration required).
class BodyMeasurementsNotifier
    extends StateNotifier<List<BodyMeasurementEntry>> {
  BodyMeasurementsNotifier({
    required SharedPreferences? prefs,
    required String userId,
  }) : _prefs = prefs,
       _storageKey = 'liftr_body_measurements_$userId',
       super(_load(prefs, 'liftr_body_measurements_$userId'));

  static const _uuid = Uuid();
  final SharedPreferences? _prefs;
  final String _storageKey;

  static List<BodyMeasurementEntry> _load(
    SharedPreferences? prefs,
    String key,
  ) {
    if (prefs == null) return const [];
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final list = <BodyMeasurementEntry>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          final entry = BodyMeasurementEntry.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (entry.id.isNotEmpty && entry.hasAnyValue) {
            list.add(entry);
          }
        } catch (e, stack) {
          appErrorLogger(
            e,
            stackTrace: stack,
            context: 'BodyMeasurementsNotifier._load.item',
          );
        }
      }
      list.sort((a, b) => b.measuredAt.compareTo(a.measuredAt));
      return List<BodyMeasurementEntry>.unmodifiable(list);
    } catch (e, stack) {
      appErrorLogger(
        e,
        stackTrace: stack,
        context: 'BodyMeasurementsNotifier._load',
      );
      return const [];
    }
  }

  Future<void> _persist(List<BodyMeasurementEntry> next) async {
    final sorted = [...next]
      ..sort((a, b) => b.measuredAt.compareTo(a.measuredAt));
    if (!mounted) return;
    state = List<BodyMeasurementEntry>.unmodifiable(sorted);
    await _prefs?.setString(
      _storageKey,
      jsonEncode(sorted.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> addEntry({
    DateTime? measuredAt,
    double? waistCm,
    double? armCm,
    double? chestCm,
    double? thighCm,
    String? notes,
  }) async {
    final entry = BodyMeasurementEntry(
      id: _uuid.v4(),
      measuredAt: measuredAt ?? DateTime.now(),
      waistCm: waistCm,
      armCm: armCm,
      chestCm: chestCm,
      thighCm: thighCm,
      notes: notes?.trim().isNotEmpty == true ? notes!.trim() : null,
    );
    if (!entry.hasAnyValue) return;
    await _persist([entry, ...state]);
  }

  Future<void> updateEntry(BodyMeasurementEntry updated) async {
    if (!updated.hasAnyValue) return;
    final next = [
      for (final e in state)
        if (e.id == updated.id) updated else e,
    ];
    await _persist(next);
  }

  Future<void> restoreEntry(BodyMeasurementEntry entry) async {
    if (!entry.hasAnyValue) return;
    if (state.any((e) => e.id == entry.id)) return;
    await _persist([entry, ...state]);
  }

  Future<void> replaceAll(List<BodyMeasurementEntry> entries) async {
    final valid = entries.where((e) => e.id.isNotEmpty && e.hasAnyValue).toList();
    await _persist(valid);
  }

  Future<void> deleteEntry(String id) async {
    await _persist(state.where((e) => e.id != id).toList());
  }

  ({double? latest, double? delta}) metricSummary(
    double? Function(BodyMeasurementEntry entry) selector,
  ) {
    final values = state.map(selector).whereType<double>().toList();
    if (values.isEmpty) return (latest: null, delta: null);
    final latest = values.first;
    final delta = values.length >= 2 ? latest - values[1] : null;
    return (latest: latest, delta: delta);
  }
}

final bodyMeasurementsProvider =
    StateNotifierProvider<BodyMeasurementsNotifier, List<BodyMeasurementEntry>>(
      (ref) {
        final prefs = ref.watch(sharedPreferencesProvider);
        final userId = ref.watch(activeUserIdProvider) ?? 'guest';
        return BodyMeasurementsNotifier(prefs: prefs, userId: userId);
      },
    );
