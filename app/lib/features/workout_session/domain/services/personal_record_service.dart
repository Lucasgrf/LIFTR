import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/session_exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';

/// Category of personal record detected for a working set.
enum PrKind {
  maxWeight,
  estimated1Rm,
  setVolume,
}

/// Historical personal-record baseline for a single exercise.
@immutable
class ExercisePrBaseline {
  const ExercisePrBaseline({
    this.bestWeightKg = 0.0,
    this.bestEstimated1Rm = 0.0,
    this.bestSetVolumeKg = 0.0,
    this.priorSessionsCount = 0,
  });

  final double bestWeightKg;
  final double bestEstimated1Rm;
  final double bestSetVolumeKg;
  final int priorSessionsCount;

  bool get hasHistory =>
      priorSessionsCount > 0 &&
      (bestWeightKg > 0 || bestEstimated1Rm > 0 || bestSetVolumeKg > 0);
}

/// Personal record achieved by a logged working set.
@immutable
class SetPrHit {
  const SetPrHit({
    required this.exerciseId,
    required this.exerciseName,
    required this.setNumber,
    required this.kinds,
    required this.weightKg,
    required this.reps,
    required this.estimated1Rm,
    required this.setVolumeKg,
  });

  final String exerciseId;
  final String exerciseName;
  final int setNumber;
  final Set<PrKind> kinds;
  final double weightKg;
  final int reps;
  final double estimated1Rm;
  final double setVolumeKg;

  String get summaryLabel {
    final fmtWeight = _fmtKg(weightKg);
    if (kinds.contains(PrKind.estimated1Rm)) {
      return '1RM estimado ${_fmtKg(estimated1Rm)} kg ($fmtWeight × $reps)';
    }
    if (kinds.contains(PrKind.maxWeight)) {
      return 'Carga máxima $fmtWeight kg ($fmtWeight × $reps)';
    }
    return 'Volume da série ${_fmtKg(setVolumeKg)} kg ($fmtWeight × $reps)';
  }

  static String _fmtKg(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(1).replaceAll('.', ',');
  }
}

/// Contextual rep goal hint to break a PR at the current target weight.
@immutable
class PrGoalHint {
  const PrGoalHint({
    required this.kind,
    required this.targetReps,
    required this.atWeightKg,
    required this.message,
  });

  final PrKind kind;
  final int targetReps;
  final double atWeightKg;
  final String message;
}

/// Pure domain service for computing historical PR baselines, live PR hits,
/// contextual PR hints, and post-workout PR summaries.
class PersonalRecordService {
  const PersonalRecordService._();

  static const double _weightTolerance = 0.05;
  static const double _oneRmTolerance = 0.1;
  static const double _volumeTolerance = 0.5;

  /// Epley estimated 1RM formula: `w * (1 + r / 30)`.
  static double estimate1Rm(double weightKg, int reps) {
    if (weightKg <= 0 || reps <= 0) return 0.0;
    if (reps == 1) return weightKg;
    return weightKg * (1.0 + reps / 30.0);
  }

  /// Builds historical PR baselines per `exerciseId` from completed sessions.
  static Map<String, ExercisePrBaseline> computeBaselines(
    List<WorkoutSession> completedSessions, {
    String? excludeSessionId,
    DateTime? beforeDate,
    Set<String> perSideExerciseIds = const {},
  }) {
    final weightByEx = <String, double>{};
    final oneRmByEx = <String, double>{};
    final volByEx = <String, double>{};
    final sessionsByEx = <String, Set<String>>{};

    for (final session in completedSessions) {
      if (!session.isCompleted) continue;
      if (excludeSessionId != null && session.id == excludeSessionId) continue;
      final sessionDate = session.completedAt ?? session.startedAt;
      if (beforeDate != null && !sessionDate.isBefore(beforeDate)) continue;

      for (final se in session.exercises) {
        if (se.isTimed) continue;
        final isPerSide = perSideExerciseIds.contains(se.exerciseId);
        var hasValidSet = false;
        for (final set in se.sets) {
          if (!set.isWorkingSet || set.weightKg <= 0 || set.repsCompleted <= 0) {
            continue;
          }
          hasValidSet = true;
          final w = set.weightKg;
          final oneRm = estimate1Rm(w, set.repsCompleted);
          final vol = set.effectiveVolumeKg(isPerSide: isPerSide);

          weightByEx[se.exerciseId] = math.max(
            weightByEx[se.exerciseId] ?? 0.0,
            w,
          );
          oneRmByEx[se.exerciseId] = math.max(
            oneRmByEx[se.exerciseId] ?? 0.0,
            oneRm,
          );
          volByEx[se.exerciseId] = math.max(
            volByEx[se.exerciseId] ?? 0.0,
            vol,
          );
        }
        if (hasValidSet) {
          sessionsByEx.putIfAbsent(se.exerciseId, () => <String>{}).add(
            session.id,
          );
        }
      }
    }

    return {
      for (final entry in sessionsByEx.entries)
        entry.key: ExercisePrBaseline(
          bestWeightKg: weightByEx[entry.key] ?? 0.0,
          bestEstimated1Rm: oneRmByEx[entry.key] ?? 0.0,
          bestSetVolumeKg: volByEx[entry.key] ?? 0.0,
          priorSessionsCount: entry.value.length,
        ),
    };
  }

