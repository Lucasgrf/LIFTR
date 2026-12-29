import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_spacing.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/set_row/tactile_stepper.dart';

/// Timed set row supporting both cardio (minutes) and isometric holds (seconds)
/// with an interactive live Start / Pause / Complete stopwatch anchored to
/// wall-clock time so locking the phone never drifts the duration.
class LoggedSetTimedRow extends StatefulWidget {
  const LoggedSetTimedRow({
    super.key,
    required this.setNumber,
    required this.isCardio,
    required this.isDone,
    required this.hasPendingEdit,
    required this.isSaving,
    required this.durationSeconds,
    required this.targetSeconds,
    required this.weightKg,
    required this.onDurationChanged,
    required this.onStepDuration,
    required this.onEditDurationDialog,
    required this.onCheckPressed,
    required this.onCompleteWithDuration,
    this.onLongPressCheck,
    this.completedActionsStrip,
  });

  final int setNumber;
  final bool isCardio;
  final bool isDone;
  final bool hasPendingEdit;
  final bool isSaving;
  final int durationSeconds;
  final int targetSeconds;
  final double weightKg;
  final ValueChanged<int> onDurationChanged;
  final ValueChanged<int> onStepDuration;
  final VoidCallback onEditDurationDialog;
  final VoidCallback onCheckPressed;
  final ValueChanged<int> onCompleteWithDuration;
  final VoidCallback? onLongPressCheck;
  final Widget? completedActionsStrip;

  @override
  State<LoggedSetTimedRow> createState() => _LoggedSetTimedRowState();
}

