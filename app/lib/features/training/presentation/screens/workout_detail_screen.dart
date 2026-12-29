import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/theme/workout_card_palette.dart';
import 'package:personal_fitness_os/core/utils/pt_br_copy_utils.dart';
import 'package:personal_fitness_os/core/widgets/error_widget.dart';
import 'package:personal_fitness_os/core/widgets/liftr_confirm_dialog.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_list_group.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/core/widgets/liftr_workout_card.dart';
import 'package:personal_fitness_os/core/widgets/loading_widget.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/settings/presentation/providers/settings_providers.dart';
import 'package:personal_fitness_os/features/training/domain/entities/set_template.dart';
import 'package:personal_fitness_os/features/training/domain/entities/workout.dart';
import 'package:personal_fitness_os/features/training/domain/entities/workout_exercise.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/workout_card_colors_provider.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/workout_queue_provider.dart';
import 'package:personal_fitness_os/features/workout_session/domain/helpers/session_exercise_builder.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';

class WorkoutDetailScreen extends ConsumerStatefulWidget {
  const WorkoutDetailScreen({required this.workoutId, this.planId, super.key});

  final String workoutId;
  final String? planId;

  @override
  ConsumerState<WorkoutDetailScreen> createState() =>
      _WorkoutDetailScreenState();
}

class _WorkoutDetailScreenState extends ConsumerState<WorkoutDetailScreen> {
  bool _isReordering = false;
  bool _isStartingWorkout = false;

  Future<void> _startWorkout(Workout workout) async {
    if (_isStartingWorkout) return;
    setState(() => _isStartingWorkout = true);

    try {
      final useCase = ref.read(startWorkoutSessionUseCaseProvider);
      final defaultRest = ref.read(userSettingsProvider).defaultRestSeconds;
      final initialExercises = buildInitialSessionExercises(
        workout,
        defaultRestSeconds: defaultRest,
      );
      final result = await useCase.execute(
        workoutId: workout.id,
        workoutName: workout.name,
        initialExercises: initialExercises.isNotEmpty ? initialExercises : null,
      );

      if (!mounted) return;
      result.fold(
        (session) {
          ref.invalidate(dashboardDataProvider);
          context.push('/session/${session.id}');
        },
        (failure) => context.showSnackBar(
          'Erro ao iniciar treino: ${failure.message}',
          isError: true,
        ),
      );
    } finally {
      if (mounted) setState(() => _isStartingWorkout = false);
    }
  }

  Future<void> _deleteExercise(WorkoutExercise exercise) async {
    final confirmed = await showLiftrConfirmDialog(
      context,
      title: 'Remover exercício?',
      message:
          '“${exercise.exercise?.name ?? 'Este exercício'}” será removido desta ficha.',
      confirmLabel: 'Remover',
    );
    if (confirmed != true || widget.planId == null) return;

    final result = await ref
        .read(trainingRepositoryProvider)
        .deleteWorkoutExercise(exercise.id);
    if (!mounted) return;
    result.fold(
      (_) {
        ref.invalidate(
          workoutDetailProvider((
            planId: widget.planId!,
            workoutId: widget.workoutId,
          )),
        );
        ref.invalidate(trainingPlanDetailProvider(widget.planId!));
        ref.invalidate(trainingPlansStateProvider);
        ref.invalidate(dashboardDataProvider);
        context.showSnackBar('Exercício removido.');
      },
      (failure) => context.showSnackBar(
        'Erro ao remover exercício: ${failure.message}',
        isError: true,
      ),
    );
  }

  Future<void> _reorderExercises(
    Workout workout,
    int oldIndex,
    int newIndex,
  ) async {
    if (oldIndex < newIndex) newIndex -= 1;
    if (oldIndex == newIndex ||
        oldIndex < 0 ||
        newIndex < 0 ||
        oldIndex >= workout.exercises.length ||
        newIndex >= workout.exercises.length) {
      return;
    }
    final exercises = [...workout.exercises];
    final moved = exercises.removeAt(oldIndex);
    exercises.insert(newIndex, moved);
    final result = await ref
        .read(reorderWorkoutExercisesUseCaseProvider)
        .execute(
          workoutId: workout.id,
          orderedWorkoutExerciseIds: exercises
              .map((exercise) => exercise.id)
              .toList(),
        );
    if (!mounted) return;
    result.fold(
      (_) {
        ref.invalidate(
          workoutDetailProvider((
            planId: widget.planId!,
            workoutId: widget.workoutId,
          )),
        );
        ref.invalidate(trainingPlanDetailProvider(widget.planId!));
        ref.invalidate(trainingPlansStateProvider);
        ref.invalidate(dashboardDataProvider);
      },
      (failure) => context.showSnackBar(
        'Erro ao reordenar: ${failure.message}',
        isError: true,
      ),
    );
  }

