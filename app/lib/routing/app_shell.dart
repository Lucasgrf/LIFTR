import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/constants/app_config.dart';
import 'package:personal_fitness_os/core/demo/demo_data_service.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/network/connectivity_providers.dart';
import 'package:personal_fitness_os/core/storage/shared_preferences_provider.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/theme/workout_card_palette.dart';
import 'package:personal_fitness_os/core/update/app_update_providers.dart';
import 'package:personal_fitness_os/core/update/app_update_widgets.dart';
import 'package:personal_fitness_os/core/widgets/demo_banner_widget.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/offline_banner_widget.dart';
import 'package:personal_fitness_os/features/body/presentation/providers/weight_providers.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/providers/exercise_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/settings/presentation/providers/settings_providers.dart';
import 'package:personal_fitness_os/features/training/domain/entities/training_plan.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/workout_card_colors_provider.dart';
import 'package:personal_fitness_os/features/weekly_comparison/presentation/providers/weekly_comparison_providers.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/session_elapsed_text.dart';

class AppShell extends ConsumerStatefulWidget {
  final StatefulNavigationShell navigationShell;
  final bool showNavigationBar;

  const AppShell({
    super.key,
    required this.navigationShell,
    this.showNavigationBar = true,
  });

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  bool _bannerDismissed = false;
  bool _isResettingDemo = false;
  DateTime? _lastResumeRefreshAt;
  final Map<int, DateTime> _lastTabRefreshAt = <int, DateTime>{};

  static const _resumeRefreshCooldown = Duration(seconds: 10);
  static const _tabRefreshCooldown = Duration(seconds: 15);

  static const _destinations =
      <({String label, LiftrIconName icon, LiftrIconName activeIcon})>[
        (
          label: 'Hoje',
          icon: LiftrIconName.today,
          activeIcon: LiftrIconName.todayFilled,
        ),
        (
          label: 'Treino',
          icon: LiftrIconName.training,
          activeIcon: LiftrIconName.trainingFilled,
        ),
        (
          label: 'Progresso',
          icon: LiftrIconName.progress,
          activeIcon: LiftrIconName.progressFilled,
        ),
      ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || AppConfig.isDemoMode || kIsWeb) return;
      final isOffline = ref.read(isOfflineModeProvider);
      final hasActiveSession =
          ref.read(sessionLocalDataSourceProvider)?.getActiveSession() != null;
      unawaited(
        ref
            .read(appUpdateProvider.notifier)
            .checkSilentlyIfDue(
              isOffline: isOffline,
              hasActiveSession: hasActiveSession,
            ),
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    final now = DateTime.now();
    if (_lastResumeRefreshAt != null &&
        now.difference(_lastResumeRefreshAt!) < _resumeRefreshCooldown) {
      return;
    }
    _lastResumeRefreshAt = now;
    _refreshAllSilently();
  }

  void _refreshAllSilently() {
    if (AppConfig.isDemoMode) return;
    ref.invalidate(dashboardDataProvider);
    ref.invalidate(trainingPlansStateProvider);
    ref.invalidate(historyListProvider);
    ref.invalidate(currentWeekSummaryProvider);
    ref.invalidate(weightHistoryProvider);
    ref.invalidate(weightStatsProvider);
  }

  void _refreshBranchIfStale(int index) {
    if (AppConfig.isDemoMode) return;
    final now = DateTime.now();
    final last = _lastTabRefreshAt[index];
    if (last != null && now.difference(last) < _tabRefreshCooldown) {
      return;
    }
    _lastTabRefreshAt[index] = now;
    switch (index) {
      case 0:
        ref.invalidate(dashboardDataProvider);
        ref.invalidate(currentWeekSummaryProvider);
        break;
      case 1:
        ref.invalidate(trainingPlansStateProvider);
        break;
      case 2:
        ref.invalidate(historyListProvider);
        ref.invalidate(weightHistoryProvider);
        ref.invalidate(weightStatsProvider);
        break;
    }
  }

