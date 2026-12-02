import 'package:flutter/material.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_motion.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';

/// Completion mark reserved for a finished workout card.
class LiftrCompletionStamp extends StatefulWidget {
  const LiftrCompletionStamp({
    super.key,
    required this.surfaceColor,
    this.date,
    this.animate = true,
    this.onTap,
  });

  final Color surfaceColor;
  final String? date;
  final bool animate;
  final VoidCallback? onTap;

  @override
  State<LiftrCompletionStamp> createState() => _LiftrCompletionStampState();
}

class _LiftrCompletionStampState extends State<LiftrCompletionStamp>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (!widget.animate || disableAnimations) {
      _controller.value = 1.0;
    } else {
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _replay() {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (!disableAnimations) {
      _controller.forward(from: 0.0);
    }
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final color = colors.stampInkOnCard(widget.surfaceColor, opacity: 0.9);
    final radius = context.appRadius;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final canReplay = widget.animate || widget.onTap != null;

    final stampBox = Container(
      decoration: BoxDecoration(
        border: Border.all(color: color, width: 2.5),
        borderRadius: BorderRadius.circular(radius.small),
      ),
      padding: const EdgeInsets.all(2),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: color, width: 1),
          borderRadius: BorderRadius.circular(radius.small - 2),
        ),
        padding: const EdgeInsets.fromLTRB(9, 6, 9, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'FEITO',
              style: TextStyle(
                color: color,
                fontSize: 28,
                height: 1.05,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.68,
              ),
            ),
            if (widget.date != null) ...[
              const SizedBox(height: 3),
              Text(
                widget.date!,
                style: TextStyle(
                  color: color,
                  fontSize: 13,
                  height: 1.45,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.04,
                  fontFeatures: AppTypography.tabularFeatures,
                ),
              ),
            ],
          ],
        ),
      ),
    );

    final animatedStamp = AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = disableAnimations
            ? 1.0
            : AppMotion.defaults.curveStandard.transform(_controller.value);
        final angle = -0.244346 + (0.244346 - 0.139626) * t;
        final scale = 1.5 - 0.5 * t;
        final opacity = t.clamp(0.0, 1.0);
        return Opacity(
          opacity: opacity,
          child: Transform.rotate(
            angle: angle,
            child: Transform.scale(scale: scale, child: child),
          ),
        );
      },
      child: stampBox,
    );

    final semanticLabel = widget.date == null
        ? 'Treino feito'
        : 'Treino feito em ${widget.date}';

    if (!canReplay) {
      return Semantics(label: semanticLabel, child: animatedStamp);
    }

    return Semantics(
      label: semanticLabel,
      hint: 'Toque para repetir o carimbo',
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _replay,
        child: animatedStamp,
      ),
    );
  }
}
