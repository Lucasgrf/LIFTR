import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_spacing.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/utils/duration_formatter.dart';
import 'package:personal_fitness_os/core/utils/pt_br_copy_utils.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/error_widget.dart';
import 'package:personal_fitness_os/core/widgets/liftr_confirm_dialog.dart';
import 'package:personal_fitness_os/core/widgets/liftr_editorial_page_header.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/loading_widget.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/weekly_comparison/domain/entities/cardio_log.dart';
import 'package:personal_fitness_os/features/weekly_comparison/domain/entities/weekly_comparison_data.dart';
import 'package:personal_fitness_os/features/weekly_comparison/domain/entities/weekly_snapshot.dart';
import 'package:personal_fitness_os/features/weekly_comparison/presentation/providers/weekly_comparison_providers.dart';
import 'package:personal_fitness_os/features/weekly_comparison/presentation/widgets/log_cardio_modal.dart';

class WeeklyComparisonScreen extends ConsumerWidget {
  const WeeklyComparisonScreen({super.key});

  String _offsetTitle(int offset) {
    if (offset == 0) return 'Esta semana';
    if (offset == -1) return 'Semana passada';
    return 'Há ${offset.abs()} semanas';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final offset = ref.watch(weeklyComparisonOffsetProvider);
    final comparisonAsync = ref.watch(weeklyComparisonProvider);

    Future<void> refreshComparison() async {
      final hadData = ref.read(weeklyComparisonProvider).hasValue;
      Object? refreshError;
      StackTrace? refreshStack;
      await ref
          .refresh(weeklyComparisonProvider.future)
          .then<void>(
            (_) {},
            onError: (Object error, StackTrace st) {
              refreshError = error;
              refreshStack = st;
            },
          );
      if (refreshError != null && hadData && context.mounted) {
        final msg = userFacingMessage(
          refreshError!,
          stackTrace: refreshStack,
          context: 'WeeklyComparisonScreen.refreshComparison',
        );
        context.showSnackBar('$msg Mostrando dados salvos.');
      }
    }

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            ResponsiveContainer(
              heightFactor: 1,
              child: LiftrEditorialPageHeader(
                title: 'Comparação semanal',
                onBack: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/');
                  }
                },
              ),
            ),
            Expanded(
              child: comparisonAsync.when(
                skipLoadingOnRefresh: comparisonAsync.hasValue,
                skipError: comparisonAsync.hasValue,
                loading: () => const LiftrScreenSkeleton(),
                error: (err, st) => RefreshIndicator(
                  color: colors.primary,
                  onRefresh: refreshComparison,
                  child: LayoutBuilder(
                    builder: (context, constraints) => ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: ErrorStateWidget(
                            message: userFacingMessage(
                              err,
                              stackTrace: st,
                              context: 'WeeklyComparisonScreen.build',
                            ),
                            safetyNote: offlineSafetyNoteFor(err),
                            onRetry: () =>
                                ref.invalidate(weeklyComparisonProvider),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                data: (data) {
                  final current = data.currentWeek;
                  final previous = data.previousWeek;
                  final volumeFormat = NumberFormat('#,##0', 'pt_BR');

                  return RefreshIndicator(
                    color: colors.primary,
                    onRefresh: refreshComparison,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(0, 4, 0, 36),
                      children: [
                        ResponsiveContainer(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _WeekNavigatorBar(
                                title: _offsetTitle(offset),
                                rangeLabel: formatWeekRange(current.weekStart),
                                canGoNext: offset < 0,
                                onPrevious: () {
                                  HapticFeedback.selectionClick();
                                  ref
                                          .read(
                                            weeklyComparisonOffsetProvider
                                                .notifier,
                                          )
                                          .state =
                                      offset - 1;
                                },
                                onNext: offset < 0
                                    ? () {
                                        HapticFeedback.selectionClick();
                                        ref
                                                .read(
                                                  weeklyComparisonOffsetProvider
                                                      .notifier,
                                                )
                                                .state =
                                            offset + 1;
                                      }
                                    : null,
                              ),
                              const SizedBox(height: 16),

                              _HeroCardioSection(
                                data: data,
                                onDeleteStandalone: (log) async {
                                  final confirmed = await showLiftrConfirmDialog(
                                    context,
                                    title: 'Remover cardio?',
                                    message:
                                        'Deseja remover "${log.modality}" (${formatCardioSeconds(log.durationSeconds)}) desta semana?',
                                    confirmLabel: 'Remover',
                                    liftrIcon: LiftrIconName.trash,
                                    isDestructive: true,
                                  );
                                  if (!confirmed || !context.mounted) return;
                                  final repo = ref.read(
                                    weeklyComparisonRepositoryProvider,
                                  );
                                  final result = await repo
                                      .deleteStandaloneCardio(log.id);
                                  if (!context.mounted) return;
                                  result.fold(
                                    (_) {
                                      ref.invalidate(weeklyComparisonProvider);
                                      ref.invalidate(
                                        currentWeekSummaryProvider,
                                      );
                                      ref.invalidate(dashboardDataProvider);
                                      context.showSnackBar('Cardio removido.');
                                    },
                                    (failure) {
                                      context.showSnackBar(
                                        userFacingMessage(
                                          failure,
                                          context:
                                              'WeeklyComparisonScreen.deleteStandaloneCardio',
                                        ),
                                        isError: true,
                                      );
                                    },
                                  );
                                },
                              ),
                              const SizedBox(height: 28),

                              SizedBox(
                                width: double.infinity,
                                child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: [
                                    Text(
                                      'Métricas da semana',
                                      style: context.textTheme.titleMedium,
                                    ),
                                    Text(
                                      previous != null
                                          ? 'Atual vs anterior'
                                          : 'Baseline inicial',
                                      style: context.textTheme.labelSmall
                                          ?.copyWith(
                                            color: colors.textTertiary,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              if (previous == null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  'Primeira semana registrada neste período. Conforme você treinar nas próximas semanas, a comparação aparecerá aqui.',
                                  style: context.textTheme.bodySmall?.copyWith(
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Divider(height: 1, color: colors.divider),
                              _ComparisonRow(
                                label: 'Treinos concluídos',
                                currentValue: '${current.workoutsCompleted}',
                                previousValue: previous != null
                                    ? '${previous.workoutsCompleted}'
                                    : '—',
                                delta: _intDelta(data.workoutsDelta, colors),
                              ),
                              Divider(height: 1, color: colors.divider),
                              _ComparisonRow(
                                label: 'Cardio total',
                                currentValue: formatCardioSeconds(
                                  current.cardioDurationSeconds,
                                ),
                                previousValue: previous != null
                                    ? formatCardioSeconds(
                                        previous.cardioDurationSeconds,
                                      )
                                    : '—',
                                delta: _durationDelta(
                                  data.cardioDeltaSeconds,
                                  colors,
                                ),
                              ),
                              Divider(height: 1, color: colors.divider),
                              _ComparisonRow(
                                label: 'Tempo de treino',
                                currentValue: formatCardioSeconds(
                                  current.trainingDurationSeconds,
                                ),
                                previousValue: previous != null
                                    ? formatCardioSeconds(
                                        previous.trainingDurationSeconds,
                                      )
                                    : '—',
                                delta: _durationDelta(
                                  data.trainingDurationDeltaSeconds,
                                  colors,
                                ),
                              ),
                              Divider(height: 1, color: colors.divider),
                              _ComparisonRow(
                                label: 'Séries válidas',
                                currentValue: '${current.workingSetsCount}',
                                previousValue: previous != null
                                    ? '${previous.workingSetsCount}'
                                    : '—',
                                delta: _intDelta(data.workingSetsDelta, colors),
                              ),
                              Divider(height: 1, color: colors.divider),
                              _ComparisonRow(
                                label: 'Volume total',
                                currentValue:
                                    '${volumeFormat.format(current.totalVolumeKg.round())} kg',
                                previousValue: previous != null
                                    ? '${volumeFormat.format(previous.totalVolumeKg.round())} kg'
                                    : '—',
                                delta: _volumeDelta(
                                  data.volumeDeltaKg,
                                  volumeFormat,
                                  colors,
                                ),
                              ),
                              Divider(height: 1, color: colors.divider),
                              _ComparisonRow(
                                label: 'RPE médio (auto)',
                                currentValue: current.avgRpe != null
                                    ? current.avgRpe!
                                          .toStringAsFixed(1)
                                          .replaceAll('.', ',')
                                    : '—',
                                previousValue: previous?.avgRpe != null
                                    ? previous!.avgRpe!
                                          .toStringAsFixed(1)
                                          .replaceAll('.', ',')
                                    : '—',
                                delta: _doubleDelta(
                                  data.avgRpeDelta,
                                  colors,
                                  neutralOnly: true,
                                ),
                              ),
                              Divider(height: 1, color: colors.divider),
                              _ComparisonRow(
                                label: 'Score de execução',
                                currentValue: current.avgExecutionScore != null
                                    ? '${current.avgExecutionScore!.round()}%'
                                    : '—',
                                previousValue:
                                    previous?.avgExecutionScore != null
                                    ? '${previous!.avgExecutionScore!.round()}%'
                                    : '—',
                                delta: _doubleDelta(
                                  data.avgExecutionScoreDelta,
                                  colors,
                                  suffix: '%',
                                ),
                              ),
                              Divider(height: 1, color: colors.divider),

                              if (data.recentWeeksHistory.isNotEmpty) ...[
                                const SizedBox(height: 28),
                                _WeeklyHistorySection(
                                  snapshots: data.recentWeeksHistory,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.background,
            border: Border(top: BorderSide(color: colors.divider, width: 1)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: ResponsiveContainer(
              heightFactor: 1.0,
              child: AppButton.primary(
                label: 'Registrar cardio',
                liftrIcon: LiftrIconName.plus,
                onPressed: () => LogCardioModal.show(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static _DeltaText? _intDelta(int? delta, AppColors colors) {
    if (delta == null) return null;
    if (delta > 0) return _DeltaText('+$delta', colors.primary);
    if (delta < 0) return _DeltaText('$delta', colors.stampInk);
    return _DeltaText('Igual', colors.textTertiary);
  }

  static _DeltaText? _durationDelta(int? deltaSeconds, AppColors colors) {
    if (deltaSeconds == null) return null;
    final mins = (deltaSeconds / 60).round();
    if (mins > 0) {
      return _DeltaText(formatCardioDeltaSeconds(deltaSeconds), colors.primary);
    }
    if (mins < 0) {
      return _DeltaText(
        formatCardioDeltaSeconds(deltaSeconds),
        colors.stampInk,
      );
    }
    return _DeltaText('Igual', colors.textTertiary);
  }

  static _DeltaText? _volumeDelta(
    double? deltaKg,
    NumberFormat fmt,
    AppColors colors,
  ) {
    if (deltaKg == null) return null;
    final rounded = deltaKg.round();
    if (rounded > 0) {
      return _DeltaText('+${fmt.format(rounded)} kg', colors.primary);
    }
    if (rounded < 0) {
      return _DeltaText('${fmt.format(rounded)} kg', colors.stampInk);
    }
    return _DeltaText('Igual', colors.textTertiary);
  }

  static _DeltaText? _doubleDelta(
    double? delta,
    AppColors colors, {
    String suffix = '',
    bool neutralOnly = false,
  }) {
    if (delta == null) return null;
    if (delta == 0) return _DeltaText('Igual', colors.textTertiary);
    final sign = delta > 0 ? '+' : '';
    final formatted = delta.toStringAsFixed(1).replaceAll('.', ',');
    final color = neutralOnly
        ? colors.textSecondary
        : (delta > 0 ? colors.primary : colors.stampInk);
    return _DeltaText('$sign$formatted$suffix', color);
  }
}

class _DeltaText {
  const _DeltaText(this.label, this.color);

  final String label;
  final Color color;
}

class _WeekNavigatorBar extends StatelessWidget {
  const _WeekNavigatorBar({
    required this.title,
    required this.rangeLabel,
    required this.canGoNext,
    required this.onPrevious,
    required this.onNext,
  });

  final String title;
  final String rangeLabel;
  final bool canGoNext;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: colors.divider),
          bottom: BorderSide(color: colors.divider),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Semantics(
              label: 'Semana anterior',
              button: true,
              child: InkResponse(
                onTap: onPrevious,
                radius: 24,
                borderRadius: BorderRadius.circular(radius.full),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: LiftrIcon(
                      LiftrIconName.back,
                      size: 18,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    rangeLabel,
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.textSecondary,
                      fontFeatures: AppTypography.tabularFeatures,
                    ),
                  ),
                ],
              ),
            ),
            Semantics(
              label: 'Próxima semana',
              button: true,
              enabled: canGoNext,
              child: InkResponse(
                onTap: onNext,
                radius: 24,
                borderRadius: BorderRadius.circular(radius.full),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: LiftrIcon(
                      LiftrIconName.chevron,
                      size: 18,
                      color: canGoNext
                          ? colors.textPrimary
                          : colors.textDisabled,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroCardioSection extends StatelessWidget {
  const _HeroCardioSection({
    required this.data,
    required this.onDeleteStandalone,
  });

  final WeeklyComparisonData data;
  final Future<void> Function(CardioLog log) onDeleteStandalone;

  static const List<String> _weekdayInitials = [
    'S',
    'T',
    'Q',
    'Q',
    'S',
    'S',
    'D',
  ];

  static const List<String> _weekdayFullNames = [
    'Segunda-feira',
    'Terça-feira',
    'Quarta-feira',
    'Quinta-feira',
    'Sexta-feira',
    'Sábado',
    'Domingo',
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final current = data.currentWeek;
    final previous = data.previousWeek;
    final deltaSec = data.cardioDeltaSeconds;

    final maxMinutes = data.currentWeekDailyCardio.fold<int>(
      30,
      (m, d) => math.max(m, d.totalMinutes),
    );

    final String deltaLabel;
    final Color deltaColor;
    if (deltaSec == null) {
      deltaLabel = 'Primeira semana';
      deltaColor = colors.textSecondary;
    } else if ((deltaSec / 60).round() > 0) {
      deltaLabel = '${formatCardioDeltaSeconds(deltaSec)} vs anterior';
      deltaColor = colors.primary;
    } else if ((deltaSec / 60).round() < 0) {
      deltaLabel = '${formatCardioDeltaSeconds(deltaSec)} vs anterior';
      deltaColor = colors.stampInk;
    } else {
      deltaLabel = 'Igual à anterior';
      deltaColor = colors.textSecondary;
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(radius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(
                  'Cardio na semana',
                  style: context.textTheme.labelMedium?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                Text(
                  deltaLabel,
                  style: context.textTheme.labelSmall?.copyWith(
                    color: deltaColor,
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppTypography.tabularFeatures,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            formatCardioSeconds(current.cardioDurationSeconds),
            style: context.textTheme.displayMedium?.copyWith(
              color: colors.primary,
              fontFeatures: AppTypography.tabularFeatures,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            previous != null
                ? 'Semana anterior: ${formatCardioSeconds(previous.cardioDurationSeconds)}'
                : 'Primeira semana registrada — a comparação aparecerá na próxima semana.',
            style: context.textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
              fontFeatures: AppTypography.tabularFeatures,
            ),
          ),
          AppSpacing.verticalGap16,
          LayoutBuilder(
            builder: (context, constraints) {
              final minColumnWidth = constraints.maxWidth / 7;
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: constraints.maxWidth,
                    minHeight: 102,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: List.generate(7, (idx) {
                      final dayItem = idx < data.currentWeekDailyCardio.length
                          ? data.currentWeekDailyCardio[idx]
                          : DailyCardioBreakdown(
                              day: current.weekStart.add(Duration(days: idx)),
                            );
                      final mins = dayItem.totalMinutes;
                      final barHeight = mins <= 0
                          ? 6.0
                          : (44.0 * (mins / maxMinutes)).clamp(10.0, 44.0);
                      final weekdayIdx = (dayItem.day.weekday - 1).clamp(0, 6);
                      final dayLabel = _weekdayInitials[weekdayIdx];
                      final fullDayName = _weekdayFullNames[weekdayIdx];

                      return ConstrainedBox(
                        constraints: BoxConstraints(minWidth: minColumnWidth),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Semantics(
                            label: '$fullDayName: $mins minutos de cardio',
                            excludeSemantics: true,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  mins > 0 ? '${mins}m' : '',
                                  maxLines: 1,
                                  softWrap: false,
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: colors.primary,
                                    fontFeatures: AppTypography.tabularFeatures,
                                  ),
                                ),
                                SizedBox(height: context.appSpacing.space4),
                                Container(
                                  width: 18,
                                  height: barHeight,
                                  decoration: BoxDecoration(
                                    color: mins > 0
                                        ? colors.primary
                                        : colors.divider,
                                    borderRadius: BorderRadius.circular(
                                      radius.xs,
                                    ),
                                  ),
                                ),
                                SizedBox(height: context.appSpacing.space8),
                                Text(
                                  dayLabel,
                                  maxLines: 1,
                                  softWrap: false,
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: mins > 0
                                        ? colors.textPrimary
                                        : colors.textTertiary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              );
            },
          ),
          if (data.currentWeekStandaloneCardio.isNotEmpty) ...[
            const SizedBox(height: 16),
            Divider(height: 1, color: colors.divider),
            const SizedBox(height: 12),
            Text(
              'Cardios avulsos',
              style: context.textTheme.labelMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            ...data.currentWeekStandaloneCardio.map((log) {
              final day = log.performedAt.day.toString().padLeft(2, '0');
              final month = log.performedAt.month.toString().padLeft(2, '0');
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    LiftrIcon(
                      LiftrIconName.timer,
                      size: 16,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${log.modality} · $day/$month',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.bodySmall?.copyWith(
                              color: colors.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontFeatures: AppTypography.tabularFeatures,
                            ),
                          ),
                          if (log.notes != null && log.notes!.isNotEmpty)
                            Text(
                              log.notes!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.textTheme.labelSmall?.copyWith(
                                color: colors.textTertiary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      formatCardioSeconds(log.durationSeconds),
                      style: context.textTheme.labelMedium?.copyWith(
                        color: colors.primary,
                        fontFeatures: AppTypography.tabularFeatures,
                      ),
                    ),
                    Semantics(
                      label: 'Remover cardio ${log.modality}',
                      button: true,
                      child: InkResponse(
                        onTap: () => onDeleteStandalone(log),
                        radius: 24,
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: Center(
                            child: LiftrIcon(
                              LiftrIconName.trash,
                              size: 18,
                              color: colors.textTertiary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}

class _ComparisonRow extends StatelessWidget {
  const _ComparisonRow({
    required this.label,
    required this.currentValue,
    required this.previousValue,
    this.delta,
  });

  final String label;
  final String currentValue;
  final String previousValue;
  final _DeltaText? delta;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Anterior: $previousValue',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.labelSmall?.copyWith(
                    color: colors.textTertiary,
                    fontFeatures: AppTypography.tabularFeatures,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  currentValue,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: context.textTheme.titleSmall?.copyWith(
                    fontFeatures: AppTypography.tabularFeatures,
                  ),
                ),
                if (delta != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    delta!.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: context.textTheme.labelSmall?.copyWith(
                      color: delta!.color,
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppTypography.tabularFeatures,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WeeklyHistorySection extends StatelessWidget {
  const _WeeklyHistorySection({required this.snapshots});

  final List<WeeklySnapshot> snapshots;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Evolução semanal',
                style: context.textTheme.titleMedium,
              ),
            ),
            Text(
              'Histórico',
              style: context.textTheme.labelSmall?.copyWith(
                color: colors.textTertiary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Divider(height: 1, color: colors.divider),
        for (var i = 0; i < snapshots.length; i++) ...[
          if (i > 0) Divider(height: 1, color: colors.divider),
          _HistoryWeekRow(snapshot: snapshots[i]),
        ],
        Divider(height: 1, color: colors.divider),
      ],
    );
  }
}

class _HistoryWeekRow extends StatelessWidget {
  const _HistoryWeekRow({required this.snapshot});

  final WeeklySnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final parts = <String>[];
    if (snapshot.avgExecutionScore != null) {
      parts.add('${snapshot.avgExecutionScore!.round()}%');
    }
    if (snapshot.avgRpe != null) {
      parts.add('RPE ${snapshot.avgRpe!.toStringAsFixed(1).replaceAll('.', ',')}');
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatWeekRange(snapshot.weekStart),
                  style: context.textTheme.titleSmall?.copyWith(
                    fontFeatures: AppTypography.tabularFeatures,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${pluralize(snapshot.workoutsCompleted, 'treino', 'treinos')} · ${formatCardioSeconds(snapshot.cardioDurationSeconds)} cardio',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.labelSmall?.copyWith(
                    color: colors.textSecondary,
                    fontFeatures: AppTypography.tabularFeatures,
                  ),
                ),
              ],
            ),
          ),
          if (parts.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(
              parts.join(' · '),
              style: context.textTheme.labelMedium?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w600,
                fontFeatures: AppTypography.tabularFeatures,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