  Future<void> _resetDemoData() async {
    if (_isResettingDemo) return;
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs == null) return;
    setState(() => _isResettingDemo = true);
    try {
      await DemoDataService.ensureSeeded(prefs, force: true);
      ref.invalidate(userSettingsProvider);
      ref.invalidate(trainingPlansStateProvider);
      ref.invalidate(exerciseListStateProvider);
      ref.invalidate(dashboardDataProvider);
      ref.invalidate(historyListProvider);
      ref.invalidate(weightHistoryProvider);
      ref.invalidate(weightStatsProvider);
      ref.invalidate(weeklyComparisonProvider);
      ref.invalidate(currentWeekSummaryProvider);
      if (mounted) {
        context.showSnackBar('Dados da demo restaurados.');
      }
    } finally {
      if (mounted) setState(() => _isResettingDemo = false);
    }
  }

  void _goBranch(int index) {
    HapticFeedback.selectionClick();
    _refreshBranchIfStale(index);
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    ref.watch(sessionAutoSyncProvider);
    final isOfflineMode = ref.watch(isOfflineModeProvider);
    final pendingCount = ref.watch(pendingSyncCountProvider);
    final updateState = ref.watch(appUpdateProvider);
    final activeSession = ref.watch(
      dashboardDataProvider.select((async) => async.asData?.value.activeSession),
    );
    final plans =
        ref.watch(trainingPlansStateProvider).asData?.value ??
        const <TrainingPlan>[];
    final colorOverrides = ref.watch(workoutCardColorsProvider);
    final restState = ref.watch(restTimerNotifierProvider);

    ref.listen<bool>(isOfflineModeProvider, (previous, next) {
      if (next && previous != next && _bannerDismissed) {
        setState(() => _bannerDismissed = false);
      }
    });

    final showOfflineBanner = isOfflineMode && !_bannerDismissed;
    final showUpdateBanner = !isOfflineMode && updateState.shouldShowBanner;
    final selectedIndex = widget.navigationShell.currentIndex;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (AppConfig.isDemoMode)
              DemoBannerWidget(
                isResetting: _isResettingDemo,
                onReset: _resetDemoData,
              ),
            if (showOfflineBanner)
              OfflineBannerWidget(
                pendingChangesCount: pendingCount,
                onDismiss: () => setState(() => _bannerDismissed = true),
              ),
            if (showUpdateBanner)
              AppUpdateBanner(
                updateInfo: updateState.availableUpdate!,
                onUpdateTap: () => showAppUpdateSheet(context),
                onDismiss: () =>
                    ref.read(appUpdateProvider.notifier).dismissBanner(),
              ),
            Expanded(child: widget.navigationShell),
          ],
        ),
      ),
      bottomNavigationBar: widget.showNavigationBar
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (activeSession != null)
                  _ActiveSessionMiniBar(
                    session: activeSession,
                    fichaColor: resolveWorkoutCardColorById(
                      workoutId: activeSession.workoutId,
                      workoutName: activeSession.workoutName,
                      plans: plans,
                      overrides: colorOverrides,
                    ),
                    restRemainingLabel: restState.isVisible &&
                            !restState.isCompleted
                        ? restState.formattedRemaining
                        : null,
                    onTap: () => context.push('/session/${activeSession.id}'),
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.background,
                    border: Border(top: BorderSide(color: colors.divider)),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                      child: Row(
                        children: List.generate(_destinations.length, (index) {
                          final item = _destinations[index];
                          final isSelected = selectedIndex == index;
                          final fg = isSelected
                              ? colors.textPrimary
                              : colors.textSecondary;

                          return Expanded(
                            child: Semantics(
                              label: item.label,
                              selected: isSelected,
                              button: true,
                              child: InkWell(
                                borderRadius:
                                    BorderRadius.circular(radius.medium),
                                onTap: () => _goBranch(index),
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 8),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      LiftrIcon(
                                        isSelected
                                            ? item.activeIcon
                                            : item.icon,
                                        color: fg,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        item.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.textTheme.labelSmall
                                            ?.copyWith(
                                              color: fg,
                                              fontWeight: isSelected
                                                  ? FontWeight.w600
                                                  : FontWeight.w500,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                ),
              ],
            )
          : null,
    );
  }
}

class _ActiveSessionMiniBar extends StatelessWidget {
  const _ActiveSessionMiniBar({
    required this.session,
    required this.fichaColor,
    required this.onTap,
    this.restRemainingLabel,
  });

  final WorkoutSession session;
  final Color fichaColor;
  final VoidCallback onTap;
  final String? restRemainingLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;

    return Semantics(
      button: true,
      label: 'Retomar treino ativo: ${session.workoutName}',
      child: Material(
        color: colors.surfaceSubtle,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: colors.divider)),
          ),
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: fichaColor,
                        borderRadius: BorderRadius.circular(3),
                        border: Border.all(
                          color: WorkoutCardPalette.ink.withValues(alpha: 0.25),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            session.workoutName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.labelMedium?.copyWith(
                              color: colors.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Row(
                            children: [
                              SessionElapsedText(
                                startedAt: session.startedAt,
                                style: context.textTheme.labelSmall?.copyWith(
                                  color: colors.textSecondary,
                                  fontFeatures: AppTypography.tabularFeatures,
                                ),
                              ),
                              Flexible(
                                child: Text(
                                  ' · Em andamento',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (restRemainingLabel != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(radius.full),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            LiftrIcon(
                              LiftrIconName.timer,
                              size: 14,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              restRemainingLabel!,
                              style: context.textTheme.labelSmall?.copyWith(
                                color: colors.primary,
                                fontWeight: FontWeight.w700,
                                fontFeatures: AppTypography.tabularFeatures,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    LiftrIcon(
                      LiftrIconName.chevronUp,
                      size: 20,
                      color: colors.textPrimary,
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
