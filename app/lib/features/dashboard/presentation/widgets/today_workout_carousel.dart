import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_motion.dart';
import 'package:personal_fitness_os/core/theme/workout_card_palette.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/widgets/today_workout_banner.dart';
import 'package:personal_fitness_os/features/training/domain/entities/training_plan.dart';
import 'package:personal_fitness_os/features/training/domain/entities/workout.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/workout_card_colors_provider.dart';

/// Infinite horizontal deck carousel for picking today's workout on Home.
///
/// Swiping left or right loops seamlessly across [workouts]; stopping on any
/// card immediately selects it for today and updates the primary CTA dock.
class TodayWorkoutCarousel extends StatefulWidget {
  const TodayWorkoutCarousel({
    super.key,
    required this.workouts,
    required this.selectedIndex,
    required this.activePlan,
    required this.colorOverrides,
    required this.isLoading,
    required this.onWorkoutSelected,
    this.onStartWorkout,
  });

  final List<Workout> workouts;
  final int selectedIndex;
  final TrainingPlan? activePlan;
  final Map<String, int> colorOverrides;
  final bool isLoading;
  final ValueChanged<Workout> onWorkoutSelected;
  final Future<void> Function(Workout? workout)? onStartWorkout;

  @override
  State<TodayWorkoutCarousel> createState() => _TodayWorkoutCarouselState();
}

class _TodayWorkoutCarouselState extends State<TodayWorkoutCarousel> {
  static const int _baseMultiplier = 1000;
  static const double _fallbackHeight = 340;

  PageController? _controller;
  double _viewportFraction = 0.88;
  late int _currentPage;
  late int _logicalIndex;
  late String _orderSignature;
  bool _isProgrammaticMove = false;
  final Map<String, double> _measuredHeights = {};

  String _signatureFor(List<Workout> workouts) =>
      workouts.map((w) => '${w.id}:${w.name}:${w.exercises.length}').join('|');

  int _basePageFor(int count, int logicalIndex) {
    if (count <= 0) return 0;
    return (_baseMultiplier * count) + (logicalIndex % count);
  }

  int _logicalForPage(int page, int count) {
    if (count <= 0) return 0;
    return ((page % count) + count) % count;
  }

  void _initController(double viewportFraction, int initialPage) {
    _controller?.dispose();
    _viewportFraction = viewportFraction;
    _currentPage = initialPage;
    _controller = PageController(
      initialPage: initialPage,
      viewportFraction: viewportFraction,
    );
  }

  @override
  void initState() {
    super.initState();
    _logicalIndex = widget.selectedIndex.clamp(
      0,
      math.max(0, widget.workouts.length - 1),
    );
    _orderSignature = _signatureFor(widget.workouts);
    _currentPage = _basePageFor(widget.workouts.length, _logicalIndex);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant TodayWorkoutCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final count = widget.workouts.length;
    if (count == 0) return;

    final nextSignature = _signatureFor(widget.workouts);
    final nextSelected = widget.selectedIndex.clamp(0, count - 1);

    // Prune stale measured heights when plan/workouts change.
    final validIds = widget.workouts.map((w) => w.id).toSet();
    _measuredHeights.removeWhere((id, _) => !validIds.contains(id));

    if (nextSignature != _orderSignature) {
      _orderSignature = nextSignature;
      _measuredHeights.clear();
      _logicalIndex = nextSelected;
      final targetPage = _basePageFor(count, nextSelected);
      _currentPage = targetPage;
      final controller = _controller;
      if (controller != null && controller.hasClients) {
        _isProgrammaticMove = true;
        controller.jumpToPage(targetPage);
        _isProgrammaticMove = false;
      }
      return;
    }

    if (nextSelected != _logicalIndex) {
      _animateToLogicalIndex(nextSelected);
    }
  }

  void _animateToLogicalIndex(int targetLogical) {
    final count = widget.workouts.length;
    if (count <= 0) return;
    final currentLogical = _logicalForPage(_currentPage, count);
    var delta = targetLogical - currentLogical;
    if (delta > count / 2) {
      delta -= count;
    } else if (delta < -count / 2) {
      delta += count;
    }
    final targetPage = _currentPage + delta;
    _logicalIndex = targetLogical;
    _currentPage = targetPage;

    final controller = _controller;
    if (controller == null || !controller.hasClients) return;

    final duration = context.appMotion.resolve(
      context,
      const Duration(milliseconds: 280),
    );
    _isProgrammaticMove = true;
    if (duration == Duration.zero) {
      controller.jumpToPage(targetPage);
      _isProgrammaticMove = false;
    } else {
      controller
          .animateToPage(
            targetPage,
            duration: duration,
            curve: context.appMotion.curveStandard,
          )
          .whenComplete(() {
            _isProgrammaticMove = false;
          });
    }
  }

  void _handlePageChanged(int page) {
    final count = widget.workouts.length;
    if (count <= 0) return;
    _currentPage = page;
    final nextLogical = _logicalForPage(page, count);
    if (nextLogical == _logicalIndex) return;

    setState(() => _logicalIndex = nextLogical);
    if (!_isProgrammaticMove) {
      HapticFeedback.selectionClick();
    }
    widget.onWorkoutSelected(widget.workouts[nextLogical]);
  }

  void _recordCardHeight(String workoutId, double height) {
    if (!mounted || height <= 0) return;
    final previous = _measuredHeights[workoutId];
    if (previous != null && (previous - height).abs() < 0.5) return;
    setState(() {
      _measuredHeights[workoutId] = height;
    });
  }

