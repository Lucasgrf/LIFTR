import 'package:flutter/material.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_spacing.dart';
import 'package:shimmer/shimmer.dart';

class LoadingWidget extends StatelessWidget {
  const LoadingWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: 'Carregando',
      child: Center(
        child: CircularProgressIndicator(
          value: disableAnimations ? 0.75 : null,
          color: context.appColors.primary,
        ),
      ),
    );
  }
}

class LiftrShimmerBox extends StatelessWidget {
  const LiftrShimmerBox({
    super.key,
    this.width = double.infinity,
    required this.height,
    this.borderRadius,
  });

  final double width;
  final double height;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = borderRadius ?? context.appRadius.large;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final highlightColor =
        Color.lerp(colors.surfaceSubtle, colors.background, 0.5) ??
        colors.background;

    final box = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(radius),
      ),
    );

    if (disableAnimations) {
      return box;
    }

    return Shimmer.fromColors(
      baseColor: colors.surfaceSubtle,
      highlightColor: highlightColor,
      child: box,
    );
  }
}

class LiftrScreenSkeleton extends StatelessWidget {
  const LiftrScreenSkeleton({
    super.key,
    this.itemCount = 4,
    this.showHero = true,
  });

  final int itemCount;
  final bool showHero;

  @override
  Widget build(BuildContext context) {
    final radius = context.appRadius;
    final spacing = context.appSpacing;

    return Semantics(
      label: 'Carregando conteúdo',
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          spacing.space20,
          spacing.space12,
          spacing.space20,
          spacing.space32,
        ),
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showHero) ...[
              LiftrShimmerBox(height: 200, borderRadius: radius.small),
              AppSpacing.verticalGap24,
              LiftrShimmerBox(width: 140, height: 18, borderRadius: radius.small),
              AppSpacing.verticalGap12,
            ],
            ...List.generate(
              itemCount,
              (index) => Padding(
                padding: EdgeInsets.only(bottom: spacing.space12),
                child: LiftrShimmerBox(height: 68, borderRadius: radius.medium),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
