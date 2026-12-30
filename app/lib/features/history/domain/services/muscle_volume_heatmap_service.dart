import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';

/// Canonical muscle regions rendered on the Front & Back anatomical heatmap.
enum AnatomicalMuscle {
  chest(
    label: 'Peitoral',
    isFront: true,
    isBack: false,
    isPush: true,
    isPull: false,
    isUpper: true,
    mevSets: 10,
    mrvSets: 20,
  ),
  shoulders(
    label: 'Ombros',
    isFront: true,
    isBack: true,
    isPush: true,
    isPull: false,
    isUpper: true,
    mevSets: 8,
    mrvSets: 18,
  ),
  biceps(
    label: 'Bíceps',
    isFront: true,
    isBack: false,
    isPush: false,
    isPull: true,
    isUpper: true,
    mevSets: 6,
    mrvSets: 16,
  ),
  triceps(
    label: 'Tríceps',
    isFront: false,
    isBack: true,
    isPush: true,
    isPull: false,
    isUpper: true,
    mevSets: 6,
    mrvSets: 16,
  ),
  forearms(
    label: 'Antebraços',
    isFront: true,
    isBack: true,
    isPush: false,
    isPull: true,
    isUpper: true,
    mevSets: 4,
    mrvSets: 12,
  ),
  abs(
    label: 'Abdômen / Core',
    isFront: true,
    isBack: false,
    isPush: false,
    isPull: false,
    isUpper: true,
    mevSets: 6,
    mrvSets: 16,
  ),
  traps(
    label: 'Trapézio',
    isFront: false,
    isBack: true,
    isPush: false,
    isPull: true,
    isUpper: true,
    mevSets: 4,
    mrvSets: 14,
  ),
  lats(
    label: 'Costas / Dorsal',
    isFront: false,
    isBack: true,
    isPush: false,
    isPull: true,
    isUpper: true,
    mevSets: 10,
    mrvSets: 20,
  ),
  lowerBack(
    label: 'Lombar',
    isFront: false,
    isBack: true,
    isPush: false,
    isPull: true,
    isUpper: true,
    mevSets: 4,
    mrvSets: 12,
  ),
  quads(
    label: 'Quadríceps',
    isFront: true,
    isBack: false,
    isPush: false,
    isPull: false,
    isUpper: false,
    mevSets: 10,
    mrvSets: 20,
  ),
  hamstrings(
    label: 'Posterior de coxa',
    isFront: false,
    isBack: true,
    isPush: false,
    isPull: false,
    isUpper: false,
    mevSets: 8,
    mrvSets: 16,
  ),
  glutes(
    label: 'Glúteos',
    isFront: false,
    isBack: true,
    isPush: false,
    isPull: false,
    isUpper: false,
    mevSets: 6,
    mrvSets: 16,
  ),
  calves(
    label: 'Panturrilhas',
    isFront: true,
    isBack: true,
    isPush: false,
    isPull: false,
    isUpper: false,
    mevSets: 6,
    mrvSets: 16,
  );

  const AnatomicalMuscle({
    required this.label,
    required this.isFront,
    required this.isBack,
    required this.isPush,
    required this.isPull,
    required this.isUpper,
    required this.mevSets,
    required this.mrvSets,
  });

  final String label;
  final bool isFront;
  final bool isBack;
  final bool isPush;
  final bool isPull;
  final bool isUpper;
  final int mevSets;
  final int mrvSets;
}

/// Time window used for computing muscle volume & heatmap intensity.
enum HeatmapPeriod {
  day('Dia'),
  week('Semana'),
  month('Mês');

  const HeatmapPeriod(this.label);
  final String label;
}

/// Volume adequacy zone compared against weekly MEV–MRV hypertrophy range.
enum MuscleVolumeZone {
  none('Sem volume'),
  below('Abaixo da faixa'),
  optimal('Ideal (MEV–MRV)'),
  high('Volume alto');

  const MuscleVolumeZone(this.label);
  final String label;
}

@immutable
class MuscleExerciseContribution {
  const MuscleExerciseContribution({
    required this.exerciseId,
    required this.exerciseName,
    required this.effectiveSets,
    required this.isPrimary,
  });

  final String exerciseId;
  final String exerciseName;
  final double effectiveSets;
  final bool isPrimary;
}

