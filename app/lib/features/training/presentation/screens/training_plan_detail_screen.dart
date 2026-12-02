import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/theme/workout_card_palette.dart';
import 'package:personal_fitness_os/core/utils/pt_br_copy_utils.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/error_widget.dart';
import 'package:personal_fitness_os/core/widgets/liftr_blank_fiche.dart';
import 'package:personal_fitness_os/core/widgets/liftr_editorial_page_header.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_workout_card.dart';
import 'package:personal_fitness_os/core/widgets/loading_widget.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/features/training/domain/entities/training_plan.dart';
import 'package:personal_fitness_os/features/training/domain/entities/workout.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/workout_card_colors_provider.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/workout_queue_provider.dart';
import 'package:personal_fitness_os/features/training/presentation/widgets/export_plan_sheet.dart';
import 'package:personal_fitness_os/features/training/presentation/widgets/weekly_muscle_volume_card.dart';

class TrainingPlanDetailScreen extends ConsumerStatefulWidget {
  const TrainingPlanDetailScreen({required this.planId, super.key});

  final String planId;

  @override
  ConsumerState<TrainingPlanDetailScreen> createState() =>
      _TrainingPlanDetailScreenState();
}

class _TrainingPlanDetailScreenState
    extends ConsumerState<TrainingPlanDetailScreen> {
  bool _isActivating = false;

  Future<void> _activatePlan(TrainingPlan plan) async {
    if (_isActivating) return;
    setState(() => _isActivating = true);
    final result = await ref
        .read(setActiveTrainingPlanUseCaseProvider)
        .execute(plan.id);
    if (!mounted) return;
    setState(() => _isActivating = false);
    result.fold(
      (updated) {
        ref.invalidate(trainingPlanDetailProvider(widget.planId));
        ref.read(trainingPlansStateProvider.notifier).refresh();
        context.showSnackBar(
          'Programa “${updated.name}” agora é o programa ativo.',
        );
      },
      (failure) => context.showSnackBar(
        'Erro ao ativar programa: ${failure.message}',
        isError: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final planAsync = ref.watch(trainingPlanDetailProvider(widget.planId));
    ref.watch(workoutQueueProvider);
    final colorOverrides = ref.watch(workoutCardColorsProvider);

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: planAsync.when(
          loading: () => const LiftrScreenSkeleton(),
          error: (error, stack) => Column(
            children: [
              ResponsiveContainer(
                heightFactor: 1,
                child: LiftrEditorialPageHeader(
                  onBack: () => context.canPop()
                      ? context.pop()
                      : context.go('/training'),
                ),
              ),
              Expanded(
                child: ErrorStateWidget(
                  message: userFacingMessage(
                    error,
                    stackTrace: stack,
                    context: 'TrainingPlanDetailScreen.build',
                  ),
                  safetyNote: offlineSafetyNoteFor(error),
                  onRetry: () =>
                      ref.invalidate(trainingPlanDetailProvider(widget.planId)),
                ),
              ),
            ],
          ),
          data: (plan) {
            final orderedWorkouts = ref
                .read(workoutQueueProvider.notifier)
                .orderedWorkouts(plan.id, plan.workouts);

            return ListView(
              padding: const EdgeInsets.fromLTRB(0, 8, 0, 32),
              children: [
                ResponsiveContainer(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LiftrEditorialPageHeader(
                        title: plan.name,
                        onBack: () => context.canPop()
                            ? context.pop()
                            : context.go('/training'),
                        trailing: Semantics(
                          label: 'Compartilhar programa',
                          button: true,
                          child: AppButton.text(
                            label: 'Compartilhar',
                            liftrIcon: LiftrIconName.share,
                            onPressed: () =>
                                ExportPlanSheet.show(context, plan: plan),
                          ),
                        ),
                      ),
                      Text(
                        plan.isActive ? 'Programa ativo' : 'Programa arquivado',
                        style: context.textTheme.bodyMedium?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      if (plan.description?.trim().isNotEmpty ?? false) ...[
                        const SizedBox(height: 8),
                        Text(
                          plan.description!.trim(),
                          style: context.textTheme.bodyMedium,
                        ),
                      ],
                      if (!plan.isActive) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: AppButton.text(
                            label: _isActivating ? 'Ativando…' : 'Tornar ativo',
                            onPressed:
                                _isActivating ? null : () => _activatePlan(plan),
                          ),
                        ),
                      ],
                      const SizedBox(height: 28),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'O baralho',
                              style: context.textTheme.titleLarge,
                            ),
                          ),
                          Text(
                            pluralize(
                              orderedWorkouts.length,
                              'ficha',
                              'fichas',
                            ),
                            style: context.textTheme.bodySmall?.copyWith(
                              color: colors.textSecondary,
                              fontFeatures: AppTypography.tabularFeatures,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (orderedWorkouts.isEmpty) ...[
                        const LiftrBlankFiche(
                          title: 'Nenhuma ficha ainda',
                          description:
                              'Adicione a primeira ficha para montar o baralho deste programa.',
                        ),
                        const LiftrBlankFicheDeck(),
                      ] else
                        _PlanOverlappingDeck(
                          planId: plan.id,
                          workouts: orderedWorkouts,
                          colorOverrides: colorOverrides,
                        ),
                      const SizedBox(height: 20),
                      AppButton.secondary(
                        label: 'Nova ficha',
                        liftrIcon: LiftrIconName.plus,
                        onPressed: () =>
                            context.push('/training/${plan.id}/add-workout'),
                      ),
                      const SizedBox(height: 32),
                      WeeklyMuscleVolumeCard(plan: plan),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PlanOverlappingDeck extends StatelessWidget {
  const _PlanOverlappingDeck({
    required this.planId,
    required this.workouts,
    required this.colorOverrides,
  });

  final String planId;
  final List<Workout> workouts;
  final Map<String, int> colorOverrides;

  @override
  Widget build(BuildContext context) {
    final scale = (MediaQuery.textScalerOf(context).scale(15) / 15).clamp(
      1.0,
      1.8,
    );
    final firstHeight = (96.0 * scale).roundToDouble();
    final lastHeight = (72.0 * scale).roundToDouble();
    final cardHeight = (70.0 * scale).roundToDouble();
    final step = cardHeight - 8;
    final firstTopGap = firstHeight - 8;
    final totalHeight = workouts.isEmpty
        ? 0.0
        : workouts.length == 1
        ? firstHeight
        : firstTopGap + step * (workouts.length - 2) + lastHeight;

    return SizedBox(
      height: totalHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var index = 0; index < workouts.length; index++)
            Positioned(
              top: index == 0 ? 0 : firstTopGap + step * (index - 1),
              left: 0,
              right: 0,
              height: index == 0
                  ? firstHeight
                  : index == workouts.length - 1
                  ? lastHeight
                  : cardHeight,
              child: _PlanDeckCard(
                order: index + 1,
                workout: workouts[index],
                color: resolveWorkoutCardColor(workouts[index], colorOverrides),
                isFirst: index == 0,
                onTap: () => context.push(
                  '/training/$planId/workout/${workouts[index].id}',
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PlanDeckCard extends StatelessWidget {
  const _PlanDeckCard({
    required this.order,
    required this.workout,
    required this.color,
    required this.isFirst,
    required this.onTap,
  });

  final int order;
  final Workout workout;
  final Color color;
  final bool isFirst;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final summary =
        '${pluralize(workout.totalExercisesCount, 'exercício', 'exercícios')}, ${pluralize(workout.totalWorkingSetsCount, 'série', 'séries')}${isFirst ? '. Próxima.' : ''}';
    return Semantics(
      button: true,
      label: 'Ficha $order, ${workout.name}, $summary',
      child: LiftrWorkoutCard(
        color: color,
        onTap: onTap,
        padding: EdgeInsets.fromLTRB(16, isFirst ? 16 : 8, 16, 8),
        child: Row(
          crossAxisAlignment: isFirst
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 24,
              child: Text(
                '$order',
                style: context.textTheme.displaySmall?.copyWith(
                  color: WorkoutCardPalette.ink,
                  fontWeight: FontWeight.w700,
                  fontFeatures: AppTypography.tabularFeatures,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    workout.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        (isFirst
                                ? context.textTheme.titleLarge
                                : context.textTheme.bodyLarge)
                            ?.copyWith(
                              color: WorkoutCardPalette.ink,
                              fontWeight: FontWeight.w700,
                            ),
                  ),
                  Text(
                    summary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: WorkoutCardPalette.secondaryInk,
                      fontFeatures: AppTypography.tabularFeatures,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const LiftrIcon(
              LiftrIconName.chevron,
              color: WorkoutCardPalette.secondaryInk,
            ),
          ],
        ),
      ),
    );
  }
}