class _LoggedSetTimedRowState extends State<LoggedSetTimedRow>
    with WidgetsBindingObserver {
  Timer? _ticker;
  DateTime? _startedAt;
  int _accumulatedSeconds = 0;
  bool _targetAlertFired = false;

  bool get _isRunning => _startedAt != null;

  int get _liveElapsedSeconds {
    final runningAnchor = _startedAt;
    if (runningAnchor == null) return _accumulatedSeconds;
    final delta = DateTime.now().difference(runningAnchor).inSeconds;
    return _accumulatedSeconds + (delta < 0 ? 0 : delta);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isRunning && mounted) {
      setState(() {});
    }
  }

  void _startTimer() {
    HapticFeedback.selectionClick();
    _targetAlertFired =
        widget.targetSeconds > 0 && _accumulatedSeconds >= widget.targetSeconds;
    setState(() {
      _startedAt = DateTime.now();
    });
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_isRunning) return;
      final elapsed = _liveElapsedSeconds;
      if (!_targetAlertFired &&
          widget.targetSeconds > 0 &&
          elapsed >= widget.targetSeconds) {
        _targetAlertFired = true;
        HapticFeedback.heavyImpact();
      }
      setState(() {});
    });
  }

  void _pauseTimer() {
    HapticFeedback.selectionClick();
    final elapsed = _liveElapsedSeconds;
    _ticker?.cancel();
    _ticker = null;
    setState(() {
      _accumulatedSeconds = elapsed;
      _startedAt = null;
    });
    if (elapsed > 0) {
      widget.onDurationChanged(elapsed);
    }
  }

  void _resetTimer() {
    HapticFeedback.selectionClick();
    _ticker?.cancel();
    _ticker = null;
    setState(() {
      _accumulatedSeconds = 0;
      _startedAt = null;
      _targetAlertFired = false;
    });
  }

  void _finishWithTimer() {
    final elapsed = _liveElapsedSeconds;
    _ticker?.cancel();
    _ticker = null;
    setState(() {
      _startedAt = null;
      _accumulatedSeconds = 0;
      _targetAlertFired = false;
    });
    final finalSeconds = elapsed > 0 ? elapsed : widget.durationSeconds;
    HapticFeedback.mediumImpact();
    widget.onCompleteWithDuration(finalSeconds > 0 ? finalSeconds : 1);
  }

  String _formatClock(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final h = safe ~/ 3600;
    final m = (safe % 3600) ~/ 60;
    final s = safe % 60;
    if (h > 0) {
      return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String _valueDisplay() {
    if (widget.isCardio) {
      final mins = (widget.durationSeconds / 60).round();
      return '${mins > 0 ? mins : 1} min';
    }
    return '${widget.durationSeconds}s';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDone = widget.isDone;
    final hasLiveProgress = _isRunning || _accumulatedSeconds > 0;
    final elapsed = _liveElapsedSeconds;
    final targetReached =
        widget.targetSeconds > 0 && elapsed >= widget.targetSeconds;

    final badge = Semantics(
      label: widget.isCardio
          ? 'Bloco de cardio ${widget.setNumber}'
          : 'Série temporizada ${widget.setNumber}',
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isDone
              ? colors.primary.withValues(alpha: isDark ? 0.24 : 0.14)
              : colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(radius.small),
        ),
        child: widget.isCardio
            ? LiftrIcon(
                LiftrIconName.timer,
                size: 18,
                color: isDone ? colors.primary : colors.textSecondary,
              )
            : Text(
                '${widget.setNumber}',
                style: context.textTheme.labelMedium?.copyWith(
                  color: isDone ? colors.primary : colors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontFeatures: AppTypography.tabularFeatures,
                ),
              ),
      ),
    );

    final stepper = TactileStepper(
      valueText: _valueDisplay(),
      isPenInk: isDone,
      valueLabel: widget.isCardio
          ? 'Editar tempo de cardio: ${_valueDisplay()}'
          : 'Editar tempo da série: ${widget.durationSeconds} segundos',
      decrementLabel: widget.isCardio
          ? 'Diminuir tempo de cardio'
          : 'Diminuir tempo em 5 segundos',
      incrementLabel: widget.isCardio
          ? 'Aumentar tempo de cardio'
          : 'Aumentar tempo em 5 segundos',
      onDecrement: () => widget.onStepDuration(widget.isCardio ? -300 : -5),
      onIncrement: () => widget.onStepDuration(widget.isCardio ? 300 : 5),
      onTapValue: widget.onEditDurationDialog,
    );

    final checkButton = Semantics(
      label: isDone && !widget.hasPendingEdit
          ? (widget.isCardio
                ? 'Desfazer bloco de cardio ${widget.setNumber}'
                : 'Desfazer série ${widget.setNumber}')
          : (widget.isCardio
                ? 'Marcar bloco de cardio ${widget.setNumber} como concluído'
                : 'Marcar série ${widget.setNumber} como concluída'),
      button: true,
      selected: isDone,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.isSaving
              ? null
              : (hasLiveProgress ? _finishWithTimer : widget.onCheckPressed),
          onLongPress: isDone ? widget.onLongPressCheck : null,
          borderRadius: BorderRadius.circular(radius.medium),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Ink(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: isDone ? colors.primary : colors.textPrimary,
                  borderRadius: BorderRadius.circular(radius.full),
                ),
                child: widget.isSaving
                    ? Padding(
                        padding: EdgeInsets.all(context.appSpacing.space8),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: isDone ? colors.onPrimary : colors.background,
                        ),
                      )
                    : Center(
                        child: LiftrIcon(
                          LiftrIconName.check,
                          size: 20,
                          color: isDone ? colors.onPrimary : colors.background,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );

    final timerControls = Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (!isDone || hasLiveProgress)
          Semantics(
            button: true,
            label: _isRunning
                ? 'Pausar temporizador da série ${widget.setNumber}'
                : 'Iniciar temporizador da série ${widget.setNumber}',
            child: Material(
              color: _isRunning ? colors.primary : colors.textPrimary,
              borderRadius: BorderRadius.circular(radius.full),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _isRunning ? _pauseTimer : _startTimer,
                borderRadius: BorderRadius.circular(radius.full),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 88,
                    minHeight: 48,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        LiftrIcon(
                          _isRunning ? LiftrIconName.pause : LiftrIconName.play,
                          size: 16,
                          color: _isRunning
                              ? colors.onPrimary
                              : colors.background,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _isRunning
                              ? _formatClock(elapsed)
                              : hasLiveProgress
                              ? 'Retomar (${_formatClock(elapsed)})'
                              : 'Start',
                          style: context.textTheme.labelMedium?.copyWith(
                            color: _isRunning
                                ? colors.onPrimary
                                : colors.background,
                            fontWeight: FontWeight.w700,
                            fontFeatures: AppTypography.tabularFeatures,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (hasLiveProgress) ...[
          if (!_isRunning)
            Semantics(
              button: true,
              label: 'Concluir série com ${_formatClock(elapsed)}',
              child: Material(
                color: colors.primary,
                borderRadius: BorderRadius.circular(radius.full),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _finishWithTimer,
                  borderRadius: BorderRadius.circular(radius.full),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          'Concluir',
                          style: context.textTheme.labelSmall?.copyWith(
                            color: colors.onPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Zerar temporizador',
            onPressed: _resetTimer,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: LiftrIcon(
              LiftrIconName.refresh,
              size: 18,
              color: colors.textSecondary,
            ),
          ),
        ],
        if (hasLiveProgress && widget.targetSeconds > 0)
          Text(
            targetReached
                ? 'Meta atingida!'
                : 'Meta: ${_formatClock(widget.targetSeconds)}',
            style: context.textTheme.labelSmall?.copyWith(
              color: targetReached ? colors.primary : colors.textSecondary,
              fontWeight: targetReached ? FontWeight.w700 : FontWeight.w500,
              fontFeatures: AppTypography.tabularFeatures,
            ),
          ),
      ],
    );

    return Container(
      constraints: const BoxConstraints(minHeight: 58),
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: EdgeInsets.symmetric(
        horizontal: context.appSpacing.space8,
        vertical: context.appSpacing.space8,
      ),
      decoration: BoxDecoration(
        color: isDone
            ? colors.primary.withValues(alpha: isDark ? 0.14 : 0.08)
            : colors.background,
        borderRadius: BorderRadius.circular(radius.small),
        border: Border.all(
          color: _isRunning
              ? colors.primary
              : isDone
              ? colors.primary.withValues(alpha: 0.35)
              : colors.borderSubtle,
          width: _isRunning ? 1.5 : 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 272.0) {
                return Row(
                  children: [
                    badge,
                    AppSpacing.horizontalGap8,
                    Expanded(child: stepper),
                    AppSpacing.horizontalGap8,
                    checkButton,
                  ],
                );
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      badge,
                      AppSpacing.horizontalGap8,
                      Expanded(
                        child: Text(
                          widget.isCardio
                              ? 'Bloco ${widget.setNumber}'
                              : 'Série ${widget.setNumber}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.textTheme.labelMedium?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                      AppSpacing.horizontalGap8,
                      checkButton,
                    ],
                  ),
                  AppSpacing.verticalGap8,
                  stepper,
                ],
              );
            },
          ),
          AppSpacing.verticalGap8,
          timerControls,
          if (isDone && widget.completedActionsStrip != null)
            widget.completedActionsStrip!,
        ],
      ),
    );
  }
}
