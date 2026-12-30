import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:personal_fitness_os/core/extensions/date_extensions.dart';
import 'package:personal_fitness_os/features/history/domain/services/muscle_volume_heatmap_service.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/domain/services/personal_record_service.dart';

enum RecapPeriod {
  annual('Anual'),
  monthly('Mensal');

  const RecapPeriod(this.label);
  final String label;
}

@immutable
class RecapEvolutionHighlight {
  const RecapEvolutionHighlight({
    required this.exerciseId,
    required this.exerciseName,
    required this.startWeightKg,
    required this.bestWeightKg,
    required this.weightDeltaKg,
    required this.bestEstimated1Rm,
    required this.isSingleSessionFallback,
  });

  final String exerciseId;
  final String exerciseName;
  final double startWeightKg;
  final double bestWeightKg;
  final double weightDeltaKg;
  final double bestEstimated1Rm;
  final bool isSingleSessionFallback;
}

@immutable
class LiftrRecapData {
  const LiftrRecapData({
    required this.period,
    required this.year,
    this.month,
    required this.periodLabel,
    required this.totalWorkouts,
    required this.totalMinutes,
    required this.totalHours,
    required this.longestStreakWeeks,
    required this.longestStreakDays,
    required this.activeWeeksCount,
    required this.totalVolumeKg,
    required this.tonnageAnalogy,
    required this.muscleReport,
    this.topMuscle,
    required this.topMuscleSets,
    this.signatureExerciseName,
    required this.signatureExerciseSets,
    required this.topEvolutions,
  });

  final RecapPeriod period;
  final int year;
  final int? month;
  final String periodLabel;
  final int totalWorkouts;
  final int totalMinutes;
  final double totalHours;
  final int longestStreakWeeks;
  final int longestStreakDays;
  final int activeWeeksCount;
  final double totalVolumeKg;
  final String tonnageAnalogy;
  final MuscleHeatmapReport muscleReport;
  final AnatomicalMuscle? topMuscle;
  final double topMuscleSets;
  final String? signatureExerciseName;
  final int signatureExerciseSets;
  final List<RecapEvolutionHighlight> topEvolutions;

  bool get isEmpty => totalWorkouts == 0;

  String get streakLabel {
    if (longestStreakWeeks >= 2) {
      return '$longestStreakWeeks semanas seguidas';
    }
    if (longestStreakDays == 1) return '1 dia';
    return '$longestStreakDays dias seguidos';
  }
}

/// Pure domain service aggregating completed workouts into annual or monthly
/// LIFTR Recap data (Stories 9:16).
class LiftrRecapService {
  const LiftrRecapService._();

  static String formatTonnageAnalogy(double volumeKg) {
    if (volumeKg <= 0) return 'Comece seu primeiro treino para somar carga.';
    if (volumeKg < 2500) {
      final motos = math.max(1, (volumeKg / 180.0).round());
      return 'Equivalente a ~$motos ${motos == 1 ? 'moto' : 'motos'} levantada${motos == 1 ? '' : 's'}.';
    }
    if (volumeKg < 40000) {
      final carros = math.max(1, (volumeKg / 1200.0).round());
      return 'Equivalente a ~$carros ${carros == 1 ? 'carro popular' : 'carros populares'}.';
    }
    if (volumeKg < 150000) {
      final elefantes = math.max(1, (volumeKg / 5000.0).round());
      return 'Equivalente a ~$elefantes ${elefantes == 1 ? 'elefante' : 'elefantes'}.';
    }
    final avioes = (volumeKg / 75000.0).toStringAsFixed(1).replaceAll('.', ',');
    return 'Equivalente a ~$avioes aviões comerciais.';
  }

