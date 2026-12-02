import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:personal_fitness_os/features/training/presentation/widgets/import_plan_sheet.dart';
import 'package:personal_fitness_os/features/training/presentation/widgets/switch_program_sheet.dart';

class TrainingListScreen extends ConsumerWidget {
  const TrainingListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final plansAsync = ref.watch(trainingPlansStateProvider);
    ref.watch(workoutQueueProvider);
    final colorOverrides = ref.watch(workoutCardColorsProvider);

    Future<void> refreshPlans() async {
      final hadData = ref.read(trainingPlansStateProvider).hasValue;
      final failure = await ref
          .read(trainingPlansStateProvider.notifier)
          .refresh();
      if (failure != null && hadData && context.mounted) {
        final message = userFacingMessage(
          failure,
          stackTrace: failure.stackTrace,
          context: 'TrainingListScreen.refreshPlans',
        );
        context.showSnackBar('$message Mostrando dados salvos.');
      }
    }

    return Scaffold(
      backgroundColor: colors.background,
      body: plansAsync.when(
        loading: () => const LiftrScreenSkeleton(),
        error: (error, stack) => RefreshIndicator(
          color: colors.primary,
          onRefresh: refreshPlans,
          child: LayoutBuilder(
            builder: (context, constraints) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: ErrorStateWidget(
                    message: userFacingMessage(
                      error,
                      stackTrace: stack,
                      context: 'TrainingListScreen.build',
                    ),
                    safetyNote: offlineSafetyNoteFor(error),
                    onRetry: refreshPlans,
                  ),
                ),
              ],
            ),
          ),
        ),
        data: (plans) {
          if (plans.isEmpty) {
            return _NoProgramState(
              onCreate: () => context.push('/training/new'),
              onImport: () => ImportPlanSheet.show(context),
              onAi: () => context.push('/training/ai-generator'),
              onRefresh: refreshPlans,
            );
          }

          final activePlan =
              plans.where((plan) => plan.isActive).firstOrNull ?? plans.first;
          final orderedWorkouts = ref
              .read(workoutQueueProvider.notifier)
              .orderedWorkouts(activePlan.id, activePlan.workouts);

          return RefreshIndicator(
            color: colors.primary,
            onRefresh: refreshPlans,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(0, 32, 0, 36),
              children: [
                ResponsiveContainer(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Treino', style: context.textTheme.displayMedium),
                      const SizedBox(height: 4),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final planName = Text(
                            activePlan.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.bodyMedium?.copyWith(
                              color: colors.textSecondary,
                            ),
                          );
                          final switchButton = TextButton(
                            onPressed: () =>
                                SwitchProgramSheet.show(context, plans: plans),
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              foregroundColor: colors.textPrimary,
                              padding: EdgeInsets.zero,
                              textStyle: context.textTheme.labelMedium
                                  ?.copyWith(
                                    decoration: TextDecoration.underline,
                                    decorationThickness: 1.5,
                                  ),
                            ),
                            child: const Text('Trocar programa'),
                          );

                          if (MediaQuery.textScalerOf(context).scale(14) >=
                              20) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                planName,
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: switchButton,
                                ),
                              ],
                            );
                          }

                          return Row(
                            children: [
                              Expanded(child: planName),
                              switchButton,
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'O baralho',
                              style: context.textTheme.titleLarge,
                            ),
                          ),
                          Flexible(
                            child: Text(
                              'segure e arraste para reordenar',
                              textAlign: TextAlign.right,
                              style: context.textTheme.bodySmall?.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      if (orderedWorkouts.isEmpty)
                        const _EmptyQueue()
                      else
                        _WorkoutDeck(
                          plan: activePlan,
                          workouts: orderedWorkouts,
                          colorOverrides: colorOverrides,
                          onReorder: (oldIndex, newIndex) {
                            HapticFeedback.selectionClick();
                            ref
                                .read(workoutQueueProvider.notifier)
                                .reorder(
                                  activePlan.id,
                                  orderedWorkouts,
                                  oldIndex,
                                  newIndex,
                                );
                          },
                        ),
                      if (orderedWorkouts.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Cada treino ganha uma cor de papel quando entra no programa. Você pode trocar a cor na própria ficha.',
                          style: context.textTheme.bodyMedium?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: AppButton.secondary(
                              label: 'Nova ficha',
                              liftrIcon: LiftrIconName.plus,
                              compact: true,
                              onPressed: () => context.push(
                                '/training/${activePlan.id}/add-workout',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AppButton.secondary(
                              label: 'Compartilhar',
                              liftrIcon: LiftrIconName.share,
                              compact: true,
                              onPressed: () => ExportPlanSheet.show(
                                context,
                                plan: activePlan,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 16,
                        runSpacing: 4,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          AppButton.text(
                            label: 'Colar código de programa',
                            onPressed: () => ImportPlanSheet.show(context),
                          ),
                          AppButton.text(
                            label: 'Montar com IA',
                            onPressed: () =>
                                context.push('/training/ai-generator'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _NoProgramState extends StatelessWidget {
  const _NoProgramState({
    required this.onCreate,
    required this.onImport,
    required this.onAi,
    required this.onRefresh,
  });

  final VoidCallback onCreate;
  final VoidCallback onImport;
  final VoidCallback onAi;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return RefreshIndicator(
      color: colors.primary,
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(0, 32, 0, 36),
        children: [
          ResponsiveContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Treino', style: context.textTheme.displayMedium),
                const SizedBox(height: 8),
                Text(
                  'Nenhum programa ainda',
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 32),
                const LiftrBlankFiche(
                  title: 'Nenhuma ficha ainda',
                  description:
                      'Monte seu programa ou cole o código de um programa que alguém te mandou.',
                ),
                const LiftrBlankFicheDeck(),
                const SizedBox(height: 24),
                AppButton.primary(
                  label: 'Montar programa',
                  liftrIcon: LiftrIconName.plus,
                  onPressed: onCreate,
                ),
                const SizedBox(height: 8),
                AppButton.secondary(
                  label: 'Colar código de programa',
                  liftrIcon: LiftrIconName.copy,
                  onPressed: onImport,
                ),
                const SizedBox(height: 8),
                Center(
                  child: AppButton.text(
                    label: 'Montar treino com IA',
                    onPressed: onAi,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyQueue extends StatelessWidget {
  const _EmptyQueue();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LiftrBlankFiche(
        title: 'Nenhuma ficha no baralho',
        description:
            'Adicione uma ficha para começar a preencher o seu programa.',
      ),
      LiftrBlankFicheDeck(),
    ],
  );
}

class _WorkoutDeck extends StatelessWidget {
  const _WorkoutDeck({
    required this.plan,
    required this.workouts,
    required this.colorOverrides,
    required this.onReorder,
  });

  final TrainingPlan plan;
  final List<Workout> workouts;
  final Map<String, int> colorOverrides;
  final void Function(int oldIndex, int newIndex) onReorder;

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
        : firstTopGap +
              step * (workouts.length - 2) +
              lastHeight;

    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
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
                child: _WorkoutDeckCard(
                  index: index,
                  workout: workouts[index],
                  color: resolveWorkoutCardColor(
                    workouts[index],
                    colorOverrides,
                  ),
                  cardWidth: constraints.maxWidth,
                  cardHeight: index == 0
                      ? firstHeight
                      : index == workouts.length - 1
                      ? lastHeight
                      : cardHeight,
                  isFirst: index == 0,
                  onTap: () => context.push(
                    '/training/${plan.id}/workout/${workouts[index].id}',
                  ),
                  onReorder: onReorder,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WorkoutDeckCard extends StatelessWidget {
  const _WorkoutDeckCard({
    required this.index,
    required this.workout,
    required this.color,
    required this.cardWidth,
    required this.cardHeight,
    required this.isFirst,
    required this.onTap,
    required this.onReorder,
  });

  final int index;
  final Workout workout;
  final Color color;
  final double cardWidth;
  final double cardHeight;
  final bool isFirst;
  final VoidCallback onTap;
  final void Function(int oldIndex, int newIndex) onReorder;

  @override
  Widget build(BuildContext context) {
    final summary =
        '${pluralize(workout.exercises.length, 'exercício', 'exercícios')}, ${pluralize(workout.totalWorkingSetsCount, 'série', 'séries')}${isFirst ? '. Próxima.' : ''}';

    return DragTarget<int>(
      onAcceptWithDetails: (details) {
        if (details.data == index) return;
        final destination = details.data < index ? index + 1 : index;
        onReorder(details.data, destination);
      },
      builder: (context, candidates, rejects) => Semantics(
        label: 'Ficha ${index + 1}, ${workout.name}, $summary',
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
                  '${index + 1}',
                  style: context.textTheme.displaySmall?.copyWith(
                    color: WorkoutCardPalette.ink,
                    fontWeight: FontWeight.w700,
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
              LongPressDraggable<int>(
                data: index,
                delay: const Duration(milliseconds: 250),
                feedback: Material(
                  color: Colors.transparent,
                  child: SizedBox(
                    width: cardWidth,
                    height: cardHeight,
                    child: LiftrWorkoutCard(
                      color: color,
                      padding: EdgeInsets.fromLTRB(16, isFirst ? 16 : 8, 16, 8),
                      child: Text(
                        workout.name,
                        style: context.textTheme.titleLarge?.copyWith(
                          color: WorkoutCardPalette.ink,
                        ),
                      ),
                    ),
                  ),
                ),
                child: Semantics(
                  label: 'Segure e arraste para reordenar ${workout.name}',
                  button: true,
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: LiftrIcon(
                        LiftrIconName.reorder,
                        color: WorkoutCardPalette.secondaryInk.withValues(
                          alpha: .7,
                        ),
                      ),
                    ),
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
