import 'package:flutter/foundation.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';

/// Pure Domain Entity representing an exercise performed during a live workout session.
@immutable
class SessionExercise {
  const SessionExercise({
    required this.id,
    required this.sessionId,
    required this.exerciseId,
    this.sortOrder = 0,
    this.notes,
    this.supersetGroupId,
    this.replacedExerciseId,
    this.exercise,
    this.sets = const [],
    this.targetRestSeconds = AppConstants.defaultRestSeconds,
    this.targetSetsCount = 3,
    this.targetRepsMin = 8,
    this.targetRepsMax = 12,
    this.targetRir = 2,
    this.prescribedSetTypes = const [],
    this.createdAt,
  });

  final String id;
  final String sessionId;
  final String exerciseId;
  final int sortOrder;
  final String? notes;
  final String? supersetGroupId;
  final String? replacedExerciseId;
  final Exercise? exercise;
  final List<LoggedSet> sets;
  final int targetRestSeconds;
  final int targetSetsCount;
  final int targetRepsMin;
  final int targetRepsMax;
  final int targetRir;
  final List<SetType> prescribedSetTypes;
  final DateTime? createdAt;

  bool get isCardio => exercise?.isCardio ?? false;

  bool get isTimedIsometric => exercise?.isTimedIsometric ?? false;

  bool get isTimed => exercise?.isTimed ?? false;

  int get completedSetsCount => sets.length;

  int get completedWorkingSetsCount {
    if (isCardio) {
      return sets.where((s) => s.isTimedSet || s.repsCompleted > 0).length;
    }
    if (isTimedIsometric) {
      return sets
          .where(
            (s) =>
                !s.isWarmup &&
                s.setType != SetType.warmup &&
                (s.isTimedSet ||
                    (s.durationSeconds ?? 0) > 0 ||
                    s.repsCompleted > 0),
          )
          .length;
    }
    return sets.where((s) => s.isWorkingSet).length;
  }

  int get totalCardioDurationSeconds {
    if (!isCardio) return 0;
    return sets.fold<int>(0, (sum, s) {
      if (s.durationSeconds != null && s.durationSeconds! > 0) {
        return sum + s.durationSeconds!;
      }
      if (s.repsCompleted > 0) {
        return sum + (s.repsCompleted * 60);
      }
      return sum;
    });
  }

  double get totalVolumeKg =>
      isCardio ? 0.0 : sets.fold(0.0, (sum, set) => sum + set.volumeKg);

  /// Effective exercise volume accounting for unilateral (`×2` per side) load.
  double effectiveVolumeKg({bool isPerSide = false}) => isCardio
      ? 0.0
      : sets.fold(
          0.0,
          (sum, set) => sum + set.effectiveVolumeKg(isPerSide: isPerSide),
        );

  SessionExercise copyWith({
    String? id,
    String? sessionId,
    String? exerciseId,
    int? sortOrder,
    String? notes,
    String? supersetGroupId,
    bool clearSupersetGroup = false,
    String? replacedExerciseId,
    Exercise? exercise,
    List<LoggedSet>? sets,
    int? targetRestSeconds,
    int? targetSetsCount,
    int? targetRepsMin,
    int? targetRepsMax,
    int? targetRir,
    List<SetType>? prescribedSetTypes,
    DateTime? createdAt,
  }) {
    return SessionExercise(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      exerciseId: exerciseId ?? this.exerciseId,
      sortOrder: sortOrder ?? this.sortOrder,
      notes: notes ?? this.notes,
      supersetGroupId:
          clearSupersetGroup ? null : (supersetGroupId ?? this.supersetGroupId),
      replacedExerciseId: replacedExerciseId ?? this.replacedExerciseId,
      exercise: exercise ?? this.exercise,
      sets: sets ?? this.sets,
      targetRestSeconds: targetRestSeconds ?? this.targetRestSeconds,
      targetSetsCount: targetSetsCount ?? this.targetSetsCount,
      targetRepsMin: targetRepsMin ?? this.targetRepsMin,
      targetRepsMax: targetRepsMax ?? this.targetRepsMax,
      targetRir: targetRir ?? this.targetRir,
      prescribedSetTypes: prescribedSetTypes ?? this.prescribedSetTypes,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SessionExercise &&
        other.id == id &&
        other.sessionId == sessionId &&
        other.exerciseId == exerciseId &&
        other.sortOrder == sortOrder &&
        other.notes == notes &&
        other.supersetGroupId == supersetGroupId &&
        other.replacedExerciseId == replacedExerciseId &&
        other.exercise == exercise &&
        listEquals(other.sets, sets) &&
        other.targetRestSeconds == targetRestSeconds &&
        other.targetSetsCount == targetSetsCount &&
        other.targetRepsMin == targetRepsMin &&
        other.targetRepsMax == targetRepsMax &&
        other.targetRir == targetRir &&
        listEquals(other.prescribedSetTypes, prescribedSetTypes);
  }

  @override
  int get hashCode => Object.hash(
        id,
        sessionId,
        exerciseId,
        sortOrder,
        notes,
        supersetGroupId,
        replacedExerciseId,
        exercise,
        Object.hashAll(sets),
        targetRestSeconds,
        targetSetsCount,
        targetRepsMin,
        targetRepsMax,
        targetRir,
        Object.hashAll(prescribedSetTypes),
      );
}
