import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/domain/services/personal_record_service.dart';

enum DeloadActionKind {
  reduceWeight,
  reduceVolume,
  swapVariation,
  adjustRepRange,
}

@immutable
class DeloadActionTip {
  const DeloadActionTip({
    required this.kind,
    required this.title,
    required this.subtitle,
  });

  final DeloadActionKind kind;
  final String title;
  final String subtitle;
}

@immutable
class ExercisePlateauInsight {
  const ExercisePlateauInsight({
    required this.exerciseId,
    required this.exerciseName,
    required this.stalledSessionsCount,
    required this.latestWeightKg,
    required this.suggestedDeloadWeightKg,
    required this.isPerformanceDrop,
    required this.reason,
    required this.tips,
  });

  final String exerciseId;
  final String exerciseName;
  final int stalledSessionsCount;
  final double latestWeightKg;
  final double suggestedDeloadWeightKg;
  final bool isPerformanceDrop;
  final String reason;
  final List<DeloadActionTip> tips;
}

@immutable
class DeloadSummary {
  const DeloadSummary({
    required this.plateauedExercises,
    required this.shouldSuggestDeloadWeek,
    required this.headline,
    required this.guidance,
  });

  final List<ExercisePlateauInsight> plateauedExercises;
  final bool shouldSuggestDeloadWeek;
  final String headline;
  final String guidance;
}

/// Pure domain service detecting exercise plateaus (3+ stalled sessions or
/// performance drop with elevated effort) and generating actionable deload
/// recommendations.
class PlateauDeloadService {
  const PlateauDeloadService._();

  static const int minStalledSessions = 3;
  static const double dropToleranceRatio = 0.015;
  static const double deloadFactor = 0.875; // −12.5%

  static double roundDeloadWeight(
    double rawWeightKg, {
    double incrementKg = 2.5,
  }) {
    if (rawWeightKg <= 0) return 0.0;
    final step = incrementKg > 0 ? incrementKg : 2.5;
    final target = rawWeightKg * deloadFactor;
    final snapped = (target / step).round() * step;
    return math.max(0.0, snapped);
  }

  static String formatKg(double value) {
    if ((value - value.roundToDouble()).abs() < 0.01) {
      return value.round().toString();
    }
    return value.toStringAsFixed(1).replaceAll('.', ',');
  }

