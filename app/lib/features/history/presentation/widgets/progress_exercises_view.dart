import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/error_widget.dart';
import 'package:personal_fitness_os/core/widgets/liftr_blank_fiche.dart';
import 'package:personal_fitness_os/core/widgets/liftr_eyebrow.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/core/widgets/loading_widget.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/widgets/exercise_movement_preview.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/exercise_history_modal.dart';
import 'package:personal_fitness_os/features/progression/domain/services/plateau_deload_service.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/session_exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';

enum ExerciseProgressStatus { rising, steady, stalled }

class AggregatedExerciseProgress {
  const AggregatedExerciseProgress({
    required this.id,
    required this.name,
    required this.latestWeightKg,
    required this.setsCount,
    required this.repsMin,
    required this.repsMax,
    required this.completionRatio,
    required this.status,
    this.stalledSessions = 0,
    this.remainingReps = 0,
    this.hasRepTarget = true,
    this.completionHistory = const [],
    this.exercise,
  });

  final String id;
  final String name;
  final double latestWeightKg;
  final int setsCount;
  final int repsMin;
  final int repsMax;
  final double completionRatio;
  final ExerciseProgressStatus status;
  final int stalledSessions;
  final int remainingReps;
  final bool hasRepTarget;
  final List<double> completionHistory;
  final Exercise? exercise;
}

List<AggregatedExerciseProgress> aggregateExerciseProgress(
  List<WorkoutSession> sessions,
) {
  final byId =
      <String, List<(WorkoutSession, SessionExercise, List<LoggedSet>)>>{};
  for (final session in sessions) {
    for (final exercise in session.exercises) {
      final sets = exercise.sets.where((set) => set.isWorkingSet).toList();
      if (sets.isEmpty) continue;
      byId.putIfAbsent(exercise.exerciseId, () => []).add((
        session,
        exercise,
        sets,
      ));
    }
  }

  final result = <AggregatedExerciseProgress>[];
  byId.forEach((exerciseId, entries) {
    entries.sort(
      (first, second) => (second.$1.completedAt ?? second.$1.startedAt)
          .compareTo(first.$1.completedAt ?? first.$1.startedAt),
    );
    final latest = entries.first;
    final exercise = latest.$2;
    final latestSets = latest.$3;
    final topWeight = latestSets.fold<double>(
      0,
      (maximum, set) => set.weightKg > maximum ? set.weightKg : maximum,
    );
    final rawTargetReps = exercise.targetSetsCount * exercise.targetRepsMax;
    final hasRepTarget = rawTargetReps > 0;
    final totalReps = latestSets.fold<int>(
      0,
      (sum, set) => sum + set.repsCompleted,
    );
    final ratio = hasRepTarget ? (totalReps / rawTargetReps).clamp(0.0, 1.0) : 1.0;
    final remainingReps =
        hasRepTarget ? math.max(0, rawTargetReps - totalReps) : 0;

    final historyRatios = entries.take(6).toList().reversed.map((entry) {
      final entryTarget = entry.$2.targetSetsCount * entry.$2.targetRepsMax;
      final entryReps = entry.$3.fold<int>(
        0,
        (sum, set) => sum + set.repsCompleted,
      );
      if (entryTarget <= 0) return 1.0;
      return (entryReps / entryTarget).clamp(0.0, 1.0);
    }).toList(growable: false);

    var stalledSessions = 1;
    for (var index = 1; index < entries.length; index++) {
      final previousSets = entries[index].$3;
      final previousWeight = previousSets.fold<double>(
        0,
        (maximum, set) => set.weightKg > maximum ? set.weightKg : maximum,
      );
      final previousReps = previousSets.fold<int>(
        0,
        (sum, set) => sum + set.repsCompleted,
      );
      if (topWeight <= previousWeight && totalReps <= previousReps) {
        stalledSessions++;
      } else {
        break;
      }
    }

    var status = ExerciseProgressStatus.steady;
    if (ratio >= .98) {
      status = ExerciseProgressStatus.rising;
    } else if (entries.length >= 2) {
      final previousSets = entries[1].$3;
      final previousWeight = previousSets.fold<double>(
        0,
        (maximum, set) => set.weightKg > maximum ? set.weightKg : maximum,
      );
      final previousReps = previousSets.fold<int>(
        0,
        (sum, set) => sum + set.repsCompleted,
      );
      if (topWeight > previousWeight || totalReps > previousReps) {
        status = ExerciseProgressStatus.rising;
      } else if (stalledSessions >= 3) {
        status = ExerciseProgressStatus.stalled;
      }
    }

    result.add(
      AggregatedExerciseProgress(
        id: exerciseId,
        name: exercise.exercise?.name ?? 'Exercício',
        exercise: exercise.exercise,
        latestWeightKg: topWeight,
        setsCount: exercise.targetSetsCount,
        repsMin: exercise.targetRepsMin,
        repsMax: exercise.targetRepsMax,
        completionRatio: ratio,
        status: status,
        stalledSessions: stalledSessions,
        remainingReps: remainingReps,
        hasRepTarget: hasRepTarget,
        completionHistory: historyRatios,
      ),
    );
  });
  return List<AggregatedExerciseProgress>.unmodifiable(result);
}

