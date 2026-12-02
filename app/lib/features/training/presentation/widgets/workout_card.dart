import 'package:flutter/material.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/theme/workout_card_palette.dart';
import 'package:personal_fitness_os/core/utils/pt_br_copy_utils.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_workout_card.dart';
import 'package:personal_fitness_os/features/training/domain/entities/workout.dart';

/// A colored ficha used wherever the program is shown outside its queue.
class WorkoutCard extends StatelessWidget {
  const WorkoutCard({
    required this.workout,
    this.cardColor,
    this.orderNumber,
    this.onTap,
    super.key,
  });

  final Workout workout;
  final Color? cardColor;
  final int? orderNumber;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = cardColor ?? WorkoutCardPalette.forIndex(workout.sortOrder);
    final displayOrder = orderNumber ?? (workout.sortOrder + 1);
    final sets = workout.totalWorkingSetsCount;
    final summary =
        '${pluralize(workout.totalExercisesCount, 'exercício', 'exercícios')}, ${pluralize(sets, 'série', 'séries')}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: onTap != null,
        label: 'Ficha $displayOrder, ${workout.name}, $summary',
        child: LiftrWorkoutCard(
          color: color,
          onTap: onTap,
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  '$displayOrder',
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
                  children: [
                    Text(
                      workout.name,
                      style: context.textTheme.titleMedium?.copyWith(
                        color: WorkoutCardPalette.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: WorkoutCardPalette.secondaryInk,
                        fontFeatures: AppTypography.tabularFeatures,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              const LiftrIcon(
                LiftrIconName.chevron,
                color: WorkoutCardPalette.secondaryInk,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
