import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/extensions/date_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/widgets/error_widget.dart';
import 'package:personal_fitness_os/core/widgets/liftr_blank_fiche.dart';
import 'package:personal_fitness_os/core/widgets/liftr_eyebrow.dart';
import 'package:personal_fitness_os/core/widgets/liftr_progress_bar.dart';
import 'package:personal_fitness_os/core/widgets/loading_widget.dart';
import 'package:personal_fitness_os/features/history/domain/services/muscle_volume_heatmap_service.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/anatomical_body_heatmap.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';

/// Body & Muscle Volume tab inside `Progresso` (`HistoryScreen`).
/// Displays Front/Back vector anatomy heatmap with `Dia`, `Semana` (MEV–MRV),
/// and `Mês` (balance) filters and tap-to-inspect exercise breakdowns.
class ProgressBodyView extends ConsumerStatefulWidget {
  const ProgressBodyView({super.key});

  @override
  ConsumerState<ProgressBodyView> createState() => _ProgressBodyViewState();
}

class _ProgressBodyViewState extends ConsumerState<ProgressBodyView> {
  HeatmapPeriod _period = HeatmapPeriod.week;
  AnatomicalMuscle? _selectedMuscle;
  String? _selectedDaySessionId;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final historyAsync = ref.watch(historyListProvider);

    return historyAsync.when(
      loading: () => const LiftrScreenSkeleton(showHero: false),
      error: (err, st) => ErrorStateWidget(
        message: userFacingMessage(
          err,
          stackTrace: st,
          context: 'ProgressBodyView.build',
        ),
        safetyNote: offlineSafetyNoteFor(err),
        onRetry: () => ref.invalidate(historyListProvider),
      ),
      data: (sessions) {
        final completed = sessions.where((s) => s.isCompleted).toList()
          ..sort(
            (a, b) => (b.completedAt ?? b.startedAt)
                .compareTo(a.completedAt ?? a.startedAt),
          );

        if (completed.isEmpty) {
          return const LiftrBlankFiche(
            title: 'Sem volume registrado',
            description:
                'Conclua seu primeiro treino para ver o mapa muscular e o volume por região.',
          );
        }

        final selectedSession = _period == HeatmapPeriod.day
            ? (completed
                    .where((s) => s.id == _selectedDaySessionId)
                    .firstOrNull ??
                completed.first)
            : null;

        final report = MuscleVolumeHeatmapService.computeForPeriod(
          sessions: completed,
          period: _period,
          singleSession: selectedSession,
        );

        final activeMuscle = _selectedMuscle ??
            (report.trainedEntries.isNotEmpty
                ? report.trainedEntries.first.muscle
                : null);
        final activeEntry =
            activeMuscle != null ? report.entriesByMuscle[activeMuscle] : null;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Period filter chips (Dia / Semana / Mês)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final p in HeatmapPeriod.values)
                  _PeriodChip(
                    label: p.label,
                    selected: _period == p,
                    onTap: () {
                      if (_period == p) return;
                      HapticFeedback.selectionClick();
                      setState(() {
                        _period = p;
                        _selectedMuscle = null;
                      });
                    },
                  ),
              ],
            ),
            if (_period == HeatmapPeriod.day && completed.length > 1) ...[
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final s in completed.take(7)) ...[
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _SessionChip(
                          session: s,
                          selected: s.id == selectedSession?.id,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _selectedDaySessionId = s.id;
                              _selectedMuscle = null;
                            });
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(context.appRadius.medium),
                border: Border.all(color: colors.borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: LiftrEyebrow(
                          _period == HeatmapPeriod.day
                              ? 'Impacto do treino'
                              : _period == HeatmapPeriod.week
                                  ? 'Últimos 7 dias'
                                  : 'Últimos 30 dias',
                        ),
                      ),
                      Text(
                        '${MuscleVolumeHeatmapService.formatSets(report.totalEffectiveSets)} séries válidas',
                        style: context.textTheme.labelSmall?.copyWith(
                          color: colors.textSecondary,
                          fontWeight: FontWeight.w600,
                          fontFeatures: AppTypography.tabularFeatures,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  AnatomicalBodyHeatmap(
                    report: report,
                    selectedMuscle: activeMuscle,
                    onSelectMuscle: (m) => setState(() => _selectedMuscle = m),
                  ),
                ],
              ),
            ),
            if (activeEntry != null && activeEntry.effectiveSets > 0) ...[
              const SizedBox(height: 12),
              _MuscleDetailCard(entry: activeEntry, period: _period),
            ],
            if (_period == HeatmapPeriod.week) ...[
              const SizedBox(height: 16),
              _WeeklyMevMrvSection(report: report),
            ] else if (_period == HeatmapPeriod.month) ...[
              const SizedBox(height: 16),
              _MonthlyBalanceSection(report: report),
            ],
          ],
        );
      },
    );
  }
}