final aggregatedExerciseProgressProvider =
    Provider.autoDispose<AsyncValue<List<AggregatedExerciseProgress>>>(
      (ref) =>
          ref.watch(historyListProvider).whenData(aggregateExerciseProgress),
    );

class ProgressExercisesView extends ConsumerStatefulWidget {
  const ProgressExercisesView({super.key});

  @override
  ConsumerState<ProgressExercisesView> createState() =>
      _ProgressExercisesViewState();
}

class _ProgressExercisesViewState extends ConsumerState<ProgressExercisesView> {
  int _filter = 0;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final itemsAsync = ref.watch(aggregatedExerciseProgressProvider);

    return itemsAsync.when(
      skipLoadingOnRefresh: itemsAsync.hasValue,
      skipError: itemsAsync.hasValue,
      loading: () => const LiftrScreenSkeleton(showHero: false),
      error: (error, stack) => ErrorStateWidget(
        message: userFacingMessage(
          error,
          stackTrace: stack,
          context: 'ProgressExercisesView.build',
        ),
        safetyNote: offlineSafetyNoteFor(error),
        onRetry: () => ref.invalidate(historyListProvider),
      ),
      data: (items) {
        if (items.isEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const LiftrBlankFiche(
                title: 'Sem dados de progressão ainda',
                description:
                    'Complete seu primeiro treino para ver as cargas e repetições aqui.',
              ),
              const SizedBox(height: 16),
              AppButton.primary(
                label: 'Ir para Hoje',
                onPressed: () => context.go('/'),
              ),
            ],
          );
        }

        final rising = items
            .where((item) => item.status == ExerciseProgressStatus.rising)
            .length;
        final stalled = items
            .where((item) => item.status == ExerciseProgressStatus.stalled)
            .length;
        final filtered = switch (_filter) {
          1 =>
            items
                .where((item) => item.status == ExerciseProgressStatus.rising)
                .toList(),
          2 =>
            items
                .where((item) => item.status == ExerciseProgressStatus.stalled)
                .toList(),
          _ => items,
        };

