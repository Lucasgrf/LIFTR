import 'package:flutter/material.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/widgets/exercise_animation_assets.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/widgets/exercise_diagram.dart';

/// Bundled exercise animation with a still-frame and biomechanical fallback.
class ExerciseMovementPreview extends StatelessWidget {
  const ExerciseMovementPreview({
    super.key,
    required this.exerciseName,
    this.exercise,
    this.isCustom = false,
    this.size = 56,
    this.animate = false,
    this.excludeSemantics = false,
  });

  final String exerciseName;
  final Exercise? exercise;
  final bool isCustom;
  final double size;
  final bool animate;
  final bool excludeSemantics;

  @override
  Widget build(BuildContext context) {
    final isCustom = this.isCustom || (exercise?.isCustom ?? false);
    final animationPath = exerciseAnimationAssetForName(
      exerciseName,
      isCustom: isCustom,
    );
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final imagePath = animationPath == null
        ? null
        : (animate && !reduceMotion
              ? animationPath
              : exercisePreviewAssetForName(
                  exerciseName,
                  isCustom: isCustom,
                ));

    Widget fallback() {
      final currentExercise = exercise;
      if (currentExercise == null) return const SizedBox.shrink();
      return ExerciseDiagram(
        exercise: currentExercise,
        size: size,
        showFrame: false,
        excludeSemantics: true,
      );
    }

    final Widget image = imagePath == null
        ? fallback()
        : Image.asset(
            imagePath,
            width: size,
            height: size,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            errorBuilder: (context, error, stackTrace) => fallback(),
          );

    final preview = SizedBox.square(
      dimension: size,
      child: Center(child: image),
    );

    if (excludeSemantics || imagePath == null) {
      return ExcludeSemantics(child: preview);
    }

    return Semantics(
      image: true,
      label: animate && !reduceMotion
          ? 'Demonstração animada: $exerciseName'
          : 'Ilustração: $exerciseName',
      child: preview,
    );
  }
}