class _PeriodChip extends StatelessWidget {
  const _PeriodChip({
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
    final radius = context.appRadius;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Período: $label',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(
              widthFactor: 1,
              child: Ink(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: selected ? colors.textPrimary : colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(radius.full),
                  border: Border.all(
                    color: selected ? colors.textPrimary : colors.borderSubtle,
                  ),
                ),
                child: Text(
                  label,
                  style: context.textTheme.labelMedium?.copyWith(
                    color: selected ? colors.background : colors.textPrimary,
                    fontWeight: FontWeight.w700,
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

class _SessionChip extends StatelessWidget {
  const _SessionChip({
    required this.session,
    required this.selected,
    required this.onTap,
  });

  final WorkoutSession session;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final d = session.completedAt ?? session.startedAt;
    final dateLabel = ptBrDateFormat('d MMM').format(d);

    return Semantics(
      button: true,
      selected: selected,
      label: '${session.workoutName}, $dateLabel',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius.small),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Ink(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: selected
                    ? colors.primary.withValues(alpha: 0.14)
                    : colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(radius.small),
                border: Border.all(
                  color: selected ? colors.primary : colors.borderSubtle,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    session.workoutName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.labelSmall?.copyWith(
                      color: selected ? colors.primary : colors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    dateLabel,
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.textSecondary,
                      fontSize: 11,
                      fontFeatures: AppTypography.tabularFeatures,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MuscleDetailCard extends StatelessWidget {
  const _MuscleDetailCard({
    required this.entry,
    required this.period,
  });

  final MuscleHeatmapEntry entry;
  final HeatmapPeriod period;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final setsLabel = MuscleVolumeHeatmapService.formatSets(entry.effectiveSets);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(context.appRadius.medium),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  entry.muscle.label,
                  style: context.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                period == HeatmapPeriod.week
                    ? '$setsLabel / ${entry.mevSets}–${entry.mrvSets}'
                    : '$setsLabel séries',
                style: context.textTheme.labelMedium?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w700,
                  fontFeatures: AppTypography.tabularFeatures,
                ),
              ),
            ],
          ),
          if (period == HeatmapPeriod.week) ...[
            const SizedBox(height: 2),
            Text(
              entry.zone.label,
              style: context.textTheme.labelSmall?.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 8),
          for (var i = 0; i < entry.contributions.length; i++) ...[
            if (i > 0) Divider(height: 10, color: colors.divider),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${entry.contributions[i].exerciseName}${entry.contributions[i].isPrimary ? '' : ' (sec.)'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.bodySmall?.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${MuscleVolumeHeatmapService.formatSets(entry.contributions[i].effectiveSets)} ${entry.contributions[i].isPrimary ? '×1' : '×0,5'}',
                  style: context.textTheme.labelSmall?.copyWith(
                    color: colors.textSecondary,
                    fontFeatures: AppTypography.tabularFeatures,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _WeeklyMevMrvSection extends StatelessWidget {
  const _WeeklyMevMrvSection({required this.report});

  final MuscleHeatmapReport report;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    const majorMuscles = <AnatomicalMuscle>[
      AnatomicalMuscle.chest,
      AnatomicalMuscle.lats,
      AnatomicalMuscle.quads,
      AnatomicalMuscle.hamstrings,
      AnatomicalMuscle.glutes,
      AnatomicalMuscle.shoulders,
      AnatomicalMuscle.biceps,
      AnatomicalMuscle.triceps,
      AnatomicalMuscle.calves,
      AnatomicalMuscle.abs,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Volume semanal vs. faixa MEV–MRV',
          style: context.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '1,0× músculo primário · 0,5× secundário',
          style: context.textTheme.bodySmall?.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        for (final m in majorMuscles)
          () {
            final e = report.entriesByMuscle[m]!;
            final progress = (e.effectiveSets / e.mrvSets).clamp(0.0, 1.0);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          m.label,
                          style: context.textTheme.bodySmall?.copyWith(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '${MuscleVolumeHeatmapService.formatSets(e.effectiveSets)} / ${e.mevSets}–${e.mrvSets}',
                        style: context.textTheme.labelSmall?.copyWith(
                          color: colors.textSecondary,
                          fontFeatures: AppTypography.tabularFeatures,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  LiftrProgressBar(
                    progress: progress,
                    height: 6,
                    color: e.zone == MuscleVolumeZone.high
                        ? colors.danger
                        : colors.primary,
                    trackColor: colors.divider,
                  ),
                ],
              ),
            );
          }(),
      ],
    );
  }
}

class _MonthlyBalanceSection extends StatelessWidget {
  const _MonthlyBalanceSection({required this.report});

  final MuscleHeatmapReport report;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final pushPct = (report.pushShare * 100).round();
    final pullPct = 100 - pushPct;
    final upperPct = (report.upperShare * 100).round();
    final lowerPct = 100 - upperPct;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(context.appRadius.medium),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Equilíbrio do mês (30 dias)',
            style: context.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          _BalanceBar(
            leftLabel: 'Empurrar ($pushPct%)',
            rightLabel: 'Puxar ($pullPct%)',
            leftShare: report.pushShare,
          ),
          const SizedBox(height: 12),
          _BalanceBar(
            leftLabel: 'Superior ($upperPct%)',
            rightLabel: 'Inferior ($lowerPct%)',
            leftShare: report.upperShare,
          ),
        ],
      ),
    );
  }
}

class _BalanceBar extends StatelessWidget {
  const _BalanceBar({
    required this.leftLabel,
    required this.rightLabel,
    required this.leftShare,
  });

  final String leftLabel;
  final String rightLabel;
  final double leftShare;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                leftLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.labelSmall?.copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppTypography.tabularFeatures,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                rightLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: context.textTheme.labelSmall?.copyWith(
                  color: colors.textSecondary,
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppTypography.tabularFeatures,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        LiftrProgressBar(
          progress: leftShare.clamp(0.0, 1.0),
          height: 6,
          color: colors.primary,
          trackColor: colors.divider,
        ),
      ],
    );
  }
}