        final sessionsList =
            ref.watch(historyListProvider).asData?.value ?? const [];
        final deloadSummary = PlateauDeloadService.analyze(sessionsList);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (deloadSummary.plateauedExercises.isNotEmpty) ...[
              _PlateauDeloadBannerCard(summary: deloadSummary),
              const SizedBox(height: 14),
            ],
            Text(
              'Cada rampa são as repetições subindo. Cada degrau é a carga subindo.',
              style: context.textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _ProgressFilterChip(
                  label: 'Todos',
                  selected: _filter == 0,
                  onTap: () => setState(() => _filter = 0),
                ),
                _ProgressFilterChip(
                  label: 'Subindo, $rising',
                  selected: _filter == 1,
                  onTap: () => setState(() => _filter = 1),
                ),
                _ProgressFilterChip(
                  label: 'Travado, $stalled',
                  selected: _filter == 2,
                  onTap: () => setState(() => _filter = 2),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Text(
                  _filter == 1
                      ? 'Nenhum exercício com repetições subindo nesta janela.'
                      : 'Nenhum exercício estagnado no momento.',
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              )
            else
              for (var index = 0; index < filtered.length; index++) ...[
                if (index > 0)
                  Divider(height: 1, thickness: 1, color: colors.divider),
                _ProgressExerciseRow(item: filtered[index]),
              ],
          ],
        );
      },
    );
  }
}

class _PlateauDeloadBannerCard extends StatelessWidget {
  const _PlateauDeloadBannerCard({required this.summary});

  final DeloadSummary summary;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(radius.medium),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.trending_flat_rounded,
                size: 18,
                color: colors.danger,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: LiftrEyebrow(
                  summary.shouldSuggestDeloadWeek
                      ? 'Sugestão de deload'
                      : 'Platô detectado',
                  color: colors.danger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            summary.headline,
            style: context.textTheme.titleMedium?.copyWith(
              color: colors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            summary.guidance,
            style: context.textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          AppButton.secondary(
            label: 'Ver plano de deload',
            onPressed: () => _openDeloadPlanSheet(context, summary),
          ),
        ],
      ),
    );
  }

  void _openDeloadPlanSheet(BuildContext context, DeloadSummary summary) {
    showLiftrSheet<void>(
      context: context,
      title: 'Plano de deload',
      subtitle: summary.shouldSuggestDeloadWeek
          ? 'Semana leve recomendada para recuperar performance'
          : 'Ajustes pontuais para sair da estagnação',
      isScrollable: true,
      builder: (ctx) {
        final colors = ctx.appColors;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < summary.plateauedExercises.length; i++) ...[
              if (i > 0) Divider(height: 20, color: colors.divider),
              () {
                final item = summary.plateauedExercises[i];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.exerciseName,
                      style: ctx.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.reason,
                      style: ctx.textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (final tip in item.tips)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '• ${tip.title}: ${tip.subtitle}',
                          style: ctx.textTheme.bodySmall?.copyWith(
                            color: colors.textPrimary,
                            fontFeatures: AppTypography.tabularFeatures,
                          ),
                        ),
                      ),
                  ],
                );
              }(),
            ],
          ],
        );
      },
    );
  }
}

