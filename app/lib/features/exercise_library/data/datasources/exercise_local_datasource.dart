import 'dart:convert';

import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/features/exercise_library/data/models/exercise_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Offline-first local cache for the exercise library catalog, scoped per
/// authenticated [userId] so custom exercises and pending notes stay isolated.
class ExerciseLocalDataSource {
  ExerciseLocalDataSource(
    this._prefs, {
    this.userId,
  });

  static const String _exercisesKey = 'liftr_cached_exercises_v1';
  static const String _pendingNotesKey = 'liftr_pending_exercise_notes_v1';

  final SharedPreferences _prefs;
  final String? userId;

  String get _effectiveKey {
    final trimmed = userId?.trim() ?? '';
    if (trimmed.isEmpty) return _exercisesKey;
    return '${_exercisesKey}_$trimmed';
  }

  String get _effectivePendingNotesKey {
    final trimmed = userId?.trim() ?? '';
    if (trimmed.isEmpty) return _pendingNotesKey;
    return '${_pendingNotesKey}_$trimmed';
  }

  Map<String, String> getPendingNotes() {
    final raw = _prefs.getString(_effectivePendingNotesKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return {
        for (final entry in decoded.entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      };
    } catch (e, stack) {
      appErrorLogger(
        e,
        stackTrace: stack,
        context: 'ExerciseLocalDataSource.getPendingNotes',
      );
      return {};
    }
  }

  Future<void> setPendingNote(String exerciseId, String notes) async {
    final map = getPendingNotes()..[exerciseId] = notes;
    await _prefs.setString(_effectivePendingNotesKey, jsonEncode(map));
  }

  Future<void> clearPendingNote(String exerciseId) async {
    final map = getPendingNotes();
    if (!map.containsKey(exerciseId)) return;
    map.remove(exerciseId);
    if (map.isEmpty) {
      await _prefs.remove(_effectivePendingNotesKey);
    } else {
      await _prefs.setString(_effectivePendingNotesKey, jsonEncode(map));
    }
  }

  Future<void> saveExercises(List<ExerciseModel> exercises) async {
    final pendingNotes = getPendingNotes();
    final payload = exercises
        .where((e) => e.deletedAt == null)
        .map((e) {
          final pending = pendingNotes[e.id];
          final merged = pending == null
              ? e
              : ExerciseModel.fromDomain(
                  e.toDomain().copyWith(personalNotes: pending),
                );
          return merged.toJson();
        })
        .toList();
    await _prefs.setString(_effectiveKey, jsonEncode(payload));
  }

  Future<void> upsertExercise(ExerciseModel exercise) async {
    final current = getExercises();
    final idx = current.indexWhere((e) => e.id == exercise.id);
    if (idx >= 0) {
      current[idx] = exercise;
    } else {
      current.add(exercise);
    }
    current.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    await saveExercises(current);
  }

  List<ExerciseModel> getExercises() {
    final raw = _prefs.getString(_effectiveKey);
    if (raw == null || raw.isEmpty) return [];
    final pendingNotes = getPendingNotes();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final items = <ExerciseModel>[];
      for (final entry in decoded) {
        if (entry is Map) {
          try {
            final model =
                ExerciseModel.fromJson(Map<String, dynamic>.from(entry));
            if (model.deletedAt == null) {
              final pending = pendingNotes[model.id];
              items.add(
                pending == null
                    ? model
                    : ExerciseModel.fromDomain(
                        model.toDomain().copyWith(personalNotes: pending),
                      ),
              );
            }
          } catch (_) {}
        }
      }
      return items;
    } catch (_) {
      return [];
    }
  }

  ExerciseModel? getExerciseById(String id) {
    for (final ex in getExercises()) {
      if (ex.id == id) return ex;
    }
    return null;
  }
}
