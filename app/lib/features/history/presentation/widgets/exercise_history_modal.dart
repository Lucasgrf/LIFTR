import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/extensions/date_extensions.dart';
import 'package:personal_fitness_os/core/providers/clock_provider.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/utils/pt_br_copy_utils.dart';
import 'package:personal_fitness_os/core/utils/pt_br_number_utils.dart';
import 'package:personal_fitness_os/core/widgets/charts/exercise_load_progression_chart.dart';
import 'package:personal_fitness_os/core/widgets/error_widget.dart';
import 'package:personal_fitness_os/core/widgets/liftr_blank_fiche.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet_header.dart';
import 'package:personal_fitness_os/core/widgets/loading_widget.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/widgets/exercise_animation_assets.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/widgets/exercise_movement_preview.dart';
import 'package:personal_fitness_os/features/history/presentation/mappers/exercise_chart_mapper.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';

class ExerciseHistoryModal extends ConsumerStatefulWidget {
  const ExerciseHistoryModal({
    super.key,
    required this.exerciseId,
    required this.exerciseName,
    this.isCustom = false,
    this.embedded = false,
  });

  final String exerciseId;
  final String exerciseName;
  final bool isCustom;
  final bool embedded;

  static Future<void> show(
    BuildContext context, {
    required String exerciseId,
    required String exerciseName,
    bool isCustom = false,
  }) {
    return showLiftrSheet<void>(
      context: context,
      isScrollable: false,
      heightFactor: 0.82,
      builder: (context) => ExerciseHistoryModal(
        exerciseId: exerciseId,
        exerciseName: exerciseName,
        isCustom: isCustom,
        embedded: true,
      ),
    );
  }

  @override
  ConsumerState<ExerciseHistoryModal> createState() =>
      _ExerciseHistoryModalState();
}

class _ExerciseHistoryModalState extends ConsumerState<ExerciseHistoryModal> {
  int _selectedDays = 0;

  static const _periods = <(String, int)>[
    ('30 dias', 30),
    ('90 dias', 90),
    ('6 meses', 180),
    ('Tudo', 0),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final now = ref.watch(appClockProvider)();
    final historyAsync = ref.watch(exerciseHistoryProvider(widget.exerciseId));

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiftrSheetHeader(title: widget.exerciseName),
        const SizedBox(height: 16),
        Expanded(
          child: historyAsync.when(
            loading: () => const LiftrScreenSkeleton(showHero: false),
            error: (err, st) => ErrorStateWidget(
              message: userFacingMessage(
                err,
                stackTrace: st,
                context: 'ExerciseHistoryModal.build',
              ),
              safetyNote: offlineSafetyNoteFor(err),
              onRetry: () => ref.invalidate(
                exerciseHistoryProvider(widget.exerciseId),
              ),
            ),
            data: (records) {
              if (records.isEmpty) {
                return const SingleChildScrollView(
                  child: LiftrBlankFiche(
                    title: 'Nenhum histórico encontrado',
                    description:
                        'Execute este exercício em uma sessão de treino para visualizar seu progresso.',
                  ),
                );
              }

              final cutoff = _selectedDays == 0
                  ? DateTime.fromMillisecondsSinceEpoch(0)
                  : now.subtract(Duration(days: _selectedDays));
              final filteredRecords = records
                  .where((r) => !r.date.isBefore(cutoff))
                  .toList(growable: false);

              final prWeight = filteredRecords.length >= 2
                  ? filteredRecords.map((r) => r.topWeightKg).reduce(math.max)
                  : null;

              return ListView.builder(
                itemCount: filteredRecords.isEmpty
                    ? 2
                    : filteredRecords.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (exerciseAnimationAssetForName(
                              widget.exerciseName,
                              isCustom: widget.isCustom,
                            ) !=
                            null) ...[
                          Align(
                            alignment: Alignment.centerLeft,
                            child: ExerciseMovementPreview(
                              exerciseName: widget.exerciseName,
                              isCustom: widget.isCustom,
                              size: 88,
                              animate: true,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _periods.map((period) {
                            final selected = _selectedDays == period.$2;
                            return Semantics(
                              label: 'Período ${period.$1}',
                              button: true,
                              selected: selected,
                              child: Material(
                                color: selected
                                    ? colors.textPrimary
                                    : colors.surfaceSubtle,
                                shape: const StadiumBorder(),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  customBorder: const StadiumBorder(),
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() => _selectedDays = period.$2);
                                  },
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minHeight: 48,
                                      minWidth: 56,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    child: Text(
                                      period.$1,
                                      style: context.textTheme.labelMedium
                                          ?.copyWith(
                                        color: selected
                                            ? colors.background
                                            : colors.textPrimary,
                                        fontWeight: selected
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                        fontFeatures:
                                            AppTypography.tabularFeatures,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 14),
                        ExerciseLoadProgressionChart(
                          series: mapExerciseHistoryToLoadSeries(
                            filteredRecords,
                            loadColor: colors.primary,
                            e1rmColor: colors.textSecondary,
                          ),
                          referenceValue: prWeight,
                          referenceLabel: prWeight != null
                              ? 'PR ${formatPtBrDecimal(prWeight)} kg'
                              : null,
                        ),
                        const SizedBox(height: 18),
                        if (filteredRecords.isNotEmpty) ...[
                          Text(
                            'Últimas sessões',
                            style: context.textTheme.labelMedium?.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    );
                  }

                  if (filteredRecords.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        'Nenhum registro nos últimos $_selectedDays dias.',
                        textAlign: TextAlign.center,
                        style: context.textTheme.bodyMedium?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    );
                  }

                  final rec = filteredRecords[index - 1];
                  final loadSummary =
                      '${formatWeightKgPtBr(rec.topWeightKg)} × ${pluralize(rec.topReps, 'rep', 'reps')}';
                  return Semantics(
                    label:
                        '${rec.sessionName}, ${rec.date.formatShort()}, ${pluralize(rec.setsCount, 'série', 'séries')}, melhor $loadSummary, 1RM ${formatWeightKgPtBr(rec.bestEstimated1Rm)}',
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 68),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: colors.divider),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  rec.sessionName,
                                  style: context.textTheme.titleSmall,
                                ),
                                const SizedBox(height: 3),
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text:
                                            '${pluralize(rec.setsCount, 'série', 'séries')} · Melhor: ',
                                        style: TextStyle(
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                      TextSpan(
                                        text: loadSummary,
                                        style: TextStyle(
                                          color: colors.primary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                  style: context.textTheme.bodySmall?.copyWith(
                                    fontFeatures: AppTypography.tabularFeatures,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '1RM ${formatWeightKgPtBr(rec.bestEstimated1Rm)}',
                                style: context.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: colors.textSecondary,
                                  fontFeatures: AppTypography.tabularFeatures,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                rec.date.formatShort(),
                                style: context.textTheme.labelSmall?.copyWith(
                                  color: colors.textTertiary,
                                  fontFeatures: AppTypography.tabularFeatures,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );

    if (widget.embedded) {
      return content;
    }

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.82,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(radius.xl)),
      ),
      child: content,
    );
  }
}
