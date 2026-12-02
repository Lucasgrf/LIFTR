import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:personal_fitness_os/core/storage/shared_preferences_provider.dart';
import 'package:personal_fitness_os/core/theme/workout_card_palette.dart';
import 'package:personal_fitness_os/features/training/domain/entities/training_plan.dart';
import 'package:personal_fitness_os/features/training/domain/entities/workout.dart';
import 'package:personal_fitness_os/routing/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists per-workout paper card color overrides (`workoutId -> palette index`).
class WorkoutCardColorsNotifier extends StateNotifier<Map<String, int>> {
  WorkoutCardColorsNotifier({SharedPreferences? prefs, this.userId})
    : _prefs = prefs,
      super(_load(prefs, userId: userId));

  static const String _storageKey = 'liftr_workout_card_colors_v1';

  final SharedPreferences? _prefs;
  final String? userId;

  static String _keyForUser(String? userId) {
    final trimmed = userId?.trim() ?? '';
    if (trimmed.isEmpty) return _storageKey;
    return '${_storageKey}_$trimmed';
  }

  static Map<String, int> _load(SharedPreferences? prefs, {String? userId}) {
    final raw = prefs?.getString(_keyForUser(userId));
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      final result = <String, int>{};
      for (final entry in decoded.entries) {
        final key = entry.key;
        final value = entry.value;
        if (key is String && value is int) {
          result[key] = value % WorkoutCardPalette.colors.length;
        }
      }
      return result;
    } catch (_) {
      return const {};
    }
  }

  int indexFor(Workout workout, {int? fallbackIndex}) {
    return (state[workout.id] ?? fallbackIndex ?? workout.sortOrder).abs() %
        WorkoutCardPalette.colors.length;
  }

  void setColorIndex(String workoutId, int colorIndex) {
    final normalized = colorIndex.abs() % WorkoutCardPalette.colors.length;
    state = {...state, workoutId: normalized};
    _prefs?.setString(_keyForUser(userId), jsonEncode(state));
  }
}

final workoutCardColorsProvider =
    StateNotifierProvider<WorkoutCardColorsNotifier, Map<String, int>>((ref) {
      final prefs = ref.watch(sharedPreferencesProvider);
      final userId = ref.watch(activeUserIdProvider);
      return WorkoutCardColorsNotifier(prefs: prefs, userId: userId);
    });

Color resolveWorkoutCardColor(
  Workout workout,
  Map<String, int> overrides, {
  int? fallbackIndex,
}) {
  final index = overrides[workout.id] ?? fallbackIndex ?? workout.sortOrder;
  return WorkoutCardPalette.forIndex(index);
}

Color resolveWorkoutCardColorById({
  required String? workoutId,
  required String workoutName,
  required List<TrainingPlan> plans,
  required Map<String, int> overrides,
}) {
  if (workoutId != null) {
    final override = overrides[workoutId];
    if (override != null) {
      return WorkoutCardPalette.forIndex(override);
    }
    for (final plan in plans) {
      for (final workout in plan.workouts) {
        if (workout.id == workoutId) {
          return resolveWorkoutCardColor(workout, overrides);
        }
      }
    }
  }
  return WorkoutCardPalette.forWorkout(workoutName);
}
