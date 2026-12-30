import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/extensions/date_extensions.dart';
import 'package:personal_fitness_os/core/network/connectivity_providers.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/theme/workout_card_palette.dart';
import 'package:personal_fitness_os/core/utils/duration_formatter.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/error_widget.dart';
import 'package:personal_fitness_os/core/widgets/liftr_completion_stamp.dart';
import 'package:personal_fitness_os/core/widgets/liftr_eyebrow.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/core/widgets/liftr_workout_card.dart';
import 'package:personal_fitness_os/core/widgets/loading_widget.dart';
import 'package:personal_fitness_os/core/widgets/offline_banner_widget.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/features/history/domain/services/muscle_volume_heatmap_service.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/anatomical_body_heatmap.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/workout_card_colors_provider.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/workout_queue_provider.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/session_exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/domain/services/personal_record_service.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/unilateral_load_provider.dart';

class SessionSummaryScreen extends ConsumerWidget {
  const SessionSummaryScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    ref.watch(sessionAutoSyncProvider);
    final sessionAsync = ref.watch(liveSessionDetailProvider(sessionId));
    final historyAsync = ref.watch(historyListProvider);
    final plans =
        ref.watch(trainingPlansStateProvider).asData?.value ?? const [];
    final colorOverrides = ref.watch(workoutCardColorsProvider);
    final perSideIds = ref.watch(unilateralLoadProvider);
    final offline = ref.watch(isOfflineModeProvider);
    final pendingCount = ref.watch(pendingSyncCountProvider);
    final router = GoRouter.maybeOf(context);
    final canPop = router?.canPop() ?? false;

    void handleBack() {
      if (router == null) {
        Navigator.maybeOf(context)?.maybePop();
        return;
      }
      if (router.canPop()) {
        router.pop();
      } else {
        router.go('/');
      }
    }