  void _openEditor(Workout workout, int currentColorIndex) {
    if (_isReordering) {
      setState(() => _isReordering = false);
      return;
    }
    showLiftrSheet<void>(
      context: context,
      title: 'Editar ficha',
      builder: (sheetCtx) => Consumer(
        builder: (ctx, sheetRef, _) {
          final overrides = sheetRef.watch(workoutCardColorsProvider);
          final selectedColorIndex =
              overrides[workout.id] ?? currentColorIndex;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LiftrListGroup(
                children: [
                  LiftrListRow(
                    label: 'Adicionar exercício',
                    leading: LiftrIcon(
                      LiftrIconName.plus,
                      color: ctx.appColors.textPrimary,
                    ),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      context.push(
                        '/training/${widget.planId}/workout/${widget.workoutId}/add-exercise',
                      );
                    },
                  ),
                  LiftrListRow(
                    label: 'Reordenar ou remover exercícios',
                    leading: LiftrIcon(
                      LiftrIconName.reorder,
                      color: ctx.appColors.textPrimary,
                    ),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      setState(() => _isReordering = true);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'Cor da ficha',
                style: ctx.textTheme.labelMedium?.copyWith(
                  color: ctx.appColors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (var i = 0; i < WorkoutCardPalette.colors.length; i++)
                    _ColorSwatchButton(
                      color: WorkoutCardPalette.colors[i],
                      label: WorkoutCardPalette.nameForIndex(i),
                      selected: selectedColorIndex == i,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        sheetRef
                            .read(workoutCardColorsProvider.notifier)
                            .setColorIndex(workout.id, i);
                      },
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    if (widget.planId == null) {
      return Scaffold(
        backgroundColor: colors.background,
        body: const SafeArea(
          child: Center(child: Text('Programa não especificado')),
        ),
      );
    }

    final detailProvider = workoutDetailProvider((
      planId: widget.planId!,
      workoutId: widget.workoutId,
    ));
    final workoutAsync = ref.watch(detailProvider);
    final plan = ref
        .watch(trainingPlansStateProvider)
        .asData
        ?.value
        .where((item) => item.id == widget.planId)
        .firstOrNull;
    ref.watch(workoutQueueProvider);
    final colorOverrides = ref.watch(workoutCardColorsProvider);

    return Scaffold(
      backgroundColor: colors.background,
      body: workoutAsync.when(
        loading: () => const SafeArea(child: LiftrScreenSkeleton()),
        error: (error, stack) => SafeArea(
          child: ErrorStateWidget(
            message: userFacingMessage(
              error,
              stackTrace: stack,
              context: 'WorkoutDetailScreen.build',
            ),
            safetyNote: offlineSafetyNoteFor(error),
            onRetry: () => ref.invalidate(detailProvider),
          ),
        ),
        data: (workout) {
          final queue = plan == null
              ? const <Workout>[]
              : ref
                    .read(workoutQueueProvider.notifier)
                    .orderedWorkouts(plan.id, plan.workouts);
          final cardIndex = plan == null
              ? 0
              : queue.indexWhere((item) => item.id == workout.id);
          final defaultColorIndex =
              workout.sortOrder % WorkoutCardPalette.colors.length;
          final cardColor = resolveWorkoutCardColor(workout, colorOverrides);
          final orderLabel = plan == null
              ? '${workout.sortOrder + 1}'
              : '${(cardIndex < 0 ? 0 : cardIndex) + 1}';

          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(0, 32, 0, 24),
                  children: [
                    ResponsiveContainer(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              _IconButton(
                                label: 'Voltar',
                                icon: LiftrIconName.back,
                                onTap: () => context.canPop()
                                    ? context.pop()
                                    : context.go('/training'),
                              ),
                              const Spacer(),
                              TextButton(
                                onPressed: () =>
                                    _openEditor(workout, defaultColorIndex),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                  padding: EdgeInsets.zero,
                                  alignment: Alignment.centerRight,
                                  foregroundColor: colors.textPrimary,
                                  textStyle: context.textTheme.labelMedium
                                      ?.copyWith(
                                        decoration: TextDecoration.underline,
                                        decorationThickness: 1.5,
                                      ),
                                ),
                                child: Text(
                                  _isReordering ? 'Concluir' : 'Editar',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          LiftrWorkoutCard(
                            color: cardColor,
                            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Ficha $orderLabel${plan == null ? '' : ' de ${plan.workouts.length}'}',
                                        style: _metaStyle(context),
                                      ),
                                    ),
                                    if (workout.estimatedDurationMinutes !=
                                        null)
                                      Text(
                                        'cerca de ${workout.estimatedDurationMinutes} min',
                                        style: _metaStyle(context),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  workout.name,
                                  style: context.textTheme.displayMedium
                                      ?.copyWith(
                                        fontSize: 40,
                                        height: 1,
                                        letterSpacing: -1.2,
                                        color: WorkoutCardPalette.ink,
                                      ),
                                ),
                                if (workout.notes?.trim().isNotEmpty ??
                                    false) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    workout.notes!.trim(),
                                    style: _cardBodyStyle(context),
                                  ),
                                ],
                                if (workout.exercises.isNotEmpty) ...[
                                  const SizedBox(height: 18),
                                  const _PrescriptionHeader(),
                                  Container(
                                    height: 2,
                                    color: WorkoutCardPalette.ink,
                                  ),
                                  for (
                                    var index = 0;
                                    index < workout.exercises.length;
                                    index++
                                  )
                                    _ExercisePrescription(
                                      exercise: workout.exercises[index],
                                      index: index + 1,
                                      totalCount: workout.exercises.length,
                                      isLast:
                                          index == workout.exercises.length - 1,
                                      isReordering: _isReordering,
                                      onTap: () => context.push(
                                        '/training/${widget.planId}/workout/${widget.workoutId}/exercise/${workout.exercises[index].id}/configure-sets',
                                      ),
                                      onDelete: () => _deleteExercise(
                                        workout.exercises[index],
                                      ),
                                      onMoveUp: index > 0
                                          ? () => _reorderExercises(
                                              workout,
                                              index,
                                              index - 1,
                                            )
                                          : null,
                                      onMoveDown:
                                          index < workout.exercises.length - 1
                                          ? () => _reorderExercises(
                                              workout,
                                              index,
                                              index + 2,
                                            )
                                          : null,
                                    ),
                                ] else ...[
                                  const SizedBox(height: 20),
                                  Text(
                                    'Toque em Editar para adicionar exercícios à ficha.',
                                    style: context.textTheme.bodyMedium
                                        ?.copyWith(
                                          color:
                                              WorkoutCardPalette.secondaryInk,
                                        ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _isReordering
                                ? 'Use as setas para reordenar ou toque na lixeira para remover. Depois toque em Concluir.'
                                : 'Toque num exercício para mudar séries, faixa ou carga.',
                            style: context.textTheme.bodyMedium?.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              ResponsiveContainer(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 12, 0, 15),
                  child: SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: FilledButton(
                      onPressed: _isStartingWorkout
                          ? null
                          : () => _startWorkout(workout),
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.textPrimary,
                        foregroundColor: colors.background,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: context.textTheme.labelLarge,
                      ),
                      child: _isStartingWorkout
                          ? SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.background,
                              ),
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 14,
                                  height: 14,
                                  decoration: BoxDecoration(
                                    color: cardColor,
                                    borderRadius: BorderRadius.circular(3),
                                    border: Border.all(
                                      color: WorkoutCardPalette.ink.withValues(
                                        alpha: 0.25,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Text(
                                    'Começar ${workout.name}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ColorSwatchButton extends StatelessWidget {
  const _ColorSwatchButton({
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = context.appRadius;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Cor $label',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius.medium),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(radius.medium),
            border: Border.all(
              color: selected
                  ? context.appColors.textPrimary
                  : WorkoutCardPalette.ink.withValues(alpha: 0.2),
              width: selected ? 2.5 : 1,
            ),
          ),
          child: selected
              ? const Center(
                  child: LiftrIcon(
                    LiftrIconName.check,
                    size: 20,
                    color: WorkoutCardPalette.ink,
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

TextStyle? _metaStyle(BuildContext context) =>
    context.textTheme.bodySmall?.copyWith(
      color: WorkoutCardPalette.ink,
      fontWeight: FontWeight.w600,
    );
TextStyle? _cardBodyStyle(BuildContext context) =>
    context.textTheme.bodyMedium?.copyWith(color: WorkoutCardPalette.ink);

class _PrescriptionHeader extends StatelessWidget {
  const _PrescriptionHeader();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Expanded(
          flex: 44,
          child: Text(
            'Exercício',
            style: context.textTheme.bodySmall?.copyWith(
              color: WorkoutCardPalette.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          flex: 22,
          child: Text(
            'Série',
            style: context.textTheme.bodySmall?.copyWith(
              color: WorkoutCardPalette.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          flex: 16,
          child: Text(
            'Reps',
            style: context.textTheme.bodySmall?.copyWith(
              color: WorkoutCardPalette.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          flex: 18,
          child: Text(
            'Carga',
            textAlign: TextAlign.right,
            style: context.textTheme.bodySmall?.copyWith(
              color: WorkoutCardPalette.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class _ExercisePrescription extends StatelessWidget {
  const _ExercisePrescription({
    required this.exercise,
    required this.index,
    required this.totalCount,
    required this.isLast,
    required this.isReordering,
    required this.onTap,
    required this.onDelete,
    this.onMoveUp,
    this.onMoveDown,
  });

  final WorkoutExercise exercise;
  final int index;
  final int totalCount;
  final bool isLast;
  final bool isReordering;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  List<List<SetTemplate>> _groups() {
    final templates = [...exercise.setTemplates]
      ..sort((a, b) => a.setNumber.compareTo(b.setNumber));
    if (templates.isEmpty) return const [];
    final groups = <List<SetTemplate>>[];
    for (final template in templates) {
      final last = groups.isEmpty ? null : groups.last.last;
      final sameSeries =
          last != null &&
          last.setType == template.setType &&
          last.targetRepsMin == template.targetRepsMin &&
          last.targetRepsMax == template.targetRepsMax &&
          last.targetWeight == template.targetWeight;
      if (sameSeries) {
        groups.last.add(template);
      } else {
        groups.add([template]);
      }
    }
    return groups;
  }

  int _effectiveRestSeconds() {
    for (final set in exercise.setTemplates) {
      if (set.isWorkingSet && set.restSeconds > 0) return set.restSeconds;
    }
    for (final set in exercise.setTemplates) {
      if (set.restSeconds > 0) return set.restSeconds;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final groups = _groups();
    final exerciseName = exercise.exercise?.name ?? 'Exercício';
    final nameStyle = context.textTheme.bodyMedium?.copyWith(
      color: WorkoutCardPalette.ink,
      fontWeight: FontWeight.w600,
    );
    final restSeconds = _effectiveRestSeconds();

    return InkWell(
      onTap: isReordering ? null : onTap,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: WorkoutCardPalette.ink.withValues(alpha: .18),
            ),
          ),
        ),
        child: isReordering
            ? Padding(
                padding: EdgeInsets.fromLTRB(0, 6, 0, isLast ? 0 : 6),
                child: Row(
                  children: [
                    Expanded(child: Text('$index. $exerciseName', style: nameStyle)),
                    if (totalCount > 1) ...[
                      IconButton(
                        tooltip: 'Subir $exerciseName',
                        onPressed: onMoveUp,
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        icon: LiftrIcon(
                          LiftrIconName.chevronUp,
                          size: 20,
                          color: onMoveUp == null
                              ? WorkoutCardPalette.secondaryInk.withValues(
                                  alpha: 0.35,
                                )
                              : WorkoutCardPalette.ink,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Descer $exerciseName',
                        onPressed: onMoveDown,
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        icon: LiftrIcon(
                          LiftrIconName.chevronDown,
                          size: 20,
                          color: onMoveDown == null
                              ? WorkoutCardPalette.secondaryInk.withValues(
                                  alpha: 0.35,
                                )
                              : WorkoutCardPalette.ink,
                        ),
                      ),
                    ],
                    IconButton(
                      tooltip: 'Remover $exerciseName',
                      onPressed: onDelete,
                      constraints: const BoxConstraints.tightFor(
                        width: 48,
                        height: 48,
                      ),
                      icon: const LiftrIcon(
                        LiftrIconName.trash,
                        size: 20,
                        color: Color(0xFFB8281F),
                      ),
                    ),
                  ],
                ),
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 44,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(0, 10, 8, isLast ? 0 : 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('$index. $exerciseName', style: nameStyle),
                          if (formatEquipmentPtBr(
                                    exercise.exercise?.equipment,
                                  ).isNotEmpty ||
                              restSeconds > 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                [
                                  if (formatEquipmentPtBr(
                                    exercise.exercise?.equipment,
                                  ).isNotEmpty)
                                    formatEquipmentPtBr(
                                      exercise.exercise?.equipment,
                                    ),
                                  if (restSeconds > 0)
                                    'descanso ${_restLabel(restSeconds)}',
                                ].join(' · '),
                                style: context.textTheme.bodySmall?.copyWith(
                                  color: WorkoutCardPalette.secondaryInk,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 56,
                    child: Padding(
                      padding: EdgeInsets.only(top: 10, bottom: isLast ? 0 : 10),
                      child: groups.isEmpty
                          ? _PrescriptionValuesRow(
                              series: exercise.totalSetsCount > 0
                                  ? '1 a ${exercise.totalSetsCount}'
                                  : '—',
                              reps: '—',
                              load: '—',
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (
                                  var groupIndex = 0;
                                  groupIndex < groups.length;
                                  groupIndex++
                                )
                                  _PrescriptionValuesRow(
                                    series: _seriesLabel(groups[groupIndex]),
                                    reps: _repsLabel(groups[groupIndex].first),
                                    load: _loadLabel(groups[groupIndex].first),
                                  ),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  String _seriesLabel(List<SetTemplate> group) {
    final type = group.first.setType;
    if (type == SetType.warmup ||
        type == SetType.rampUp ||
        type == SetType.mobility) {
      return 'aquec.';
    }
    final first = group.first.setNumber - _nonWorkingSetsBefore(group.first);
    final last = group.last.setNumber - _nonWorkingSetsBefore(group.last);
    if (first == 1 && last == 2) return '1 e 2';
    return first == last ? '$first' : '$first a $last';
  }

  int _nonWorkingSetsBefore(SetTemplate template) => exercise.setTemplates
      .where(
        (item) => item.setNumber < template.setNumber && !item.isWorkingSet,
      )
      .length;

  String _repsLabel(SetTemplate template) {
    final min = template.targetRepsMin;
    final max = template.targetRepsMax;
    final suffix = exercise.isCardio
        ? ' min'
        : exercise.isTimedIsometric
        ? 's'
        : '';
    if (min == null && max == null) return '—';
    if (min == max) return '$min$suffix';
    if (min == null) return 'até $max$suffix';
    if (max == null) return '$min+$suffix';
    return '$min–$max$suffix';
  }

  String _loadLabel(SetTemplate template) {
    final weight = template.targetWeight;
    if (weight == null) return exercise.isCardio ? '—' : 'livre';
    final value = weight == weight.roundToDouble()
        ? weight.toInt().toString()
        : weight.toStringAsFixed(1).replaceAll('.', ',');
    return '$value kg';
  }

  String _restLabel(int seconds) {
    if (seconds % 60 == 0) return '${seconds ~/ 60} min';
    if (seconds < 60) return '$seconds s';
    return '${seconds ~/ 60} min ${seconds % 60}s';
  }
}

class _PrescriptionValuesRow extends StatelessWidget {
  const _PrescriptionValuesRow({
    required this.series,
    required this.reps,
    required this.load,
  });

  final String series;
  final String reps;
  final String load;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        flex: 39,
        child: Text(
          series,
          style: _style(context),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      Expanded(
        flex: 29,
        child: Text(
          reps,
          style: _style(context),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      Expanded(
        flex: 32,
        child: Text(
          load,
          textAlign: TextAlign.right,
          style: _style(context),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );

  TextStyle? _style(BuildContext context) =>
      context.textTheme.bodyMedium?.copyWith(
        color: WorkoutCardPalette.ink,
        fontFeatures: AppTypography.tabularFeatures,
      );
}

class _IconButton extends StatelessWidget {
  const _IconButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final LiftrIconName icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    button: true,
    child: Transform.translate(
      offset: const Offset(-10, 0),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: LiftrIcon(icon, color: context.appColors.textPrimary),
          ),
        ),
      ),
    ),
  );
}