  double get _resolvedHeight {
    if (_measuredHeights.isEmpty) return _fallbackHeight;
    var maxHeight = 0.0;
    for (final h in _measuredHeights.values) {
      if (h > maxHeight) maxHeight = h;
    }
    return maxHeight > 0 ? maxHeight : _fallbackHeight;
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.workouts.length;
    if (count == 0) return const SizedBox.shrink();

    final screenWidth = MediaQuery.sizeOf(context).width;
    final effectiveWidth = math.min(screenWidth, 560.0);
    final desiredFraction = effectiveWidth <= 375 ? 0.90 : 0.88;

    if (_controller == null ||
        (_viewportFraction - desiredFraction).abs() > 0.001) {
      _initController(desiredFraction, _currentPage);
    }

    final controller = _controller!;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final carouselHeight = _resolvedHeight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Semantics(
              label:
                  'Carrossel de fichas do programa. Deslize para o lado para escolher o treino de hoje.',
              child: SizedBox(
                height: carouselHeight,
                child: PageView.builder(
                  controller: controller,
                  padEnds: true,
                  onPageChanged: _handlePageChanged,
                  itemBuilder: (context, pageIndex) {
                    final index = _logicalForPage(pageIndex, count);
                    final workout = widget.workouts[index];
                    final isCurrent = index == _logicalIndex;

                    final card = Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: OverflowBox(
                        minHeight: 0,
                        maxHeight: double.infinity,
                        alignment: Alignment.topCenter,
                        child: _HeightReporter(
                          onHeightChanged: (h) =>
                              _recordCardHeight(workout.id, h),
                          child: TodayWorkoutBanner(
                            todayWorkout: workout,
                            activePlan: widget.activePlan,
                            isLoading: widget.isLoading,
                            queuePosition: index + 1,
                            queueTotal: count,
                            isOutOfOrder: index > 0,
                            isFocused: isCurrent,
                            minHeight: _measuredHeights.isEmpty
                                ? null
                                : carouselHeight,
                            onStartWorkout: widget.onStartWorkout,
                          ),
                        ),
                      ),
                    );

                    if (reducedMotion) {
                      return Opacity(opacity: isCurrent ? 1.0 : 0.78, child: card);
                    }

                    return AnimatedBuilder(
                      animation: controller,
                      child: card,
                      builder: (context, child) {
                        var distance = (pageIndex - _currentPage)
                            .abs()
                            .toDouble();
                        if (controller.hasClients &&
                            controller.position.haveDimensions) {
                          final current =
                              controller.page ?? _currentPage.toDouble();
                          distance = (pageIndex - current).abs();
                        }
                        final t = (1.0 - distance.clamp(0.0, 1.0));
                        final scale = 0.96 + (0.04 * t);
                        final opacity = 0.76 + (0.24 * t);
                        return Opacity(
                          opacity: opacity,
                          child: Transform.scale(
                            scale: scale,
                            alignment: Alignment.center,
                            child: child,
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        _DeckIndicatorBar(
          workouts: widget.workouts,
          selectedIndex: _logicalIndex,
          colorOverrides: widget.colorOverrides,
          onSelectIndex: (index) {
            if (index == _logicalIndex) return;
            HapticFeedback.selectionClick();
            _animateToLogicalIndex(index);
            widget.onWorkoutSelected(widget.workouts[index]);
          },
        ),
      ],
    );
  }
}

class _DeckIndicatorBar extends StatelessWidget {
  const _DeckIndicatorBar({
    required this.workouts,
    required this.selectedIndex,
    required this.colorOverrides,
    required this.onSelectIndex,
  });

  final List<Workout> workouts;
  final int selectedIndex;
  final Map<String, int> colorOverrides;
  final ValueChanged<int> onSelectIndex;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final duration = context.appMotion.resolve(
      context,
      const Duration(milliseconds: 200),
    );

    return Center(
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 2,
        children: [
          for (var i = 0; i < workouts.length; i++)
            Builder(
              builder: (context) {
                final workout = workouts[i];
                final isSelected = i == selectedIndex;
                final cardColor = resolveWorkoutCardColor(
                  workout,
                  colorOverrides,
                );
                return Semantics(
                  button: true,
                  selected: isSelected,
                  label:
                      'Selecionar ${workout.name}, ficha ${i + 1} de ${workouts.length}',
                  child: InkWell(
                    onTap: () => onSelectIndex(i),
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(
                        child: AnimatedContainer(
                          duration: duration,
                          curve: context.appMotion.curveStandard,
                          width: isSelected ? 30 : 14,
                          height: 8,
                          decoration: BoxDecoration(
                            color: cardColor,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: isSelected
                                  ? colors.textPrimary
                                  : WorkoutCardPalette.ink.withValues(
                                      alpha: 0.22,
                                    ),
                              width: isSelected ? 1.5 : 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _HeightReporter extends SingleChildRenderObjectWidget {
  const _HeightReporter({required this.onHeightChanged, super.child});

  final ValueChanged<double> onHeightChanged;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeightReporter(onHeightChanged);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderHeightReporter renderObject,
  ) {
    renderObject.onHeightChanged = onHeightChanged;
  }
}

class _RenderHeightReporter extends RenderProxyBox {
  _RenderHeightReporter(this.onHeightChanged);

  ValueChanged<double> onHeightChanged;
  double? _lastHeight;

  @override
  void performLayout() {
    super.performLayout();
    final currentHeight = child?.size.height;
    if (currentHeight != null &&
        (_lastHeight == null || (_lastHeight! - currentHeight).abs() >= 0.5)) {
      _lastHeight = currentHeight;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        onHeightChanged(currentHeight);
      });
    }
  }
}