@immutable
class MuscleHeatmapEntry {
  const MuscleHeatmapEntry({
    required this.muscle,
    required this.effectiveSets,
    required this.intensity,
    required this.zone,
    required this.contributions,
  });

  final AnatomicalMuscle muscle;
  final double effectiveSets;
  final double intensity;
  final MuscleVolumeZone zone;
  final List<MuscleExerciseContribution> contributions;

  int get mevSets => muscle.mevSets;
  int get mrvSets => muscle.mrvSets;
}

@immutable
class MuscleHeatmapReport {
  const MuscleHeatmapReport({
    required this.period,
    required this.sessionsCount,
    required this.totalEffectiveSets,
    required this.entriesByMuscle,
    required this.pushSets,
    required this.pullSets,
    required this.upperSets,
    required this.lowerSets,
  });

  final HeatmapPeriod period;
  final int sessionsCount;
  final double totalEffectiveSets;
  final Map<AnatomicalMuscle, MuscleHeatmapEntry> entriesByMuscle;
  final double pushSets;
  final double pullSets;
  final double upperSets;
  final double lowerSets;

  List<MuscleHeatmapEntry> get trainedEntries => entriesByMuscle.values
      .where((e) => e.effectiveSets > 0)
      .toList()
    ..sort((a, b) => b.effectiveSets.compareTo(a.effectiveSets));

  double get pushShare {
    final total = pushSets + pullSets;
    return total > 0 ? pushSets / total : 0.5;
  }

  double get upperShare {
    final total = upperSets + lowerSets;
    return total > 0 ? upperSets / total : 0.5;
  }
}

/// Pure domain service aggregating completed working sets (`1.0×` primary,
/// `0.5×` secondary) into anatomical muscle volume & intensity reports.
class MuscleVolumeHeatmapService {
  const MuscleVolumeHeatmapService._();