    return PopScope(
      canPop: router == null || canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          router?.go('/');
        }
      },
      child: Scaffold(
        backgroundColor: colors.background,
      body: sessionAsync.when(
        loading: () => const SafeArea(child: LiftrScreenSkeleton()),
        error: (error, stack) => ErrorStateWidget(
          message: userFacingMessage(
            error,
            stackTrace: stack,
            context: 'SessionSummaryScreen.build',
          ),
          safetyNote: offlineSafetyNoteFor(error),
          onRetry: () => ref.invalidate(liveSessionDetailProvider(sessionId)),
        ),
        data: (session) {
          final completedAt = session.completedAt ?? session.startedAt;
          final date = ptBrDateFormat(
            "EEEE, d 'de' MMMM",
          ).format(completedAt).replaceFirst('-feira', '');
          final titleDate = date[0].toUpperCase() + date.substring(1);
          final minutes = math.max(1, session.durationSeconds ~/ 60);
          final targetSets = session.exercises
              .where((exercise) => !exercise.isCardio)
              .fold<int>(0, (sum, exercise) => sum + exercise.targetSetsCount);
          final completedExercises = session.exercises
              .where((exercise) => exercise.sets.isNotEmpty)
              .toList();
          final notDoneExercises = session.exercises
              .where((exercise) => exercise.sets.isEmpty)
              .toList();
          final topExercises = completedExercises.take(5).toList();
          final remainingExercises = completedExercises.skip(5).toList();
          final plan = plans
              .where(
                (item) => item.workouts.any(
                  (workout) => workout.id == session.workoutId,
                ),
              )
              .firstOrNull;
          final queue = plan == null
              ? const []
              : ref
                    .read(workoutQueueProvider.notifier)
                    .orderedWorkouts(plan.id, plan.workouts);
          final queueIndex = queue.indexWhere(
            (workout) => workout.id == session.workoutId,
          );
          final orderLabel = plan == null
              ? 'Ficha'
              : 'Ficha ${queueIndex < 0 ? 1 : queueIndex + 1} de ${queue.length}';
          final cardColor = resolveWorkoutCardColorById(
            workoutId: session.workoutId,
            workoutName: session.workoutName,
            plans: plans,
            overrides: colorOverrides,
          );
          final previous = historyAsync.asData?.value
              .where(
                (item) =>
                    item.id != session.id &&
                    item.workoutId == session.workoutId &&
                    (item.completedAt ?? item.startedAt).isBefore(completedAt),
              )
              .firstOrNull;
          final comparison = previous == null
              ? 'Primeiro registro desta ficha.'
              : _comparison(session, previous, perSideIds);
          final sessionTotalVolumeKg =
              session.totalVolumeKgWithUnilateral(perSideIds);
          final sessionPrs = PersonalRecordService.evaluateSessionPrs(
            session: session,
            historySessions: historyAsync.asData?.value ?? const [],
            perSideExerciseIds: perSideIds,
          );
          final muscleReport = MuscleVolumeHeatmapService.computeForPeriod(
            sessions: const [],
            period: HeatmapPeriod.day,
            singleSession: session,
          );
          final secondaryMetrics = [
            if (session.perceivedExertion != null)
              'RPE médio ${session.perceivedExertion!.toStringAsFixed(1).replaceAll('.', ',')}',
            if (session.executionScore != null)
              'Execução ${session.executionScore}%',
          ];

          final syncCopy = offline
              ? 'Sem internet. O treino fica salvo no celular e sincroniza quando a conexão voltar.'
              : pendingCount == 0
              ? 'Salvo e sincronizado'
              : pendingCount == 1
              ? 'Sincronizando 1 alteração.'
              : 'Sincronizando $pendingCount alterações.';

          return SafeArea(
            child: Column(
              children: [
                if (offline)
                  OfflineBannerWidget(pendingChangesCount: pendingCount),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: ResponsiveContainer(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      children: [
                        Semantics(
                          label: 'Voltar',
                          button: true,
                          child: InkWell(
                            onTap: handleBack,
                            borderRadius: BorderRadius.circular(999),
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 10),
                                  child: LiftrIcon(
                                    LiftrIconName.back,
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            titleDate,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w500,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(0, 8, 0, 28),
                    children: [
                      ResponsiveContainer(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            LiftrWorkoutCard(
                              color: cardColor,
                              padding: const EdgeInsets.all(20),
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              orderLabel,
                                              style: _metaStyle(context),
                                            ),
                                          ),
                                          Text(
                                            '$minutes min',
                                            style: _metaStyle(context),
                                          ),
                                        ],
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          right: 76,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            const SizedBox(height: 12),
                                            Text(
                                              session.workoutName,
                                              style: context
                                                  .textTheme
                                                  .displayMedium
                                                  ?.copyWith(
                                                    fontSize: 40,
                                                    height: 1,
                                                    letterSpacing: -1.2,
                                                    color:
                                                        WorkoutCardPalette.ink,
                                                  ),
                                            ),
                                            const SizedBox(height: 8),
                                            Text.rich(
                                              TextSpan(
                                                style: context
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      color: WorkoutCardPalette
                                                          .ink,
                                                      fontFeatures:
                                                          AppTypography
                                                              .tabularFeatures,
                                                    ),
                                                children: [
                                                  TextSpan(
                                                    text:
                                                        '${session.totalWorkingSetsCount}${targetSets > 0 ? ' de $targetSets' : ''} séries. ',
                                                  ),
                                                  TextSpan(
                                                    text:
                                                        '${NumberFormat('#,##0', 'pt_BR').format(sessionTotalVolumeKg.round())} kg',
                                                    style: const TextStyle(
                                                      color: WorkoutCardPalette
                                                          .penInk,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                  const TextSpan(
                                                    text: ' no total.',
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      for (
                                        var index = 0;
                                        index < topExercises.length;
                                        index++
                                      )
                                        _SessionExerciseLine(
                                          exercise: topExercises[index],
                                          compact: index > 0,
                                          isPerSide: perSideIds.contains(
                                            topExercises[index].exerciseId,
                                          ),
                                        ),
                                      if (remainingExercises.isNotEmpty)
                                        _MoreExercisesRow(
                                          count: remainingExercises.length,
                                          exercises: remainingExercises,
                                          perSideIds: perSideIds,
                                        ),
                                      if (notDoneExercises.isNotEmpty)
                                        _NotDoneLine(
                                          exercises: notDoneExercises,
                                        ),
                                    ],
                                  ),
                                  Positioned(
                                    top: 0,
                                    right: -4,
                                    child: LiftrCompletionStamp(
                                      surfaceColor: cardColor,
                                      animate: true,
                                      date: ptBrDateFormat(
                                        'd MMM',
                                      ).format(completedAt).toUpperCase(),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 23),
                            if (sessionPrs.isNotEmpty) ...[
                              _SessionPrSummarySection(prs: sessionPrs),
                              const SizedBox(height: 18),
                            ],
                            if (muscleReport.trainedEntries.isNotEmpty) ...[
                              _SessionMuscleHeatmapSection(
                                report: muscleReport,
                              ),
                              const SizedBox(height: 18),
                            ],
                            Text(
                              comparison,
                              style: context.textTheme.bodyLarge?.copyWith(
                                color: colors.textPrimary,
                              ),
                            ),
                            if (session.perceivedExertion != null ||
                                session.executionScore != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                '${secondaryMetrics.join('. ')}.',
                                style: context.textTheme.bodyMedium?.copyWith(
                                  color: colors.textSecondary,
                                  fontFeatures: AppTypography.tabularFeatures,
                                ),
                              ),
                            ],
                            if (session.notes?.trim().isNotEmpty ?? false) ...[
                              const SizedBox(height: 16),
                              Text(
                                session.notes!.trim(),
                                style: context.textTheme.bodyMedium,
                              ),
                            ],
                            const SizedBox(height: 12),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                LiftrIcon(
                                  offline
                                      ? LiftrIconName.wifiOff
                                      : LiftrIconName.check,
                                  size: 16,
                                  color: colors.textSecondary,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    syncCopy,
                                    style: context.textTheme.bodySmall
                                        ?.copyWith(color: colors.textSecondary),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.background,
                    border: Border(top: BorderSide(color: colors.divider)),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                      child: ResponsiveContainer(
                        child: AppButton.primary(
                          label: 'Voltar para Hoje',
                          onPressed: handleBack,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
      ),
    );
  }

  String _comparison(
    WorkoutSession current,
    WorkoutSession previous,
    Set<String> perSideIds,
  ) {
    final currentVolume = current.totalVolumeKgWithUnilateral(perSideIds);
    final previousVolume = previous.totalVolumeKgWithUnilateral(perSideIds);
    final difference = currentVolume - previousVolume;
    if (difference.abs() < 0.5) return 'Mesmo volume da ficha anterior.';
    final direction = difference > 0 ? 'Acima' : 'Abaixo';
    return '$direction da ${current.workoutName} anterior.';
  }
}

TextStyle? _metaStyle(BuildContext context) =>
    context.textTheme.bodySmall?.copyWith(
      color: WorkoutCardPalette.secondaryInk,
      fontWeight: FontWeight.w600,
      fontFeatures: AppTypography.tabularFeatures,
    );

class _SessionMuscleHeatmapSection extends StatefulWidget {
  const _SessionMuscleHeatmapSection({required this.report});

  final MuscleHeatmapReport report;

  @override
  State<_SessionMuscleHeatmapSection> createState() =>
      _SessionMuscleHeatmapSectionState();
}

class _SessionMuscleHeatmapSectionState
    extends State<_SessionMuscleHeatmapSection> {
  AnatomicalMuscle? _selectedMuscle;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final entry = _selectedMuscle != null
        ? widget.report.entriesByMuscle[_selectedMuscle!]
        : null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: LiftrEyebrow('Músculos trabalhados'),
              ),
              Text(
                '${MuscleVolumeHeatmapService.formatSets(widget.report.totalEffectiveSets)} séries',
                style: context.textTheme.labelSmall?.copyWith(
                  color: colors.textSecondary,
                  fontFeatures: AppTypography.tabularFeatures,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AnatomicalBodyHeatmap(
            report: widget.report,
            selectedMuscle: _selectedMuscle,
            compact: true,
            onSelectMuscle: (m) => setState(() => _selectedMuscle = m),
          ),
          if (entry != null && entry.effectiveSets > 0) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: colors.divider),
            const SizedBox(height: 8),
            Text(
              '${entry.muscle.label} · ${MuscleVolumeHeatmapService.formatSets(entry.effectiveSets)} séries efetivas',
              style: context.textTheme.labelMedium?.copyWith(
                color: colors.textPrimary,
                fontWeight: FontWeight.w700,
                fontFeatures: AppTypography.tabularFeatures,
              ),
            ),
            const SizedBox(height: 4),
            for (final c in entry.contributions)
              Text(
                '${c.exerciseName} (${MuscleVolumeHeatmapService.formatSets(c.effectiveSets)}${c.isPrimary ? '' : ' sec.'})',
                style: context.textTheme.bodySmall?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _SessionPrSummarySection extends StatelessWidget {
  const _SessionPrSummarySection({required this.prs});

  final List<SetPrHit> prs;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.emoji_events_outlined,
                size: 16,
                color: colors.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: LiftrEyebrow(
                  'Recordes da sessão (${prs.length})',
                  color: colors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < prs.length; i++) ...[
            if (i > 0) Divider(height: 12, color: colors.divider),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        prs[i].exerciseName,
                        style: context.textTheme.bodyMedium?.copyWith(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        prs[i].summaryLabel,
                        style: context.textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                          fontFeatures: AppTypography.tabularFeatures,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'PR',
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SessionExerciseLine extends StatelessWidget {
  const _SessionExerciseLine({
    required this.exercise,
    this.compact = false,
    this.onCard = true,
    this.isPerSide = false,
  });

  final SessionExercise exercise;
  final bool compact;
  final bool onCard;
  final bool isPerSide;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final primaryInk = onCard ? WorkoutCardPalette.ink : colors.textPrimary;
    final secondaryInk =
        onCard ? WorkoutCardPalette.secondaryInk : colors.textSecondary;
    final penInk = onCard ? WorkoutCardPalette.penInk : colors.primary;
    final dividerColor = onCard
        ? (compact
              ? WorkoutCardPalette.ink.withValues(alpha: .22)
              : WorkoutCardPalette.ink)
        : colors.divider;

    final sets = exercise.sets.where((set) => !set.isWarmup).toList();
    final isMixedLoads =
        sets.isNotEmpty && sets.map((s) => s.weightKg).toSet().length > 1;
    final setsSummary = exercise.isCardio
        ? formatCardioSeconds(exercise.totalCardioDurationSeconds)
        : exercise.isTimedIsometric
        ? sets.isEmpty
              ? null
              : sets
                    .map((s) {
                      final secs = s.durationSeconds != null &&
                              s.durationSeconds! > 0
                          ? s.durationSeconds!
                          : s.repsCompleted;
                      return s.weightKg > 0
                          ? '${_weight(s.weightKg)} kg × ${secs}s'
                          : '${secs}s';
                    })
                    .join(', ')
        : sets.isEmpty
        ? null
        : isMixedLoads
        ? sets
              .map((s) => '${_weight(s.weightKg)}×${s.repsCompleted}')
              .join(', ')
        : '${_weight(sets.first.weightKg)} × ${sets.map((s) => s.repsCompleted).join(', ')}';
    final total = exercise.effectiveVolumeKg(isPerSide: isPerSide).round();
    final totalIsometricSeconds = exercise.isTimedIsometric
        ? sets.fold<int>(
            0,
            (sum, s) =>
                sum +
                ((s.durationSeconds != null && s.durationSeconds! > 0)
                    ? s.durationSeconds!
                    : s.repsCompleted),
          )
        : 0;

    return Container(
      padding: const EdgeInsets.only(top: 10, bottom: 10),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: dividerColor, width: compact ? 1 : 2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  exercise.exercise?.name ?? 'Exercício',
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: primaryInk,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                exercise.isCardio
                    ? formatCardioSeconds(exercise.totalCardioDurationSeconds)
                    : exercise.isTimedIsometric
                    ? formatCardioSeconds(totalIsometricSeconds)
                    : '${NumberFormat('#,##0', 'pt_BR').format(total)} kg',
                style: context.textTheme.bodyMedium?.copyWith(
                  color: primaryInk,
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppTypography.tabularFeatures,
                ),
              ),
            ],
          ),
          if (setsSummary != null && !exercise.isCardio)
            Text(
              setsSummary,
              style: context.textTheme.bodyMedium?.copyWith(
                color: penInk,
                fontWeight: FontWeight.w600,
                fontFeatures: AppTypography.tabularFeatures,
              ),
            ),
          if (isPerSide ||
              exercise.sets.any(
                (set) =>
                    set.isWarmup ||
                    set.isFailure ||
                    set.setType == SetType.myoRep ||
                    set.hasDropSets ||
                    (set.notes?.trim().isNotEmpty ?? false),
              ))
            Text(
              _detailNotes(exercise),
              style: context.textTheme.bodySmall?.copyWith(color: secondaryInk),
            ),
        ],
      ),
    );
  }

  String _weight(double value) => value == value.roundToDouble()
      ? '${value.toInt()}'
      : value.toStringAsFixed(1).replaceAll('.', ',');

  String _detailNotes(SessionExercise exercise) {
    final warmups = exercise.sets.where((set) => set.isWarmup).length;
    final failureCount = exercise.sets.where((set) => set.isFailure).length;
    final myoCount =
        exercise.sets.where((set) => set.setType == SetType.myoRep).length;
    final dropSets = exercise.sets.where((set) => set.hasDropSets).toList();
    final details = <String>[];
    if (isPerSide) details.add('por lado (×2)');
    if (warmups > 0) details.add('$warmups de aquecimento');
    if (failureCount > 0) {
      details.add(
        failureCount == 1 ? '1 até a falha' : '$failureCount até a falha',
      );
    }
    if (myoCount > 0) {
      details.add(myoCount == 1 ? '1 myo-reps' : '$myoCount myo-reps');
    }
    if (dropSets.isNotEmpty) {
      final dropLoads = dropSets
          .expand((set) => set.dropSets)
          .map((drop) => _weight(drop.weightKg))
          .toSet();
      final loadNote = dropLoads.isEmpty
          ? ''
          : ' para ${dropLoads.map((weight) => '$weight kg').join(', ')}';
      details.add('${dropSets.length} com drop$loadNote');
    }
    final note = exercise.sets
        .map((set) => set.notes?.trim())
        .whereType<String>()
        .where((value) => value.isNotEmpty)
        .firstOrNull;
    if (note != null) details.add(note);
    return details.join(', ');
  }
}

class _MoreExercisesRow extends StatelessWidget {
  const _MoreExercisesRow({
    required this.count,
    required this.exercises,
    this.perSideIds = const {},
  });

  final int count;
  final List<SessionExercise> exercises;
  final Set<String> perSideIds;

  @override
  Widget build(BuildContext context) {
    final label = count == 1 ? 'Mais 1 exercício' : 'Mais $count exercícios';
    return InkWell(
      onTap: () => showLiftrSheet<void>(
        context: context,
        title: 'Outros exercícios',
        builder: (context) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < exercises.length; i++)
              _SessionExerciseLine(
                exercise: exercises[i],
                compact: i > 0,
                onCard: false,
                isPerSide: perSideIds.contains(exercises[i].exerciseId),
              ),
          ],
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: WorkoutCardPalette.ink.withValues(alpha: .22),
              ),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: WorkoutCardPalette.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${NumberFormat('#,##0', 'pt_BR').format(exercises.fold<double>(0, (total, exercise) => total + exercise.effectiveVolumeKg(isPerSide: perSideIds.contains(exercise.exerciseId))).round())} kg',
                style: context.textTheme.bodyMedium?.copyWith(
                  color: WorkoutCardPalette.ink,
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppTypography.tabularFeatures,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotDoneLine extends StatelessWidget {
  const _NotDoneLine({required this.exercises});

  final List<SessionExercise> exercises;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(top: 10, bottom: 6),
    decoration: BoxDecoration(
      border: Border(
        top: BorderSide(color: WorkoutCardPalette.ink.withValues(alpha: .22)),
      ),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            'Não feitos',
            style: context.textTheme.bodyMedium?.copyWith(
              color: WorkoutCardPalette.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            exercises
                .map((item) => item.exercise?.name.toLowerCase() ?? 'cardio')
                .join(', '),
            textAlign: TextAlign.right,
            style: context.textTheme.bodyMedium?.copyWith(
              color: WorkoutCardPalette.ink,
            ),
          ),
        ),
      ],
    ),
  );
}
