import 'package:flutter/foundation.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/core/utils/pt_br_copy_utils.dart';
import 'package:personal_fitness_os/features/training/domain/entities/set_template.dart';
import 'package:personal_fitness_os/features/training/domain/entities/workout.dart';
import 'package:personal_fitness_os/features/training/domain/entities/workout_exercise.dart';
import 'package:personal_fitness_os/features/training/domain/repositories/training_repository.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/session_exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';

/// Summary of structural differences between the source [Workout] template
/// and a completed/in-progress [WorkoutSession].
class WorkoutTemplateDiff {
  const WorkoutTemplateDiff({
    this.swappedCount = 0,
    this.addedCount = 0,
    this.reordered = false,
    this.setsCountChangedCount = 0,
  });

  final int swappedCount;
  final int addedCount;
  final bool reordered;
  final int setsCountChangedCount;

  bool get hasChanges =>
      swappedCount > 0 ||
      addedCount > 0 ||
      reordered ||
      setsCountChangedCount > 0;

  String get summaryPtBr {
    final parts = <String>[
      if (swappedCount > 0)
        pluralize(swappedCount, 'exercício trocado', 'exercícios trocados'),
      if (addedCount > 0)
        pluralize(addedCount, 'exercício adicionado', 'exercícios adicionados'),
      if (setsCountChangedCount > 0)
        pluralize(
          setsCountChangedCount,
          'alteração de séries',
          'alterações de séries',
        ),
      if (reordered) 'ordem alterada',
    ];
    return parts.join(' · ');
  }
}

/// Computes and optionally applies structural session edits (swaps, additions,
/// working-set count changes, and exercise order) back onto the source
/// [Workout] template.
class WorkoutTemplateSyncService {
  const WorkoutTemplateSyncService();

  static WorkoutTemplateDiff computeDiff({
    required Workout sourceWorkout,
    required WorkoutSession session,
  }) {
    final sortedSource = [...sourceWorkout.exercises]
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final sortedSession = [...session.exercises]
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    final sourceByExerciseId = <String, WorkoutExercise>{
      for (final we in sortedSource) we.exerciseId: we,
    };

    var swappedCount = 0;
    var addedCount = 0;
    var setsCountChangedCount = 0;
    final matchedSourceOrder = <int>[];

    for (final se in sortedSession) {
      final replacedId = se.replacedExerciseId;
      final isSwap = replacedId != null &&
          replacedId != se.exerciseId &&
          sourceByExerciseId.containsKey(replacedId);

      if (isSwap) {
        swappedCount++;
        final srcWe = sourceByExerciseId[replacedId]!;
        final idx = sortedSource.indexOf(srcWe);
        if (idx >= 0) matchedSourceOrder.add(idx);
        final workingCount = _effectiveWorkingSetsCount(se);
        if (workingCount > 0 && workingCount != srcWe.setTemplates.length) {
          setsCountChangedCount++;
        }
        continue;
      }

      final srcWe = sourceByExerciseId[se.exerciseId];
      if (srcWe == null) {
        addedCount++;
        continue;
      }

      final idx = sortedSource.indexOf(srcWe);
      if (idx >= 0) matchedSourceOrder.add(idx);
      final workingCount = _effectiveWorkingSetsCount(se);
      if (workingCount > 0 && workingCount != srcWe.setTemplates.length) {
        setsCountChangedCount++;
      }
    }

    var reordered = false;
    for (var i = 1; i < matchedSourceOrder.length; i++) {
      if (matchedSourceOrder[i] < matchedSourceOrder[i - 1]) {
        reordered = true;
        break;
      }
    }

    return WorkoutTemplateDiff(
      swappedCount: swappedCount,
      addedCount: addedCount,
      reordered: reordered,
      setsCountChangedCount: setsCountChangedCount,
    );
  }

  static int _effectiveWorkingSetsCount(SessionExercise se) {
    final completedWorking = se.sets.where((s) => s.isWorkingSet).length;
    return completedWorking;
  }

  static List<SetTemplate> _buildTemplates({
    required String workoutExerciseId,
    required int count,
    required int repsMin,
    required int repsMax,
    required int rir,
    required int restSeconds,
    double? targetWeight,
  }) {
    final safeCount = count > 0 ? count : 1;
    return List<SetTemplate>.generate(safeCount, (idx) {
      return SetTemplate(
        id: '',
        workoutExerciseId: workoutExerciseId,
        setNumber: idx + 1,
        setType: SetType.working,
        targetRepsMin: repsMin > 0 ? repsMin : 8,
        targetRepsMax: repsMax >= repsMin && repsMax > 0 ? repsMax : 12,
        targetWeight: targetWeight,
        targetRirMin: rir,
        targetRirMax: rir,
        restSeconds: restSeconds > 0
            ? restSeconds
            : AppConstants.defaultRestSeconds,
      );
    });
  }

