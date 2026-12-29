import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_spacing.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/utils/pt_br_number_utils.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/app_input.dart';
import 'package:personal_fitness_os/core/widgets/error_widget.dart';
import 'package:personal_fitness_os/core/widgets/liftr_editorial_page_header.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_list_group.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/core/widgets/loading_widget.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/training/domain/entities/set_template.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';
import 'package:personal_fitness_os/features/workout_session/domain/services/rest_duration_resolver.dart';

class ConfigureSetsScreen extends ConsumerStatefulWidget {
  const ConfigureSetsScreen({
    required this.planId,
    required this.workoutId,
    required this.workoutExerciseId,
    super.key,
  });

  static const List<int> restOptions = [0, 60, 90, 120, 150, 180, 240];

  static const Map<SetType, String> setTypeLabels = <SetType, String>{
    SetType.warmup: 'Aquecimento',
    SetType.rampUp: 'Reconhecimento',
    SetType.working: 'Válida (trabalho)',
    SetType.dropSet: 'Drop-set',
    SetType.myoRep: 'Myo-reps',
    SetType.mobility: 'Mobilidade',
  };

  /// Builds the rest duration options, preserving any custom [currentSeconds]
  /// value outside [restOptions] without mutating it.
  static List<int> restDropdownValuesFor(int currentSeconds) {
    if (restOptions.contains(currentSeconds)) {
      return restOptions;
    }
    return [...restOptions, currentSeconds]..sort();
  }

  static String formatRest(int seconds) {
    if (seconds == 0) return 'Sem descanso';
    if (restOptions.contains(seconds)) return '${seconds}s';
    return '${seconds}s (personalizado)';
  }

  final String planId;
  final String workoutId;
  final String workoutExerciseId;

  @override
  ConsumerState<ConfigureSetsScreen> createState() =>
      _ConfigureSetsScreenState();
}

class _ConfigureSetsScreenState extends ConsumerState<ConfigureSetsScreen> {
  final List<SetTemplate> _sets = [];
  final List<TextEditingController> _weightControllers = [];
  bool _initialized = false;
  bool _isLoading = false;