class _ProgressFilterChip extends StatelessWidget {
  const _ProgressFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      label: label,
      selected: selected,
      button: true,
      child: IntrinsicWidth(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 48,
              child: Center(
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? colors.textPrimary : colors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    label,
                    style: context.textTheme.bodyMedium?.copyWith(
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? colors.background : colors.textPrimary,
                      fontFeatures: AppTypography.tabularFeatures,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressExerciseRow extends StatelessWidget {
  const _ProgressExerciseRow({required this.item});

  final AggregatedExerciseProgress item;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final weight = item.latestWeightKg == item.latestWeightKg.roundToDouble()
        ? item.latestWeightKg.toInt().toString()
        : item.latestWeightKg.toStringAsFixed(1).replaceAll('.', ',');
    final detail = '${item.setsCount} × ${item.repsMin}–${item.repsMax}';
    final remaining = item.remainingReps;
    final String status;
    if (item.status == ExerciseProgressStatus.stalled) {
      status = 'travada há ${item.stalledSessions} treinos';
    } else if (!item.hasRepTarget) {
      status = 'ritmo mantido';
    } else if (remaining == 0 || item.completionRatio >= .98) {
      status = 'no topo, sobe no próximo';
    } else if (remaining == 1) {
      status = 'falta 1 repetição';
    } else {
      status = 'faltam $remaining repetições';
    }

    return Semantics(
      button: true,
      label: '${item.name}, $weight kg, $detail, $status',
      child: InkWell(
        onTap: () => ExerciseHistoryModal.show(
          context,
          exerciseId: item.id,
          exerciseName: item.name,
          exercise: item.exercise,
          isCustom: item.exercise?.isCustom ?? false,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 15.5),
          child: Row(
            children: [
              ExerciseMovementPreview(
                exerciseName: item.name,
                exercise: item.exercise,
                size: 48,
                animate: false,
                excludeSemantics: true,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$weight kg',
                            style: TextStyle(
                              color: colors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          TextSpan(
                            text: '  $detail',
                            style: TextStyle(color: colors.textSecondary),
                          ),
                        ],
                      ),
                      style: context.textTheme.bodyMedium?.copyWith(
                        fontFeatures: AppTypography.tabularFeatures,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      status,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: item.status == ExerciseProgressStatus.stalled
                            ? colors.textPrimary
                            : colors.textSecondary,
                        fontWeight:
                            item.status == ExerciseProgressStatus.stalled
                            ? FontWeight.w600
                            : FontWeight.w400,
                        fontFeatures: AppTypography.tabularFeatures,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 96,
                height: 40,
                child: CustomPaint(
                  painter: _RampPainter(
                    ink: colors.primary,
                    line: colors.divider,
                    points: item.completionHistory,
                    isStalled: item.status == ExerciseProgressStatus.stalled,
                    atCeiling: remaining == 0 || item.completionRatio >= .98,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RampPainter extends CustomPainter {
  const _RampPainter({
    required this.ink,
    required this.line,
    required this.points,
    required this.isStalled,
    required this.atCeiling,
  });

  final Color ink;
  final Color line;
  final List<double> points;
  final bool isStalled;
  final bool atCeiling;

  @override
  void paint(Canvas canvas, Size size) {
    final basePaint = Paint()
      ..color = line
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    // Horizontal ceiling baseline
    canvas.drawLine(
      const Offset(4, 8),
      Offset(size.width - 8, 8),
      basePaint,
    );

    if (isStalled) {
      const y = 22.0;
      for (var x = 4.0; x <= size.width - 14; x += 7) {
        canvas.drawCircle(Offset(x, y), 1.2, Paint()..color = ink);
      }
      canvas.drawCircle(Offset(size.width - 12, y), 3.5, Paint()..color = ink);
      return;
    }

    final series = points.isEmpty ? const [0.5] : points;
    const minX = 4.0;
    final maxX = size.width - 12;
    const minY = 8.0;
    const maxY = 34.0;

    final offsets = <Offset>[];
    if (series.length == 1) {
      final y = maxY - series.first.clamp(0.0, 1.0) * (maxY - minY);
      offsets.add(Offset(minX, y));
      offsets.add(Offset(maxX, y));
    } else {
      for (var i = 0; i < series.length; i++) {
        final x = minX + (maxX - minX) * (i / (series.length - 1));
        final y = maxY - series[i].clamp(0.0, 1.0) * (maxY - minY);
        offsets.add(Offset(x, y));
      }
    }

    final path = Path()..moveTo(offsets.first.dx, offsets.first.dy);
    for (final pt in offsets.skip(1)) {
      path.lineTo(pt.dx, pt.dy);
    }

    final inkPaint = Paint()
      ..color = ink
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, inkPaint);

    final last = offsets.last;
    canvas.drawCircle(last, atCeiling ? 4.0 : 3.5, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(covariant _RampPainter oldDelegate) =>
      oldDelegate.ink != ink ||
      oldDelegate.line != line ||
      oldDelegate.points != points ||
      oldDelegate.isStalled != isStalled ||
      oldDelegate.atCeiling != atCeiling;
}