  /// Applies swaps, additions, working-set count changes, and ordering from
  /// [session] onto [sourceWorkout]. Returns `true` when all operations
  /// succeeded.
  Future<bool> applyChanges({
    required TrainingRepository trainingRepository,
    required Workout sourceWorkout,
    required WorkoutSession session,
  }) async {
    final sortedSource = [...sourceWorkout.exercises]
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final sortedSession = [...session.exercises]
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    final sourceByExerciseId = <String, WorkoutExercise>{
      for (final we in sortedSource) we.exerciseId: we,
    };

    var allSucceeded = true;
    final orderedWorkoutExerciseIds = <String>[];
    final handledSourceIds = <String>{};

    for (var i = 0; i < sortedSession.length; i++) {
      final se = sortedSession[i];
      final replacedId = se.replacedExerciseId;
      final isSwap = replacedId != null &&
          replacedId != se.exerciseId &&
          sourceByExerciseId.containsKey(replacedId);

      if (isSwap) {
        final oldWe = sourceByExerciseId[replacedId]!;
        handledSourceIds.add(oldWe.id);
        final workingCount = _effectiveWorkingSetsCount(se);
        final clonedCount = workingCount > 0
            ? workingCount
            : (oldWe.setTemplates.isNotEmpty
                  ? oldWe.setTemplates.length
                  : se.targetSetsCount);
        final templates = oldWe.setTemplates.isNotEmpty &&
                workingCount == oldWe.setTemplates.length
            ? oldWe.setTemplates
            : _buildTemplates(
                workoutExerciseId: '',
                count: clonedCount,
                repsMin: se.targetRepsMin,
                repsMax: se.targetRepsMax,
                rir: se.targetRir,
                restSeconds: se.targetRestSeconds,
              );

        final addResult = await trainingRepository.addExerciseToWorkout(
          workoutId: sourceWorkout.id,
          exerciseId: se.exerciseId,
          sortOrder: i,
          initialSetTemplates: templates,
        );
        final addedWe = addResult.fold((w) => w, (_) {
          allSucceeded = false;
          return null;
        });
        if (addedWe != null) {
          orderedWorkoutExerciseIds.add(addedWe.id);
          final delResult =
              await trainingRepository.deleteWorkoutExercise(oldWe.id);
          delResult.fold((_) {}, (_) => allSucceeded = false);
        }
        continue;
      }

      final existingWe = sourceByExerciseId[se.exerciseId];
      if (existingWe == null) {
        final workingCount = _effectiveWorkingSetsCount(se);
        final templates = _buildTemplates(
          workoutExerciseId: '',
          count: workingCount > 0 ? workingCount : se.targetSetsCount,
          repsMin: se.targetRepsMin,
          repsMax: se.targetRepsMax,
          rir: se.targetRir,
          restSeconds: se.targetRestSeconds,
        );
        final addResult = await trainingRepository.addExerciseToWorkout(
          workoutId: sourceWorkout.id,
          exerciseId: se.exerciseId,
          sortOrder: i,
          initialSetTemplates: templates,
        );
        final addedWe = addResult.fold((w) => w, (_) {
          allSucceeded = false;
          return null;
        });
        if (addedWe != null) {
          orderedWorkoutExerciseIds.add(addedWe.id);
        }
        continue;
      }

      handledSourceIds.add(existingWe.id);
      orderedWorkoutExerciseIds.add(existingWe.id);

      final workingCount = _effectiveWorkingSetsCount(se);
      if (workingCount > 0 && workingCount != existingWe.setTemplates.length) {
        final refTemplate = existingWe.setTemplates.isNotEmpty
            ? existingWe.setTemplates.last
            : null;
        final nextTemplates = _buildTemplates(
          workoutExerciseId: existingWe.id,
          count: workingCount,
          repsMin: refTemplate?.targetRepsMin ?? se.targetRepsMin,
          repsMax: refTemplate?.targetRepsMax ?? se.targetRepsMax,
          rir: refTemplate?.targetRirMin ?? se.targetRir,
          restSeconds: refTemplate?.restSeconds ?? se.targetRestSeconds,
          targetWeight: refTemplate?.targetWeight,
        );
        final cfgResult = await trainingRepository.configureSetTemplates(
          workoutExerciseId: existingWe.id,
          setTemplates: nextTemplates,
        );
        cfgResult.fold((_) {}, (_) => allSucceeded = false);
      }
    }

    // Preserve any source workout exercises that were not present in session.
    for (final we in sortedSource) {
      if (!handledSourceIds.contains(we.id) &&
          !orderedWorkoutExerciseIds.contains(we.id)) {
        orderedWorkoutExerciseIds.add(we.id);
      }
    }

    if (orderedWorkoutExerciseIds.length > 1) {
      final reorderResult = await trainingRepository.reorderWorkoutExercises(
        workoutId: sourceWorkout.id,
        orderedWorkoutExerciseIds: orderedWorkoutExerciseIds,
      );
      reorderResult.fold((_) {}, (failure) {
        allSucceeded = false;
        if (kDebugMode) {
          // Recorded for diagnostics without coupling pure domain service to UI.
        }
      });
    }

    return allSucceeded;
  }
}