  @override
  void dispose() {
    for (final c in _weightControllers) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _createWeightController(double? weight) {
    final text = weight == null
        ? ''
        : weight == weight.roundToDouble()
        ? weight.toInt().toString()
        : formatPtBrDecimal(weight, decimalDigits: 1, trimTrailingZero: true);
    return TextEditingController(text: text);
  }

  void _initSets(List<SetTemplate> initial) {
    if (_initialized) return;
    _sets.addAll(initial);
    if (_sets.isEmpty) {
      _sets.add(
        const SetTemplate(
          id: '',
          workoutExerciseId: '',
          setNumber: 1,
          setType: SetType.working,
          targetRepsMin: 8,
          targetRepsMax: 12,
          restSeconds: AppConstants.defaultRestSeconds,
        ),
      );
    }
    for (final set in _sets) {
      _weightControllers.add(_createWeightController(set.targetWeight));
    }
    _initialized = true;
  }

  void _addSet(
    SetType type, {
    bool isCardio = false,
    bool isTimedIsometric = false,
    String? movementPattern,
    String? primaryMuscleGroup,
    String? equipment,
  }) {
    final repsMin = isCardio
        ? 15
        : isTimedIsometric
        ? 30
        : (type == SetType.warmup ? 12 : 8);
    final repsMax = isCardio
        ? 20
        : isTimedIsometric
        ? 60
        : (type == SetType.warmup ? 15 : 12);
    final rest = isCardio
        ? 0
        : isTimedIsometric
        ? 60
        : RestDurationResolver.resolve(
            targetRepsMin: repsMin,
            targetRepsMax: repsMax,
            movementPattern: movementPattern,
            primaryMuscleGroup: primaryMuscleGroup,
            equipment: equipment,
            setType: type,
          );
    final lastWorkingWeight = _sets.lastOrNull?.targetWeight;
    setState(() {
      _sets.add(
        SetTemplate(
          id: '',
          workoutExerciseId: widget.workoutExerciseId,
          setNumber: _sets.length + 1,
          setType: isCardio ? SetType.working : type,
          targetRepsMin: repsMin,
          targetRepsMax: repsMax,
          targetWeight: type == SetType.working ? lastWorkingWeight : null,
          targetRirMin: !isCardio &&
                  !isTimedIsometric &&
                  (type == SetType.working || type == SetType.dropSet)
              ? 1
              : null,
          targetRirMax: !isCardio &&
                  !isTimedIsometric &&
                  (type == SetType.working || type == SetType.dropSet)
              ? 2
              : null,
          restSeconds: rest,
        ),
      );
      _weightControllers.add(
        _createWeightController(
          type == SetType.working ? lastWorkingWeight : null,
        ),
      );
    });
  }

  String _setDisplayLabel(int index) {
    final template = _sets[index];
    if (template.setType == SetType.warmup) {
      return 'Aquecimento (AQ)';
    }
    var workingNumber = 0;
    for (var i = 0; i <= index; i++) {
      if (_sets[i].setType != SetType.warmup) {
        workingNumber++;
      }
    }
    return 'Série $workingNumber';
  }

  void _removeSet(int index) {
    final removed = _sets[index];
    final removedLabel = _setDisplayLabel(index);
    final removedWeightText = _weightControllers[index].text;
    setState(() {
      _sets.removeAt(index);
      _weightControllers.removeAt(index).dispose();
    });
    context.showUndoSnackBar(
      '$removedLabel removida',
      onUndo: () {
        if (!mounted) return;
        setState(() {
          final targetIndex = index.clamp(0, _sets.length);
          _sets.insert(targetIndex, removed);
          _weightControllers.insert(
            targetIndex,
            TextEditingController(text: removedWeightText),
          );
        });
      },
    );
  }

  Future<void> _pickSetType(int index) async {
    final colors = context.appColors;
    final current = _sets[index].setType;
    await showLiftrSheet<void>(
      context: context,
      title: 'Tipo da série ${index + 1}',
      builder: (ctx) => LiftrListGroup(
        children: [
          for (final entry in ConfigureSetsScreen.setTypeLabels.entries)
            Semantics(
              selected: entry.key == current,
              child: LiftrListRow(
                label: entry.value,
                showChevron: false,
                trailing: entry.key == current
                    ? LiftrIcon(
                        LiftrIconName.check,
                        size: 20,
                        color: colors.textPrimary,
                      )
                    : null,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _sets[index] = _sets[index].copyWith(setType: entry.key);
                  });
                  Navigator.of(ctx).pop();
                },
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _pickRestSeconds(int index) async {
    final colors = context.appColors;
    final current = _sets[index].restSeconds;
    final restValues = ConfigureSetsScreen.restDropdownValuesFor(current);
    await showLiftrSheet<void>(
      context: context,
      title: 'Descanso da série ${index + 1}',
      builder: (ctx) => LiftrListGroup(
        children: [
          for (final v in restValues)
            Semantics(
              selected: v == current,
              child: LiftrListRow(
                label: ConfigureSetsScreen.formatRest(v),
                showChevron: false,
                trailing: v == current
                    ? LiftrIcon(
                        LiftrIconName.check,
                        size: 20,
                        color: colors.textPrimary,
                      )
                    : null,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _sets[index] = _sets[index].copyWith(restSeconds: v);
                  });
                  Navigator.of(ctx).pop();
                },
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    if (_isLoading) return;
    if (_sets.isEmpty) {
      context.showSnackBar('Adicione ao menos uma série.', isError: true);
      return;
    }

    setState(() => _isLoading = true);

    final normalizedSets = <SetTemplate>[];
    for (var i = 0; i < _sets.length; i++) {
      final rawWeight = _weightControllers[i].text.trim();
      final parsedWeight = rawWeight.isEmpty ? null : parsePtBrDouble(rawWeight);
      final targetWeight = (parsedWeight != null && parsedWeight > 0)
          ? parsedWeight
          : null;
      normalizedSets.add(
        _sets[i].copyWith(
          setNumber: i + 1,
          workoutExerciseId: widget.workoutExerciseId,
          targetWeight: targetWeight,
        ),
      );
    }

    final useCase = ref.read(configureSetTemplatesUseCaseProvider);
    final result = await useCase.execute(
      workoutExerciseId: widget.workoutExerciseId,
      setTemplates: normalizedSets,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    result.fold(
      (_) {
        ref.invalidate(
          workoutDetailProvider((
            planId: widget.planId,
            workoutId: widget.workoutId,
          )),
        );
        ref.invalidate(trainingPlanDetailProvider(widget.planId));
        ref.invalidate(trainingPlansStateProvider);
        ref.invalidate(dashboardDataProvider);
        context.showSnackBar('Séries atualizadas.');
        context.pop();
      },
      (failure) {
        context.showSnackBar(
          userFacingMessage(failure, context: 'ConfigureSetsScreen._save'),
          isError: true,
        );
      },
    );
  }

  Widget _buildInputPair(
    BuildContext context, {
    required Widget first,
    required Widget second,
    double horizontalGap = 8,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stackVertically = constraints.maxWidth < 300;
        if (stackVertically) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, AppSpacing.verticalGap8, second],
          );
        }
        return Row(
          children: [
            Expanded(child: first),
            SizedBox(width: horizontalGap),
            Expanded(child: second),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final workoutAsync = ref.watch(
      workoutDetailProvider((
        planId: widget.planId,
        workoutId: widget.workoutId,
      )),
    );

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: workoutAsync.when(
          loading: () => const LiftrScreenSkeleton(showHero: false),
          error: (err, st) => Column(
            children: [
              ResponsiveContainer(
                heightFactor: 1,
                child: LiftrEditorialPageHeader(
                  onBack: () => context.canPop()
                      ? context.pop()
                      : context.go('/training'),
                ),
              ),
              Expanded(
                child: ErrorStateWidget(
                  message: userFacingMessage(
                    err,
                    stackTrace: st,
                    context: 'ConfigureSetsScreen.build',
                  ),
                  safetyNote: offlineSafetyNoteFor(err),
                  onRetry: () => ref.invalidate(
                    workoutDetailProvider((
                      planId: widget.planId,
                      workoutId: widget.workoutId,
                    )),
                  ),
                ),
              ),
            ],
          ),
          data: (workout) {
            final exercise = workout.exercises
                .where((e) => e.id == widget.workoutExerciseId)
                .firstOrNull;

            if (exercise == null) {
              return Column(
                children: [
                  ResponsiveContainer(
                    heightFactor: 1,
                    child: LiftrEditorialPageHeader(
                      title: 'Configurar séries',
                      onBack: () => context.canPop()
                          ? context.pop()
                          : context.go('/training'),
                    ),
                  ),
                  const Expanded(
                    child: Center(child: Text('Exercício não encontrado.')),
                  ),
                ],
              );
            }

            _initSets(exercise.setTemplates);
            final isCardio = exercise.isCardio;
            final isTimedIsometric = exercise.isTimedIsometric;

            return ListView(
              padding: const EdgeInsets.fromLTRB(0, 8, 0, 40),
              children: [
                ResponsiveContainer(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LiftrEditorialPageHeader(
                        title: 'Configurar séries',
                        onBack: () => context.canPop()
                            ? context.pop()
                            : context.go('/training'),
                      ),
                      Text(
                        exercise.exercise?.name ?? 'Exercício',
                        style: context.textTheme.titleLarge?.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ..._sets.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final template = entry.value;
                        final typeLabel =
                            ConfigureSetsScreen.setTypeLabels[template.setType] ??
                            'Válida';

                        return Container(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            border: Border(
                              top: BorderSide(
                                color: idx == 0
                                    ? colors.textPrimary
                                    : colors.divider,
                                width: idx == 0 ? 2 : 1,
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 8,
                                      runSpacing: 4,
                                      children: [
                                        Text(
                                          _setDisplayLabel(idx),
                                          style: context.textTheme.titleMedium
                                              ?.copyWith(
                                                color: colors.textPrimary,
                                                fontFeatures: AppTypography
                                                    .tabularFeatures,
                                              ),
                                        ),
                                        InkWell(
                                          onTap: () => _pickSetType(idx),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 10,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    typeLabel,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: context
                                                        .textTheme
                                                        .bodyMedium
                                                        ?.copyWith(
                                                          color: colors.primary,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                  ),
                                                ),
                                                const SizedBox(width: 4),
                                                LiftrIcon(
                                                  LiftrIconName.chevronDown,
                                                  size: 16,
                                                  color: colors.textSecondary,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: LiftrIcon(
                                      LiftrIconName.trash,
                                      size: 20,
                                      color: colors.danger,
                                    ),
                                    tooltip: 'Remover série ${idx + 1}',
                                    constraints: const BoxConstraints(
                                      minWidth: 48,
                                      minHeight: 48,
                                    ),
                                    onPressed: () => _removeSet(idx),
                                  ),
                                ],
                              ),
                              AppSpacing.verticalGap8,
                                if (isTimedIsometric)
                                  _buildInputPair(
                                    context,
                                    first: AppNumericInput(
                                      label: 'Tempo mín.',
                                      value: (template.targetRepsMin ?? 30)
                                          .toDouble(),
                                      min: 5,
                                      max: 600,
                                      unit: 's',
                                      onChanged: (v) {
                                        final nextMin = v.round();
                                        setState(() {
                                          final cur = _sets[idx];
                                          final curMax =
                                              cur.targetRepsMax ?? nextMin;
                                          final nextMax = nextMin > curMax
                                              ? nextMin
                                              : curMax;
                                          _sets[idx] = cur.copyWith(
                                            targetRepsMin: nextMin,
                                            targetRepsMax: nextMax,
                                          );
                                        });
                                      },
                                    ),
                                    second: AppNumericInput(
                                      label: 'Tempo máx.',
                                      value: (template.targetRepsMax ?? 60)
                                          .toDouble(),
                                      min: 5,
                                      max: 600,
                                      unit: 's',
                                      onChanged: (v) {
                                        final nextMax = v.round();
                                        setState(() {
                                          final cur = _sets[idx];
                                          final curMin =
                                              cur.targetRepsMin ?? nextMax;
                                          final nextMin = nextMax < curMin
                                              ? nextMax
                                              : curMin;
                                          _sets[idx] = cur.copyWith(
                                            targetRepsMin: nextMin,
                                            targetRepsMax: nextMax,
                                          );
                                        });
                                      },
                                    ),
                                  )
                                else if (isCardio)
                                _buildInputPair(
                                  context,
                                  first: AppNumericInput(
                                    label: 'Min. mín.',
                                    value: (template.targetRepsMin ?? 15)
                                        .toDouble(),
                                    min: 1,
                                    max: 180,
                                    unit: 'min',
                                    onChanged: (v) {
                                      final nextMin = v.round();
                                      setState(() {
                                        final cur = _sets[idx];
                                        final curMax =
                                            cur.targetRepsMax ?? nextMin;
                                        final nextMax = nextMin > curMax
                                            ? nextMin
                                            : curMax;
                                        _sets[idx] = cur.copyWith(
                                          targetRepsMin: nextMin,
                                          targetRepsMax: nextMax,
                                        );
                                      });
                                    },
                                  ),
                                  second: AppNumericInput(
                                    label: 'Min. máx.',
                                    value: (template.targetRepsMax ?? 20)
                                        .toDouble(),
                                    min: 1,
                                    max: 180,
                                    unit: 'min',
                                    onChanged: (v) {
                                      final nextMax = v.round();
                                      setState(() {
                                        final cur = _sets[idx];
                                        final curMin =
                                            cur.targetRepsMin ?? nextMax;
                                        final nextMin = nextMax < curMin
                                            ? nextMax
                                            : curMin;
                                        _sets[idx] = cur.copyWith(
                                          targetRepsMin: nextMin,
                                          targetRepsMax: nextMax,
                                        );
                                      });
                                    },
                                  ),
                                )
                              else ...[
                                _buildInputPair(
                                  context,
                                  first: AppNumericInput(
                                    label: 'Reps mín.',
                                    value: (template.targetRepsMin ?? 8)
                                        .toDouble(),
                                    min: 1,
                                    max: 50,
                                    onChanged: (v) {
                                      final nextMin = v.round();
                                      setState(() {
                                        final cur = _sets[idx];
                                        final curMax =
                                            cur.targetRepsMax ?? nextMin;
                                        final nextMax = nextMin > curMax
                                            ? nextMin
                                            : curMax;
                                        _sets[idx] = cur.copyWith(
                                          targetRepsMin: nextMin,
                                          targetRepsMax: nextMax,
                                        );
                                      });
                                    },
                                  ),
                                  second: AppNumericInput(
                                    label: 'Reps máx.',
                                    value: (template.targetRepsMax ?? 12)
                                        .toDouble(),
                                    min: 1,
                                    max: 50,
                                    onChanged: (v) {
                                      final nextMax = v.round();
                                      setState(() {
                                        final cur = _sets[idx];
                                        final curMin =
                                            cur.targetRepsMin ?? nextMax;
                                        final nextMin = nextMax < curMin
                                            ? nextMax
                                            : curMin;
                                        _sets[idx] = cur.copyWith(
                                          targetRepsMin: nextMin,
                                          targetRepsMax: nextMax,
                                        );
                                      });
                                    },
                                  ),
                                ),
                                AppSpacing.verticalGap8,
                                AppInput(
                                  label: 'Carga alvo (kg)',
                                  hint: 'livre',
                                  controller: _weightControllers[idx],
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  suffixText: 'kg',
                                  style: context.textTheme.bodyLarge?.copyWith(
                                    color: colors.primary,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: AppTypography.tabularFeatures,
                                  ),
                                ),
                                AppSpacing.verticalGap8,
                                _buildInputPair(
                                  context,
                                  first: AppNumericInput(
                                    label: 'RIR mín.',
                                    value: (template.targetRirMin ?? 1)
                                        .toDouble(),
                                    min: 0,
                                    max: 5,
                                    onChanged: (v) {
                                      final nextMin = v.round();
                                      setState(() {
                                        final cur = _sets[idx];
                                        final curMax =
                                            cur.targetRirMax ?? nextMin;
                                        final nextMax = nextMin > curMax
                                            ? nextMin
                                            : curMax;
                                        _sets[idx] = cur.copyWith(
                                          targetRirMin: nextMin,
                                          targetRirMax: nextMax,
                                        );
                                      });
                                    },
                                  ),
                                  second: AppNumericInput(
                                    label: 'RIR máx.',
                                    value: (template.targetRirMax ?? 2)
                                        .toDouble(),
                                    min: 0,
                                    max: 5,
                                    onChanged: (v) {
                                      final nextMax = v.round();
                                      setState(() {
                                        final cur = _sets[idx];
                                        final curMin =
                                            cur.targetRirMin ?? nextMax;
                                        final nextMin = nextMax < curMin
                                            ? nextMax
                                            : curMin;
                                        _sets[idx] = cur.copyWith(
                                          targetRirMin: nextMin,
                                          targetRirMax: nextMax,
                                        );
                                      });
                                    },
                                  ),
                                ),
                              ],
                              AppSpacing.verticalGap8,
                              Semantics(
                                button: true,
                                label:
                                    'Descanso da série ${idx + 1}: ${ConfigureSetsScreen.formatRest(template.restSeconds)}',
                                child: InkWell(
                                  onTap: () => _pickRestSeconds(idx),
                                  borderRadius: BorderRadius.circular(6),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minHeight: 48,
                                    ),
                                    child: Row(
                                      children: [
                                        Text(
                                          'Descanso',
                                          style: context.textTheme.bodyMedium
                                              ?.copyWith(
                                                color: colors.textSecondary,
                                              ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            ConfigureSetsScreen.formatRest(
                                              template.restSeconds,
                                            ),
                                            textAlign: TextAlign.end,
                                            style: context.textTheme.bodyMedium
                                                ?.copyWith(
                                                  color: colors.primary,
                                                  fontWeight: FontWeight.w600,
                                                  fontFeatures: AppTypography
                                                      .tabularFeatures,
                                                ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        LiftrIcon(
                                          LiftrIconName.chevron,
                                          size: 18,
                                          color: colors.textTertiary,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: 16),
                      if (isCardio)
                        AppButton.secondary(
                          label: 'Bloco de cardio',
                          liftrIcon: LiftrIconName.plus,
                          compact: true,
                          onPressed: () =>
                              _addSet(SetType.working, isCardio: true),
                        )
                      else
                        _buildInputPair(
                          context,
                          horizontalGap: 10,
                          first: AppButton.secondary(
                            label: 'Aquecimento',
                            liftrIcon: LiftrIconName.plus,
                            compact: true,
                            onPressed: () => _addSet(SetType.warmup),
                          ),
                                  second: AppButton.secondary(
                                    label: 'Série válida',
                                    liftrIcon: LiftrIconName.plus,
                                    compact: true,
                                    onPressed: () => _addSet(
                                      SetType.working,
                                      isTimedIsometric: isTimedIsometric,
                                      movementPattern:
                                          exercise.exercise?.movementPattern,
                                      primaryMuscleGroup:
                                          exercise.exercise?.primaryMuscleGroup,
                                      equipment: exercise.exercise?.equipment,
                                    ),
                                  ),
                        ),
                      const SizedBox(height: 32),
                      AppButton.primary(
                        label: 'Salvar séries',
                        liftrIcon: LiftrIconName.check,
                        isLoading: _isLoading,
                        onPressed: _save,
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
