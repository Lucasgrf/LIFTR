import 'package:flutter/material.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/widgets/exercise_animation_assets.dart';

/// Bundled exercise animation with automatic still-frame preview for compact
/// lists and reduced-motion accessibility. Always displays a bundled GIF/WebP
/// demonstration and never falls back to vector SVG diagrams.
class ExerciseMovementPreview extends StatelessWidget {
  const ExerciseMovementPreview({
    super.key,
    required this.exerciseName,
    this.exercise,
    this.isCustom = false,
    this.size = 56,
    this.animate = false,
    this.excludeSemantics = false,
    this.borderRadius,
  });

  final String exerciseName;
  final Exercise? exercise;
  final bool isCustom;
  final double size;
  final bool animate;
  final bool excludeSemantics;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final isCustomExercise = isCustom || (exercise?.isCustom ?? false);
    final animationPath = exerciseAnimationAssetForName(
      exerciseName,
      exercise: exercise,
      isCustom: isCustomExercise,
    );
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final shouldAnimate = animate && !reduceMotion;
    final imagePath = shouldAnimate
        ? animationPath
        : exercisePreviewAssetFromAnimation(animationPath);
    final fallbackPath = shouldAnimate
        ? defaultExerciseAnimationAsset
        : exercisePreviewAssetFromAnimation(defaultExerciseAnimationAsset);

    final resolvedRadius =
        borderRadius ?? (size >= 96 ? radius.medium : radius.small);
    final inset = size >= 96 ? 6.0 : 2.0;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cachePx = shouldAnimate ? null : (size * dpr).round().clamp(32, 1024);

    final image = Image.asset(
      imagePath,
      width: size,
      height: size,
      cacheWidth: cachePx,
      cacheHeight: cachePx,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      errorBuilder: (context, error, stackTrace) => Image.asset(
        fallbackPath,
        width: size,
        height: size,
        cacheWidth: cachePx,
        cacheHeight: cachePx,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
      ),
    );

    final content = shouldAnimate ? RepaintBoundary(child: image) : image;

    final preview = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(resolvedRadius),
        border: Border.all(color: colors.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      padding: EdgeInsets.all(inset),
      child: Center(child: content),
    );

    if (excludeSemantics) {
      return ExcludeSemantics(child: preview);
    }

    return Semantics(
      image: true,
      label: shouldAnimate
          ? 'Demonstração animada: $exerciseName'
          : 'Ilustração: $exerciseName',
      child: preview,
    );
  }
}