  static LiftrRecapData build({
    required List<WorkoutSession> sessions,
    required RecapPeriod period,
    required int year,
    int? month,
    Set<String> perSideExerciseIds = const {},
  }) {
    final targetMonth = month ?? DateTime.now().month;
    final filtered = sessions.where((s) {
      if (!s.isCompleted) return false;
      final d = s.completedAt ?? s.startedAt;
      if (d.year != year) return false;
      if (period == RecapPeriod.monthly && d.month != targetMonth) return false;
      return true;
    }).toList()
      ..sort(
        (a, b) => (a.completedAt ?? a.startedAt)
            .compareTo(b.completedAt ?? b.startedAt),
      );

    final rawMonthLabel = period == RecapPeriod.monthly
        ? ptBrDateFormat('MMMM').format(DateTime(year, targetMonth))
        : '';
    final periodLabel = period == RecapPeriod.annual
        ? '$year'
        : '${rawMonthLabel.isEmpty ? '' : rawMonthLabel[0].toUpperCase() + rawMonthLabel.substring(1)} $year';

    final totalMinutes = filtered.fold<int>(
      0,
      (sum, s) => sum + math.max(1, s.durationSeconds ~/ 60),
    );
    final totalHours = totalMinutes / 60.0;
    final totalVolumeKg = filtered.fold<double>(
      0.0,
      (sum, s) => sum + s.totalVolumeKgWithUnilateral(perSideExerciseIds),
    );

    // Distinct training days & consecutive weeks streak
    final trainingDays = filtered
        .map((s) {
          final d = s.completedAt ?? s.startedAt;
          return DateTime(d.year, d.month, d.day);
        })
        .toSet()
        .toList()
      ..sort();

    var longestDays = trainingDays.isEmpty ? 0 : 1;
    var currentDays = longestDays;
    for (var i = 1; i < trainingDays.length; i++) {
      final gap = trainingDays[i].difference(trainingDays[i - 1]).inDays;
      if (gap == 1) {
        currentDays++;
        if (currentDays > longestDays) longestDays = currentDays;
      } else {
        currentDays = 1;
      }
    }

    final weekStarts = trainingDays
        .map((d) => d.subtract(Duration(days: d.weekday - 1)))
        .toSet()
        .toList()
      ..sort();
    var longestWeeks = weekStarts.isEmpty ? 0 : 1;
    var currentWeeks = longestWeeks;
    for (var i = 1; i < weekStarts.length; i++) {
      final gap = weekStarts[i].difference(weekStarts[i - 1]).inDays;
      if (gap == 7) {
        currentWeeks++;
        if (currentWeeks > longestWeeks) longestWeeks = currentWeeks;
      } else {
        currentWeeks = 1;
      }
    }

    // Full-period muscle heatmap report
    final muscleReport = MuscleVolumeHeatmapService.computeForSessions(
      sessions: filtered,
      period: period == RecapPeriod.annual
          ? HeatmapPeriod.month
          : HeatmapPeriod.month,
    );
    final trainedSorted = muscleReport.trainedEntries;
    final topMuscleEntry = trainedSorted.firstOrNull;

    // Signature exercise & top 3 evolutions
    final setsByEx = <String, ({String name, int sets})>{};
    final historyByEx =
        <String, List<({String name, double weight, double oneRm, DateTime date})>>{};

    for (final session in filtered) {
      final date = session.completedAt ?? session.startedAt;
      for (final se in session.exercises) {
        if (se.isCardio) continue;
        final exName = se.exercise?.name ?? 'Exercício';
        final working = se.sets.where((s) => s.isWorkingSet).toList();
        if (working.isEmpty) continue;

        final prevCount = setsByEx[se.exerciseId]?.sets ?? 0;
        setsByEx[se.exerciseId] = (
          name: exName,
          sets: prevCount + working.length,
        );

        final strengthSets = working.where((s) => s.weightKg > 0 && s.repsCompleted > 0);
        if (strengthSets.isEmpty) continue;
        final maxW = strengthSets.fold<double>(
          0.0,
          (m, s) => s.weightKg > m ? s.weightKg : m,
        );
        final best1Rm = strengthSets.fold<double>(
          0.0,
          (m, s) => math.max(
            m,
            PersonalRecordService.estimate1Rm(s.weightKg, s.repsCompleted),
          ),
        );
        historyByEx.putIfAbsent(se.exerciseId, () => []).add((
          name: exName,
          weight: maxW,
          oneRm: best1Rm,
          date: date,
        ));
      }
    }

    final signatureEntry = setsByEx.values.isEmpty
        ? null
        : (setsByEx.values.toList()..sort((a, b) => b.sets.compareTo(a.sets)))
            .first;

    final evolutions = <RecapEvolutionHighlight>[];
    for (final entry in historyByEx.entries) {
      final list = entry.value..sort((a, b) => a.date.compareTo(b.date));
      final startW = list.first.weight;
      final bestW = list.fold<double>(0.0, (m, x) => math.max(m, x.weight));
      final best1Rm = list.fold<double>(0.0, (m, x) => math.max(m, x.oneRm));
      evolutions.add(
        RecapEvolutionHighlight(
          exerciseId: entry.key,
          exerciseName: list.last.name,
          startWeightKg: startW,
          bestWeightKg: bestW,
          weightDeltaKg: bestW - startW,
          bestEstimated1Rm: best1Rm,
          isSingleSessionFallback: list.length < 2,
        ),
      );
    }

    evolutions.sort((a, b) {
      final deltaCmp = b.weightDeltaKg.compareTo(a.weightDeltaKg);
      if (deltaCmp != 0) return deltaCmp;
      return b.bestEstimated1Rm.compareTo(a.bestEstimated1Rm);
    });

    return LiftrRecapData(
      period: period,
      year: year,
      month: period == RecapPeriod.monthly ? targetMonth : null,
      periodLabel: periodLabel,
      totalWorkouts: filtered.length,
      totalMinutes: totalMinutes,
      totalHours: totalHours,
      longestStreakWeeks: longestWeeks,
      longestStreakDays: longestDays,
      activeWeeksCount: weekStarts.length,
      totalVolumeKg: totalVolumeKg,
      tonnageAnalogy: formatTonnageAnalogy(totalVolumeKg),
      muscleReport: muscleReport,
      topMuscle: topMuscleEntry?.muscle,
      topMuscleSets: topMuscleEntry?.effectiveSets ?? 0.0,
      signatureExerciseName: signatureEntry?.name,
      signatureExerciseSets: signatureEntry?.sets ?? 0,
      topEvolutions: evolutions.take(3).toList(),
    );
  }
}