  static String _normalize(String input) {
    final lower = input.toLowerCase().trim();
    const accents = <String, String>{
      'á': 'a',
      'à': 'a',
      'â': 'a',
      'ã': 'a',
      'ä': 'a',
      'é': 'e',
      'è': 'e',
      'ê': 'e',
      'í': 'i',
      'ì': 'i',
      'î': 'i',
      'ó': 'o',
      'ò': 'o',
      'ô': 'o',
      'õ': 'o',
      'ú': 'u',
      'ù': 'u',
      'û': 'u',
      'ç': 'c',
    };
    final buf = StringBuffer();
    for (var i = 0; i < lower.length; i++) {
      final ch = lower[i];
      buf.write(accents[ch] ?? ch);
    }
    return buf
        .toString()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Resolves a raw PT-BR/English muscle group string into an
  /// [AnatomicalMuscle], using [exerciseName] to disambiguate generic groups
  /// like `'legs'`/`'pernas'` or `'arms'`/`'bracos'`.
  static AnatomicalMuscle? resolveMuscle(
    String rawGroup, {
    String? exerciseName,
  }) {
    final norm = _normalize(rawGroup);
    final name = _normalize(exerciseName ?? '');
    if (norm.isEmpty || norm == 'cardio') return null;

    if (norm.contains('chest') ||
        norm.contains('peit') ||
        norm.contains('pec')) {
      return AnatomicalMuscle.chest;
    }
    if (norm.contains('bicep')) return AnatomicalMuscle.biceps;
    if (norm.contains('tricep')) return AnatomicalMuscle.triceps;
    if (norm.contains('forearm') || norm.contains('antebrac')) {
      return AnatomicalMuscle.forearms;
    }
    if (norm.contains('shoulder') ||
        norm.contains('ombro') ||
        norm.contains('delt')) {
      return AnatomicalMuscle.shoulders;
    }
    if (norm.contains('trap')) return AnatomicalMuscle.traps;
    if (norm.contains('lower back') || norm.contains('lombar')) {
      return AnatomicalMuscle.lowerBack;
    }
    if (norm.contains('lat') ||
        norm.contains('dorsal') ||
        norm.contains('back') ||
        norm.contains('costa')) {
      return AnatomicalMuscle.lats;
    }
    if (norm.contains('core') ||
        norm.contains('abs') ||
        norm.contains('abdom') ||
        norm.contains('obliq')) {
      return AnatomicalMuscle.abs;
    }
    if (norm.contains('quad')) return AnatomicalMuscle.quads;
    if (norm.contains('hamstring') ||
        norm.contains('posterior') ||
        norm.contains('isquio') ||
        norm.contains('stiff')) {
      return AnatomicalMuscle.hamstrings;
    }
    if (norm.contains('glute') || norm.contains('gluteo')) {
      return AnatomicalMuscle.glutes;
    }
    if (norm.contains('calv') ||
        norm.contains('calf') ||
        norm.contains('panturr')) {
      return AnatomicalMuscle.calves;
    }
    if (norm.contains('leg') || norm.contains('perna')) {
      if (name.contains('panturr') || name.contains('calf')) {
        return AnatomicalMuscle.calves;
      }
      if (name.contains('stiff') ||
          name.contains('mesa flexora') ||
          name.contains('cadeira flexora') ||
          name.contains('flexora') ||
          name.contains('posterior')) {
        return AnatomicalMuscle.hamstrings;
      }
      if (name.contains('elevacao pelvica') ||
          name.contains('hip thrust') ||
          name.contains('gluteo')) {
        return AnatomicalMuscle.glutes;
      }
      return AnatomicalMuscle.quads;
    }
    if (norm.contains('arm') || norm.contains('brac')) {
      if (name.contains('tricep') ||
          name.contains('testa') ||
          name.contains('frances') ||
          name.contains('pulley') ||
          name.contains('corda')) {
        return AnatomicalMuscle.triceps;
      }
      if (name.contains('antebrac') || name.contains('punho')) {
        return AnatomicalMuscle.forearms;
      }
      return AnatomicalMuscle.biceps;
    }
    return null;
  }

  /// Computes a [MuscleHeatmapReport] for the chosen [period].
  ///
  /// - `day`: uses [singleSession] (or the latest completed session in [sessions]).
  /// - `week`: aggregates completed sessions in the last 7 days.
  /// - `month`: aggregates completed sessions in the last 30 days.
  static MuscleHeatmapReport computeForPeriod({
    required List<WorkoutSession> sessions,
    required HeatmapPeriod period,
    DateTime? referenceNow,
    WorkoutSession? singleSession,
  }) {
    final now = referenceNow ?? DateTime.now();
    final List<WorkoutSession> selected;

    switch (period) {
      case HeatmapPeriod.day:
        if (singleSession != null) {
          selected = [singleSession];
        } else {
          final completed = sessions.where((s) => s.isCompleted).toList()
            ..sort(
              (a, b) => (b.completedAt ?? b.startedAt)
                  .compareTo(a.completedAt ?? a.startedAt),
            );
          selected = completed.isEmpty ? const [] : [completed.first];
        }
        break;
      case HeatmapPeriod.week:
        final cutoff = now.subtract(const Duration(days: 7));
        selected = sessions.where((s) {
          if (!s.isCompleted) return false;
          final date = s.completedAt ?? s.startedAt;
          return !date.isBefore(cutoff) &&
              !date.isAfter(now.add(const Duration(hours: 2)));
        }).toList();
        break;
      case HeatmapPeriod.month:
        final cutoff = now.subtract(const Duration(days: 30));
        selected = sessions.where((s) {
          if (!s.isCompleted) return false;
          final date = s.completedAt ?? s.startedAt;
          return !date.isBefore(cutoff) &&
              !date.isAfter(now.add(const Duration(hours: 2)));
        }).toList();
        break;
    }

    return computeForSessions(sessions: selected, period: period);
  }

  /// Computes a [MuscleHeatmapReport] directly over an already-filtered list of
  /// [sessions] (used by `LiftrRecapService` for full year/month aggregates).
  static MuscleHeatmapReport computeForSessions({
    required List<WorkoutSession> sessions,
    required HeatmapPeriod period,
  }) {
    final selected = sessions;
    final setsByMuscle = <AnatomicalMuscle, double>{
      for (final m in AnatomicalMuscle.values) m: 0.0,
    };
    final contribsByMuscle =
        <AnatomicalMuscle, Map<String, ({String name, double sets, bool primary})>>{
      for (final m in AnatomicalMuscle.values) m: {},
    };

    var totalEffectiveSets = 0.0;
    var pushSets = 0.0;
    var pullSets = 0.0;
    var upperSets = 0.0;
    var lowerSets = 0.0;

    void addContribution(
      AnatomicalMuscle muscle,
      String exerciseId,
      String exerciseName,
      double delta,
      bool isPrimary,
    ) {
      setsByMuscle[muscle] = (setsByMuscle[muscle] ?? 0.0) + delta;
      final map = contribsByMuscle[muscle]!;
      final prev = map[exerciseId];
      map[exerciseId] = (
        name: exerciseName,
        sets: (prev?.sets ?? 0.0) + delta,
        primary: (prev?.primary ?? false) || isPrimary,
      );
      if (muscle.isPush) pushSets += delta;
      if (muscle.isPull) pullSets += delta;
      if (muscle.isUpper) {
        upperSets += delta;
      } else {
        lowerSets += delta;
      }
    }

    for (final session in selected) {
      for (final se in session.exercises) {
        if (se.isCardio) continue;
        final workingCount = se.completedWorkingSetsCount;
        if (workingCount <= 0) continue;

        final exName = se.exercise?.name ?? 'Exercício';
        final primary = resolveMuscle(
          se.exercise?.primaryMuscleGroup ?? '',
          exerciseName: exName,
        );
        if (primary != null) {
          addContribution(primary, se.exerciseId, exName, workingCount * 1.0, true);
          totalEffectiveSets += workingCount;
        }

        final seenSecondary = <AnatomicalMuscle>{};
        for (final rawSec in se.exercise?.secondaryMuscles ?? const <String>[]) {
          final sec = resolveMuscle(rawSec, exerciseName: exName);
          if (sec == null || sec == primary || !seenSecondary.add(sec)) {
            continue;
          }
          addContribution(sec, se.exerciseId, exName, workingCount * 0.5, false);
        }
      }
    }

    final entries = <AnatomicalMuscle, MuscleHeatmapEntry>{};
    for (final muscle in AnatomicalMuscle.values) {
      final sets = setsByMuscle[muscle] ?? 0.0;
      final double scaleMax = switch (period) {
        HeatmapPeriod.day => 6.0,
        HeatmapPeriod.week => muscle.mrvSets.toDouble(),
        HeatmapPeriod.month => muscle.mrvSets * 4.0,
      };
      final intensity =
          sets <= 0 ? 0.0 : (sets / math.max(1.0, scaleMax)).clamp(0.18, 1.0);

      final MuscleVolumeZone zone;
      if (sets <= 0) {
        zone = MuscleVolumeZone.none;
      } else if (period == HeatmapPeriod.week) {
        if (sets < muscle.mevSets) {
          zone = MuscleVolumeZone.below;
        } else if (sets <= muscle.mrvSets) {
          zone = MuscleVolumeZone.optimal;
        } else {
          zone = MuscleVolumeZone.high;
        }
      } else {
        zone = intensity >= 0.7
            ? MuscleVolumeZone.high
            : MuscleVolumeZone.optimal;
      }

      final contribs = contribsByMuscle[muscle]!.entries
          .map(
            (e) => MuscleExerciseContribution(
              exerciseId: e.key,
              exerciseName: e.value.name,
              effectiveSets: e.value.sets,
              isPrimary: e.value.primary,
            ),
          )
          .toList()
        ..sort((a, b) => b.effectiveSets.compareTo(a.effectiveSets));

      entries[muscle] = MuscleHeatmapEntry(
        muscle: muscle,
        effectiveSets: sets,
        intensity: intensity,
        zone: zone,
        contributions: contribs,
      );
    }

    return MuscleHeatmapReport(
      period: period,
      sessionsCount: selected.length,
      totalEffectiveSets: totalEffectiveSets,
      entriesByMuscle: entries,
      pushSets: pushSets,
      pullSets: pullSets,
      upperSets: upperSets,
      lowerSets: lowerSets,
    );
  }

  /// Formats effective weighted sets cleanly in PT-BR (e.g. `10` or `7,5`).
  static String formatSets(double value) {
    if ((value - value.roundToDouble()).abs() < 0.01) {
      return value.round().toString();
    }
    return value.toStringAsFixed(1).replaceAll('.', ',');
  }
}
