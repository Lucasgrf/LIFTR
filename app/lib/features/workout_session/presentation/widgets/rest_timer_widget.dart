import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_motion.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/theme/fitness_colors.dart';
import 'package:personal_fitness_os/core/widgets/liftr_eyebrow.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_progress_bar.dart';
import 'package:personal_fitness_os/features/settings/presentation/providers/settings_providers.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';

/// Shared [TapRegion.groupId] between an expanded set row and the rest timer
/// so tapping rest-timer controls never collapses the active set row.
const Object kExpandedSetTapGroup = 'liftr_expanded_set_tap_group';

class RestTimerWidget extends ConsumerStatefulWidget {
  const RestTimerWidget({
    super.key,
    this.stepSeconds = 30,
  });

  final int stepSeconds;

  @override
  ConsumerState<RestTimerWidget> createState() => _RestTimerWidgetState();
}

class _RestTimerWidgetState extends ConsumerState<RestTimerWidget>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final notifier = ref.read(restTimerNotifierProvider.notifier);
      notifier.syncWithNativeState();
      notifier.syncWithClock();
    }
  }

  @override
  Widget build(BuildContext context) {
    final stepSeconds = widget.stepSeconds;
    ref.listen<RestTimerState>(restTimerNotifierProvider, (previous, next) {
      if (previous != null &&
          !previous.isCompleted &&
          next.isCompleted &&
          !next.completedInBackground &&
          ref.read(userSettingsProvider).restTimerVibrationEnabled) {
        HapticFeedback.heavyImpact();
      }
    });

    final timerState = ref.watch(restTimerNotifierProvider);
    if (!timerState.isVisible) {
      return const SizedBox.shrink();
    }

    final colors = context.appColors;
    final radius = context.appRadius;
    final fitnessColors = context.fitnessColors;
    final motion = context.appMotion;
    final notifier = ref.read(restTimerNotifierProvider.notifier);

    final isCompleted = timerState.isCompleted;
    final isPaused = timerState.isPaused;
    final isMinimized = timerState.isMinimized;
    final remainingRatio = isCompleted
        ? 1.0
        : (timerState.totalSeconds > 0
            ? (timerState.remainingSeconds / timerState.totalSeconds)
                .clamp(0.0, 1.0)
            : 0.0);

    final statusLabel = isCompleted
        ? 'Descanso concluído'
        : isPaused
            ? 'Pausado'
            : 'Descanso';
    final statusColor = isCompleted
        ? fitnessColors.progressUp
        : isPaused
            ? colors.textTertiary
            : colors.primary;

    final progressColor = isCompleted
        ? fitnessColors.progressUp
        : isPaused
            ? colors.textTertiary
            : colors.primary;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.05, end: 1.0),
      duration: motion.resolve(context, motion.standard),
      curve: motion.curveStandard,
      builder: (context, anim, child) {
        return Opacity(
          opacity: anim,
          child: Transform.translate(
            offset: Offset(0, (1.0 - anim) * 16),
            child: child,
          ),
        );
      },
      child: AnimatedSize(
        duration: motion.resolve(context, motion.fast),
        curve: motion.curveStandard,
        alignment: Alignment.bottomCenter,
        child: isMinimized
            ? TapRegion(
                groupId: kExpandedSetTapGroup,
                child: _MinimizedFooterTimer(
                  timerState: timerState,
                  isCompleted: isCompleted,
                  isPaused: isPaused,
                  remainingRatio: remainingRatio,
                  statusColor: statusColor,
                  progressColor: progressColor,
                  onTogglePause: () {
                    HapticFeedback.selectionClick();
                    notifier.togglePauseResume();
                  },
                  onDismissCompleted: () {
                    HapticFeedback.lightImpact();
                    notifier.dismissCompleted();
                  },
                  onExpand: () {
                    HapticFeedback.selectionClick();
                    notifier.expand();
                  },
                ),
              )
            : TapRegion(
                groupId: kExpandedSetTapGroup,
                child: Semantics(
                  container: true,
                  explicitChildNodes: true,
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    decoration: BoxDecoration(
                      color: colors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(radius.xl),
                      border: Border.all(color: colors.border),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(radius.xl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LiftrProgressBar(
                            progress: remainingRatio,
                            height: 2,
                            color: progressColor,
                            trackColor: colors.divider,
                            borderRadius: 0,
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 10, 12),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          LiftrEyebrow(
                                            statusLabel,
                                            color: statusColor,
                                          ),
                                          if (timerState.exerciseName !=
                                              null) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              timerState.exerciseName!,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: context
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                color: colors.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(maxWidth: 108),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerRight,
                                        child: Text(
                                          isCompleted
                                              ? '00:00'
                                              : timerState.formattedRemaining,
                                          maxLines: 1,
                                          softWrap: false,
                                          style: context.textTheme.displayMedium
                                              ?.copyWith(
                                            fontSize: 28,
                                            height: 1.05,
                                            color: isCompleted
                                                ? fitnessColors.progressUp
                                                : colors.textPrimary,
                                            fontFeatures:
                                                AppTypography.tabularFeatures,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Semantics(
                                      label: 'Minimizar cronômetro para o rodapé',
                                      button: true,
                                      child: IconButton(
                                        onPressed: () {
                                          HapticFeedback.selectionClick();
                                          notifier.minimize();
                                        },
                                        constraints: const BoxConstraints(
                                          minWidth: 48,
                                          minHeight: 48,
                                        ),
                                        tooltip: 'Minimizar cronômetro',
                                        icon: LiftrIcon(
                                          LiftrIconName.chevronDown,
                                          size: 20,
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: isCompleted
                                      ? Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                'Pronto para a próxima série',
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: context
                                                    .textTheme
                                                    .labelMedium
                                                    ?.copyWith(
                                                  color: colors.textSecondary,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            _TimerActionChip(
                                              label: 'OK',
                                              semanticLabel:
                                                  'Fechar aviso de descanso concluído',
                                              isPrimary: true,
                                              onTap: () {
                                                HapticFeedback.lightImpact();
                                                notifier.dismissCompleted();
                                              },
                                            ),
                                          ],
                                        )
                                      : Wrap(
                                          alignment:
                                              WrapAlignment.spaceBetween,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: [
                                            _TimerActionChip(
                                              label: '-${stepSeconds}s',
                                              semanticLabel:
                                                  'Diminuir descanso em $stepSeconds segundos',
                                              onTap: () {
                                                HapticFeedback.selectionClick();
                                                notifier
                                                    .addSeconds(-stepSeconds);
                                              },
                                            ),
                                            _TimerIconActionChip(
                                              icon: isPaused
                                                  ? LiftrIconName.play
                                                  : LiftrIconName.pause,
                                              semanticLabel: isPaused
                                                  ? 'Retomar descanso'
                                                  : 'Pausar descanso',
                                              onTap: () {
                                                HapticFeedback.selectionClick();
                                                notifier.togglePauseResume();
                                              },
                                            ),
                                            _TimerActionChip(
                                              label: '+${stepSeconds}s',
                                              semanticLabel:
                                                  'Aumentar descanso em $stepSeconds segundos',
                                              onTap: () {
                                                HapticFeedback.selectionClick();
                                                notifier
                                                    .addSeconds(stepSeconds);
                                              },
                                            ),
                                            _TimerActionChip(
                                              label: 'Pular',
                                              semanticLabel: 'Pular descanso',
                                              isPrimary: true,
                                              onTap: () {
                                                HapticFeedback.lightImpact();
                                                notifier.stop();
                                              },
                                            ),
                                          ],
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _MinimizedFooterTimer extends StatelessWidget {
  const _MinimizedFooterTimer({
    required this.timerState,
    required this.isCompleted,
    required this.isPaused,
    required this.remainingRatio,
    required this.statusColor,
    required this.progressColor,
    required this.onTogglePause,
    required this.onDismissCompleted,
    required this.onExpand,
  });

  final RestTimerState timerState;
  final bool isCompleted;
  final bool isPaused;
  final double remainingRatio;
  final Color statusColor;
  final Color progressColor;
  final VoidCallback onTogglePause;
  final VoidCallback onDismissCompleted;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final fitnessColors = context.fitnessColors;
    final radius = context.appRadius;

    return Semantics(
      container: true,
      label: isCompleted
          ? 'Descanso concluído'
          : 'Descanso minimizado: ${timerState.formattedRemaining}',
      child: Material(
        color: colors.surfaceSubtle,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: colors.divider, width: 1),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LiftrProgressBar(
                progress: remainingRatio,
                height: 2,
                color: progressColor,
                trackColor: colors.divider,
                borderRadius: 0,
              ),
              InkWell(
                onTap: onExpand,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 54),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        LiftrIcon(
                          LiftrIconName.timer,
                          size: 18,
                          color: statusColor,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isCompleted ? '00:00' : timerState.formattedRemaining,
                          style: context.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: isCompleted
                                ? fitnessColors.progressUp
                                : colors.textPrimary,
                            fontFeatures: AppTypography.tabularFeatures,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isCompleted
                                ? 'Descanso concluído'
                                : (timerState.exerciseName ?? 'Descanso'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.labelSmall?.copyWith(
                              color: isCompleted
                                  ? fitnessColors.progressUp
                                  : colors.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        if (isCompleted)
                          _TimerActionChip(
                            label: 'OK',
                            semanticLabel: 'Fechar aviso de descanso concluído',
                            isPrimary: true,
                            onTap: onDismissCompleted,
                          )
                        else
                          Semantics(
                            label: isPaused
                                ? 'Retomar descanso'
                                : 'Pausar descanso',
                            button: true,
                            child: IconButton(
                              tooltip: isPaused
                                  ? 'Retomar descanso'
                                  : 'Pausar descanso',
                              onPressed: onTogglePause,
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              icon: LiftrIcon(
                                isPaused
                                    ? LiftrIconName.play
                                    : LiftrIconName.pause,
                                color: colors.textPrimary,
                                size: 20,
                              ),
                            ),
                          ),
                        Semantics(
                          label: 'Expandir cronômetro de descanso',
                          button: true,
                          child: InkWell(
                            onTap: onExpand,
                            borderRadius: BorderRadius.circular(radius.small),
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: Center(
                                child: LiftrIcon(
                                  LiftrIconName.chevronUp,
                                  size: 20,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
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

class _TimerActionChip extends StatelessWidget {
  const _TimerActionChip({
    required this.label,
    required this.semanticLabel,
    required this.onTap,
    this.isPrimary = false,
  });

  final String label;
  final String semanticLabel;
  final VoidCallback onTap;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Semantics(
      label: semanticLabel,
      button: true,
      child: Material(
        color: isPrimary ? colors.textPrimary : colors.background,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: context.textTheme.labelMedium?.copyWith(
                    color:
                        isPrimary ? colors.background : colors.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontFeatures: AppTypography.tabularFeatures,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimerIconActionChip extends StatelessWidget {
  const _TimerIconActionChip({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
  });

  final LiftrIconName icon;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Semantics(
      label: semanticLabel,
      button: true,
      child: Material(
        color: colors.background,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: LiftrIcon(icon, size: 18, color: colors.textPrimary),
            ),
          ),
        ),
      ),
    );
  }
}
