import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/core/constants/supabase_config.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_spacing.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/utils/duration_formatter.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/app_input.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet_header.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/training/domain/entities/workout.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/workout_queue_provider.dart';
import 'package:personal_fitness_os/features/weekly_comparison/presentation/providers/weekly_comparison_providers.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/domain/services/session_performance_calculator.dart';
import 'package:personal_fitness_os/features/workout_session/domain/services/workout_template_sync_service.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/workout_mood_icon.dart';

class FinishWorkoutModal extends ConsumerStatefulWidget {
  const FinishWorkoutModal({
    super.key,
    required this.session,
    required this.elapsedSeconds,
    required this.onFinished,
    this.embedded = false,
  });

  final WorkoutSession session;
  final int elapsedSeconds;
  final VoidCallback onFinished;
  final bool embedded;

  @override
  ConsumerState<FinishWorkoutModal> createState() => _FinishWorkoutModalState();
}

class _FinishWorkoutModalState extends ConsumerState<FinishWorkoutModal> {
  Mood _mood = Mood.good;
  final TextEditingController _notesController = TextEditingController();
  bool _isLoading = false;
  bool _syncToTemplate = false;

  Workout? _resolveSourceWorkout() {
    final workoutId = widget.session.workoutId;
    if (workoutId == null || workoutId.isEmpty) return null;
    try {
      final activePlan =
          ref.watch(dashboardDataProvider).asData?.value.activePlan ??
          (SupabaseConfig.isConfigured
              ? ref.watch(activeTrainingPlanProvider)
              : null);
      if (activePlan == null) return null;
      for (final w in activePlan.workouts) {
        if (w.id == workoutId) return w;
      }
      final cachedPlans = ref.watch(trainingPlansStateProvider).asData?.value;
      if (cachedPlans != null) {
        for (final plan in cachedPlans) {
          for (final w in plan.workouts) {
            if (w.id == workoutId) return w;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit(
    SessionPerformanceSummary perf, {
    Workout? sourceWorkout,
    WorkoutTemplateDiff? templateDiff,
  }) async {
    if (_isLoading) return;
    setState(() => _isLoading = true);

    final useCase = ref.read(finishWorkoutSessionUseCaseProvider);
    final result = await useCase.execute(
      sessionId: widget.session.id,
      durationSeconds: widget.elapsedSeconds > 0
          ? widget.elapsedSeconds
          : widget.session.durationSeconds,
      perceivedExertion: perf.autoRpe,
      executionScore: perf.executionScore,
      mood: _mood,
      notes: _notesController.text.trim().isNotEmpty
          ? _notesController.text.trim()
          : null,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    await result.fold(
      (_) async {
        try {
          final activePlan =
              ref.read(dashboardDataProvider).asData?.value.activePlan ??
              (SupabaseConfig.isConfigured
                  ? ref.read(activeTrainingPlanProvider)
                  : null);
          final completedWorkoutId = widget.session.workoutId;
          if (activePlan != null && completedWorkoutId != null) {
            ref
                .read(workoutQueueProvider.notifier)
                .advanceAfterCompleted(
                  activePlan.id,
                  activePlan.workouts,
                  completedWorkoutId,
                );
          }
        } catch (_) {}
        if (_syncToTemplate &&
            sourceWorkout != null &&
            (templateDiff?.hasChanges ?? false)) {
          try {
            final trainingRepo = ref.read(trainingRepositoryProvider);
            final ok = await const WorkoutTemplateSyncService().applyChanges(
              trainingRepository: trainingRepo,
              sourceWorkout: sourceWorkout,
              session: widget.session,
            );
            if (!ok && mounted) {
              context.showSnackBar(
                'Treino salvo, mas algumas mudanças não foram aplicadas à ficha.',
              );
            }
            ref.invalidate(trainingPlansStateProvider);
          } catch (e, stack) {
            appErrorLogger(
              e,
              stackTrace: stack,
              context: 'FinishWorkoutModal.templateSync',
            );
            if (mounted) {
              context.showSnackBar(
                'Treino salvo, mas não foi possível atualizar a ficha.',
              );
            }
          }
        }
        ref.invalidate(liveSessionDetailProvider(widget.session.id));
        ref.invalidate(dashboardDataProvider);
        ref.invalidate(historyListProvider);
        ref.invalidate(currentWeekSummaryProvider);
        ref.invalidate(weeklyComparisonProvider);
        if (SupabaseConfig.isConfigured) {
          try {
            unawaited(
              ref
                  .read(weeklyComparisonRepositoryProvider)
                  .syncWeekSnapshot(DateTime.now())
                  .then((_) {}),
            );
          } catch (_) {}
        }
        if (!mounted) return;
        Navigator.of(context).pop();
        widget.onFinished();
      },
      (failure) async {
        context.showSnackBar(
          'Erro ao finalizar treino: ${failure.message}',
          isError: true,
        );
      },
    );
  }

  Widget _buildMoodSelector(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;

    return Wrap(
      spacing: context.appSpacing.space8,
      runSpacing: context.appSpacing.space8,
      children: Mood.values.map((mood) {
        final meta = WorkoutMoodMeta.resolve(context, mood);
        final isSelected = _mood == mood;
        final foreground = isSelected ? colors.background : colors.textPrimary;
        return Semantics(
          label: 'Sensação: ${meta.label}',
          selected: isSelected,
          button: true,
          child: Material(
            color: isSelected ? colors.textPrimary : colors.surfaceSubtle,
            borderRadius: BorderRadius.circular(radius.full),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => setState(() => _mood = mood),
              borderRadius: BorderRadius.circular(radius.full),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: context.appSpacing.space16,
                    vertical: context.appSpacing.space12,
                  ),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      meta.label,
                      style: context.textTheme.labelMedium?.copyWith(
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.w500,
                        color: foreground,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final minutes = widget.elapsedSeconds ~/ 60;
    final cardioSeconds = widget.session.totalCardioDurationSeconds;

    final prevWeightsAsync = ref.watch(
      sessionPreviousWeightsProvider(widget.session.id),
    );
    final prevWeights =
        prevWeightsAsync.asData?.value ?? const <String, double>{};
    final perf = SessionPerformanceCalculator.evaluate(
      widget.session,
      previousMaxWeightByExerciseId: prevWeights,
    );
    final sourceWorkout = _resolveSourceWorkout();
    final templateDiff = sourceWorkout != null
        ? WorkoutTemplateSyncService.computeDiff(
            sourceWorkout: sourceWorkout,
            session: widget.session,
          )
        : null;

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const LiftrSheetHeader(title: 'Finalizar treino'),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.symmetric(
                horizontal: BorderSide(color: colors.divider),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _FinishMetricItem(
                    value: '$minutes min',
                    label: 'Duração',
                  ),
                ),
                Expanded(
                  child: _FinishMetricItem(
                    value: '${widget.session.totalWorkingSetsCount}',
                    label: 'Séries válidas',
                  ),
                ),
                Expanded(
                  child: _FinishMetricItem(
                    value: cardioSeconds > 0
                        ? formatCardioSeconds(cardioSeconds)
                        : '${NumberFormat('#,##0', 'pt_BR').format(widget.session.totalVolumeKg.round())} kg',
                    label: cardioSeconds > 0 ? 'Cardio' : 'Volume',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final title = Text(
              'Avaliação automática',
              style: context.textTheme.labelMedium?.copyWith(
                color: colors.textSecondary,
              ),
            );
            final scoreLabel = Text(
              perf.scoreLabel,
              textAlign: constraints.maxWidth < 340
                  ? TextAlign.start
                  : TextAlign.end,
              style: context.textTheme.labelSmall?.copyWith(
                color: colors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            );
            if (constraints.maxWidth < 340) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [title, const SizedBox(height: 2), scoreLabel],
              );
            }
            return Row(
              children: [
                Expanded(child: title),
                const SizedBox(width: 8),
                Flexible(child: scoreLabel),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _FinishMetricItem(
                value: perf.autoRpe.toStringAsFixed(1).replaceAll('.', ','),
                label: 'RPE estimado',
                alignStart: true,
              ),
            ),
            Container(width: 1, height: 40, color: colors.divider),
            const SizedBox(width: 16),
            Expanded(
              child: _FinishMetricItem(
                value: '${perf.executionScore}%',
                label: 'Execução',
                alignStart: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          perf.rationale,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: context.textTheme.bodySmall?.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Como você se sentiu?',
          style: context.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        _buildMoodSelector(context),
        const SizedBox(height: 16),
        AppInput(
          label: 'Notas do treino (opcional)',
          hint: 'Ex: Bati PR no agachamento com boa técnica...',
          controller: _notesController,
          maxLines: 2,
          keyboardType: TextInputType.multiline,
        ),
        if (templateDiff != null && templateDiff.hasChanges) ...[
          const SizedBox(height: 16),
          Semantics(
            toggled: _syncToTemplate,
            label: 'Atualizar ficha com as mudanças de hoje',
            child: Material(
              color: colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(radius.medium),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () =>
                    setState(() => _syncToTemplate = !_syncToTemplate),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Atualizar ficha com as mudanças de hoje',
                                style: context.textTheme.labelMedium?.copyWith(
                                  color: colors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                templateDiff.summaryPtBr,
                                style: context.textTheme.labelSmall?.copyWith(
                                  color: colors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Switch.adaptive(
                          value: _syncToTemplate,
                          activeTrackColor: colors.textPrimary,
                          onChanged: (next) =>
                              setState(() => _syncToTemplate = next),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 22),
        AppButton.primary(
          label: 'Salvar e concluir treino',
          liftrIcon: LiftrIconName.check,
          isLoading: _isLoading,
          onPressed: () => _submit(
            perf,
            sourceWorkout: sourceWorkout,
            templateDiff: templateDiff,
          ),
        ),
      ],
    );

    if (widget.embedded) {
      return content;
    }

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(radius.xl)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(child: content),
    );
  }
}

class _FinishMetricItem extends StatelessWidget {
  const _FinishMetricItem({
    required this.value,
    required this.label,
    this.alignStart = false,
  });

  final String value;
  final String label;
  final bool alignStart;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: alignStart
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.textTheme.titleLarge?.copyWith(
            color: colors.textPrimary,
            fontFeatures: AppTypography.tabularFeatures,
          ),
        ),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.textTheme.bodySmall?.copyWith(
            color: colors.textTertiary,
          ),
        ),
      ],
    );
  }
}