  /// Evaluates whether a single logged working set broke a historical PR.
  /// Returns `null` for timed exercises, warmups, invalid sets, or when there
  /// is no prior completed session baseline for the exercise.
  static SetPrHit? evaluateSetPr({
    required SessionExercise exercise,
    required LoggedSet set,
    required ExercisePrBaseline? baseline,
    bool isPerSide = false,
  }) {
    if (exercise.isTimed ||
        !set.isWorkingSet ||
        set.weightKg <= 0 ||
        set.repsCompleted <= 0 ||
        baseline == null ||
        !baseline.hasHistory) {
      return null;
    }

    final oneRm = estimate1Rm(set.weightKg, set.repsCompleted);
    final setVol = set.effectiveVolumeKg(isPerSide: isPerSide);
    final kinds = <PrKind>{};

    if (set.weightKg > baseline.bestWeightKg + _weightTolerance) {
      kinds.add(PrKind.maxWeight);
    }
    if (oneRm > baseline.bestEstimated1Rm + _oneRmTolerance) {
      kinds.add(PrKind.estimated1Rm);
    }
    if (setVol > baseline.bestSetVolumeKg + _volumeTolerance) {
      kinds.add(PrKind.setVolume);
    }

    if (kinds.isEmpty) return null;

    return SetPrHit(
      exerciseId: exercise.exerciseId,
      exerciseName: exercise.exercise?.name ?? 'Exercício',
      setNumber: set.setNumber,
      kinds: kinds,
      weightKg: set.weightKg,
      reps: set.repsCompleted,
      estimated1Rm: oneRm,
      setVolumeKg: setVol,
    );
  }

  /// Computes a realistic contextual hint telling the user how many reps at
  /// [weightKg] would set a new PR.
  static PrGoalHint? computeGoalHint({
    required double weightKg,
    required int targetRepsMin,
    required int targetRepsMax,
    required ExercisePrBaseline? baseline,
  }) {
    if (weightKg <= 0 || baseline == null || !baseline.hasHistory) {
      return null;
    }

    final fmtW = SetPrHit._fmtKg(weightKg);
    if (weightKg > baseline.bestWeightKg + _weightTolerance) {
      final minReps = math.max(1, targetRepsMin);
      return PrGoalHint(
        kind: PrKind.maxWeight,
        targetReps: minReps,
        atWeightKg: weightKg,
        message: 'Nova carga máxima! $minReps+ reps com $fmtW kg para novo PR',
      );
    }

    if (baseline.bestEstimated1Rm <= 0) return null;
    final rawNeeded = ((baseline.bestEstimated1Rm / weightKg) - 1.0) * 30.0;
    if (!rawNeeded.isFinite) return null;
    final maxRealistic = math.max(targetRepsMax, targetRepsMin) + 4;
    int? repsNeeded;
    final startReps = math.max(1, rawNeeded.floor());
    for (var r = startReps; r <= maxRealistic; r++) {
      if (estimate1Rm(weightKg, r) >
          baseline.bestEstimated1Rm + _oneRmTolerance) {
        repsNeeded = r;
        break;
      }
    }
    if (repsNeeded == null) {
      return null;
    }

    return PrGoalHint(
      kind: PrKind.estimated1Rm,
      targetReps: repsNeeded,
      atWeightKg: weightKg,
      message: 'Faça $repsNeeded reps com $fmtW kg para novo PR de 1RM',
    );
  }

  /// Evaluates all PRs broken during a finished [session], strictly comparing
  /// against completed sessions prior to [session]. Deduplicates to the single
  /// best PR hit per exercise.
  static List<SetPrHit> evaluateSessionPrs({
    required WorkoutSession session,
    required List<WorkoutSession> historySessions,
    Set<String> perSideExerciseIds = const {},
  }) {
    final sessionDate = session.completedAt ?? session.startedAt;
    final baselines = computeBaselines(
      historySessions,
      excludeSessionId: session.id,
      beforeDate: sessionDate,
      perSideExerciseIds: perSideExerciseIds,
    );

    final hits = <SetPrHit>[];
    for (final se in session.exercises) {
      final baseline = baselines[se.exerciseId];
      if (baseline == null || !baseline.hasHistory || se.isTimed) continue;
      final isPerSide = perSideExerciseIds.contains(se.exerciseId);

      SetPrHit? bestHit;
      final mergedKinds = <PrKind>{};

      for (final set in se.sets) {
        final hit = evaluateSetPr(
          exercise: se,
          set: set,
          baseline: baseline,
          isPerSide: isPerSide,
        );
        if (hit == null) continue;
        mergedKinds.addAll(hit.kinds);
        if (bestHit == null ||
            hit.estimated1Rm > bestHit.estimated1Rm + _oneRmTolerance ||
            (hit.estimated1Rm >= bestHit.estimated1Rm - _oneRmTolerance &&
                hit.weightKg > bestHit.weightKg)) {
          bestHit = hit;
        }
      }

      if (bestHit != null) {
        hits.add(
          SetPrHit(
            exerciseId: bestHit.exerciseId,
            exerciseName: bestHit.exerciseName,
            setNumber: bestHit.setNumber,
            kinds: mergedKinds,
            weightKg: bestHit.weightKg,
            reps: bestHit.reps,
            estimated1Rm: bestHit.estimated1Rm,
            setVolumeKg: bestHit.setVolumeKg,
          ),
        );
      }
    }

    return hits;
  }
}