  static DeloadSummary analyze(
    List<WorkoutSession> completedSessions, {
    String? excludeSessionId,
    DateTime? beforeDate,
    double weightIncrementKg = 2.5,
  }) {
    final entriesByExercise = <String, List<_ExerciseSessionStats>>{};

    for (final session in completedSessions) {
      if (!session.isCompleted) continue;
      if (excludeSessionId != null && session.id == excludeSessionId) continue;
      final date = session.completedAt ?? session.startedAt;
      if (beforeDate != null && !date.isBefore(beforeDate)) continue;

      for (final se in session.exercises) {
        if (se.isTimed) continue;
        final workingSets = se.sets
            .where((s) => s.isWorkingSet && s.repsCompleted > 0)
            .toList();
        if (workingSets.isEmpty) continue;

        final maxWeight = workingSets.fold<double>(
          0.0,
          (m, s) => s.weightKg > m ? s.weightKg : m,
        );
        final totalReps = workingSets.fold<int>(
          0,
          (sum, s) => sum + s.repsCompleted,
        );
        final best1Rm = workingSets.fold<double>(
          0.0,
          (m, s) => math.max(
            m,
            PersonalRecordService.estimate1Rm(s.weightKg, s.repsCompleted),
          ),
        );
        final highEffort =
            (session.perceivedExertion ?? 0.0) >= 8.5 ||
            workingSets.any((s) => s.isFailure);

        entriesByExercise.putIfAbsent(se.exerciseId, () => []).add(
              _ExerciseSessionStats(
                exerciseId: se.exerciseId,
                exerciseName: se.exercise?.name ?? 'Exercício',
                date: date,
                maxWeightKg: maxWeight,
                totalReps: totalReps,
                best1Rm: best1Rm,
                highEffort: highEffort,
              ),
            );
      }
    }

    final insights = <ExercisePlateauInsight>[];

    for (final entries in entriesByExercise.values) {
      if (entries.length < 2) continue;
      entries.sort((a, b) => b.date.compareTo(a.date));
      final latest = entries.first;
      final previous = entries[1];

      // Count consecutive sessions (starting from latest) without meaningful
      // progression in max weight, total reps, or best estimated 1RM.
      var stalledCount = 1;
      for (var i = 1; i < entries.length; i++) {
        final prev = entries[i];
        final improvedWeight = latest.maxWeightKg > prev.maxWeightKg + 0.05;
        final improvedReps = latest.totalReps > prev.totalReps;
        final improved1Rm = latest.best1Rm > prev.best1Rm + 0.1;
        if (!improvedWeight && !improvedReps && !improved1Rm) {
          stalledCount++;
        } else {
          break;
        }
      }

      final performanceDropped = previous.best1Rm > 0 &&
          latest.best1Rm < previous.best1Rm * (1.0 - dropToleranceRatio) &&
          (latest.highEffort || previous.highEffort);

      if (stalledCount < minStalledSessions && !performanceDropped) {
        continue;
      }

      final deloadKg = roundDeloadWeight(
        latest.maxWeightKg,
        incrementKg: weightIncrementKg,
      );
      final reason = performanceDropped && stalledCount < minStalledSessions
          ? 'Queda de performance com esforço elevado nas últimas sessões.'
          : 'Sem evolução de carga, reps ou 1RM há $stalledCount sessões.';

      final tips = <DeloadActionTip>[
        DeloadActionTip(
          kind: DeloadActionKind.reduceWeight,
          title: 'Deload de carga (−12,5%)',
          subtitle: deloadKg > 0
              ? 'Reduza para ${formatKg(deloadKg)} kg por 1 semana focando em técnica limpa (RIR 3–4).'
              : 'Reduza a carga em 10–15% por 1 semana mantendo técnica limpa.',
        ),
        const DeloadActionTip(
          kind: DeloadActionKind.reduceVolume,
          title: 'Reduzir volume',
          subtitle: 'Corte 1 série válida neste exercício durante a semana de recuperação.',
        ),
        const DeloadActionTip(
          kind: DeloadActionKind.swapVariation,
          title: 'Variar o estímulo',
          subtitle: 'Troque por uma variação equivalente ou ajuste a faixa de reps (ex.: 6–8 ou 12–15).',
        ),
      ];

      insights.add(
        ExercisePlateauInsight(
          exerciseId: latest.exerciseId,
          exerciseName: latest.exerciseName,
          stalledSessionsCount: stalledCount,
          latestWeightKg: latest.maxWeightKg,
          suggestedDeloadWeightKg: deloadKg,
          isPerformanceDrop: performanceDropped,
          reason: reason,
          tips: tips,
        ),
      );
    }

    insights.sort(
      (a, b) => b.stalledSessionsCount.compareTo(a.stalledSessionsCount),
    );

    final shouldDeloadWeek = insights.length >= 2 ||
        insights.any(
          (e) => e.isPerformanceDrop || e.stalledSessionsCount >= 4,
        );

    final headline = insights.isEmpty
        ? ''
        : shouldDeloadWeek
            ? 'Semana de deload recomendada'
            : '${insights.length} ${insights.length == 1 ? 'exercício em platô' : 'exercícios em platô'}';
    final guidance = shouldDeloadWeek
        ? 'Reduza carga em 10–15% ou corte 1 série por exercício durante 1 semana para recuperar performance.'
        : 'Considere deload pontual de carga, variação de exercício ou ajuste da faixa de repetições.';

    return DeloadSummary(
      plateauedExercises: insights,
      shouldSuggestDeloadWeek: shouldDeloadWeek,
      headline: headline,
      guidance: guidance,
    );
  }

  static Map<String, ExercisePlateauInsight> analyzeByExerciseId(
    List<WorkoutSession> completedSessions, {
    String? excludeSessionId,
    DateTime? beforeDate,
    double weightIncrementKg = 2.5,
  }) {
    final summary = analyze(
      completedSessions,
      excludeSessionId: excludeSessionId,
      beforeDate: beforeDate,
      weightIncrementKg: weightIncrementKg,
    );
    return {
      for (final insight in summary.plateauedExercises)
        insight.exerciseId: insight,
    };
  }
}

class _ExerciseSessionStats {
  const _ExerciseSessionStats({
    required this.exerciseId,
    required this.exerciseName,
    required this.date,
    required this.maxWeightKg,
    required this.totalReps,
    required this.best1Rm,
    required this.highEffort,
  });

  final String exerciseId;
  final String exerciseName;
  final DateTime date;
  final double maxWeightKg;
  final int totalReps;
  final double best1Rm;
  final bool highEffort;
}
