import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/app_input.dart';
import 'package:personal_fitness_os/core/widgets/error_widget.dart';
import 'package:personal_fitness_os/core/widgets/liftr_blank_fiche.dart';
import 'package:personal_fitness_os/core/widgets/liftr_editorial_page_header.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_list_group.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/core/widgets/loading_widget.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/providers/exercise_providers.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/widgets/exercise_card.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/widgets/muscle_filter_chips.dart';
import 'package:personal_fitness_os/features/training/domain/entities/set_template.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';
import 'package:personal_fitness_os/features/workout_session/domain/services/rest_duration_resolver.dart';

class AddExerciseToWorkoutScreen extends ConsumerStatefulWidget {
  const AddExerciseToWorkoutScreen({
    required this.planId,
    required this.workoutId,
    super.key,
  });

  static const List<int> restOptions = [60, 90, 120, 150, 180, 240];

  /// Builds the rest duration options, preserving any custom [currentSeconds]
  /// value outside [restOptions] without mutating it.
  static List<int> restDropdownValuesFor(int currentSeconds) {
    if (restOptions.contains(currentSeconds)) {
      return restOptions;
    }
    return [...restOptions, currentSeconds]..sort();
  }

  static String formatRestOptionLabel(int seconds) {
    if (!restOptions.contains(seconds)) {
      return '${seconds}s (personalizado)';
    }
    final mins = seconds ~/ 60;
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return '${seconds}s ($mins:$secs)';
  }

  final String planId;
  final String workoutId;

  @override
  ConsumerState<AddExerciseToWorkoutScreen> createState() =>
      _AddExerciseToWorkoutScreenState();
}

class _AddExerciseToWorkoutScreenState
    extends ConsumerState<AddExerciseToWorkoutScreen> {
  late final TextEditingController _searchController;
  String _searchQuery = '';
  String? _selectedMuscle;
  Exercise? _selectedExercise;

  // Strength parameters
  int _warmupSetsCount = 0;
  int _workingSetsCount = 3;
  int _repsMin = 8;
  int _repsMax = 12;
  static const int _rirMin = 1;
  static const int _rirMax = 2;
  int _restSeconds = AppConstants.defaultRestSeconds;

  // Cardio parameters
  int _cardioMinMinutes = 15;
  int _cardioMaxMinutes = 25;

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _selectedMuscle = null;
    });
  }

  Future<void> _submit() async {
    if (_selectedExercise == null || _isLoading) return;

    setState(() => _isLoading = true);

    final initialSets = <SetTemplate>[];
    var currentSetNumber = 1;

    if (_selectedExercise!.isCardio) {
      initialSets.add(
        SetTemplate(
          id: '',
          workoutExerciseId: '',
          setNumber: 1,
          setType: SetType.working,
          targetRepsMin: _cardioMinMinutes,
          targetRepsMax: _cardioMaxMinutes,
          restSeconds: 0,
        ),
      );
    } else {
      for (var i = 0; i < _warmupSetsCount; i++) {
        initialSets.add(
          SetTemplate(
            id: '',
            workoutExerciseId: '',
            setNumber: currentSetNumber++,
            setType: SetType.warmup,
            targetRepsMin: 12,
            targetRepsMax: 15,
            restSeconds: 60,
          ),
        );
      }

      for (var i = 0; i < _workingSetsCount; i++) {
        initialSets.add(
          SetTemplate(
            id: '',
            workoutExerciseId: '',
            setNumber: currentSetNumber++,
            setType: SetType.working,
            targetRepsMin: _repsMin,
            targetRepsMax: _repsMax,
            targetRirMin: _rirMin,
            targetRirMax: _rirMax,
            restSeconds: _restSeconds,
          ),
        );
      }
    }

    final useCase = ref.read(addExerciseToWorkoutUseCaseProvider);
    final result = await useCase.execute(
      workoutId: widget.workoutId,
      exerciseId: _selectedExercise!.id,
      initialSetTemplates: initialSets,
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
        context.showSnackBar('"${_selectedExercise!.name}" adicionado.');
        context.pop();
      },
      (failure) {
        context.showSnackBar(
          userFacingMessage(
            failure,
            context: 'AddExerciseToWorkoutScreen._submit',
          ),
          isError: true,
        );
      },
    );
  }

  Future<void> _pickNumber({
    required String title,
    required int current,
    required int min,
    required int max,
    required ValueChanged<int> onPicked,
    String suffix = '',
  }) async {
    final colors = context.appColors;
    await showLiftrSheet<void>(
      context: context,
      title: title,
      maxHeightFactor: 0.65,
      builder: (ctx) => LiftrListGroup(
        children: [
          for (var value = min; value <= max; value++)
            Semantics(
              selected: value == current,
              child: LiftrListRow(
                label: suffix.isEmpty ? '$value' : '$value $suffix',
                showChevron: false,
                trailing: value == current
                    ? LiftrIcon(
                        LiftrIconName.check,
                        size: 20,
                        color: colors.textPrimary,
                      )
                    : null,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onPicked(value);
                  Navigator.of(ctx).pop();
                },
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _pickRestSeconds() async {
    final colors = context.appColors;
    final options = AddExerciseToWorkoutScreen.restDropdownValuesFor(
      _restSeconds,
    );
    await showLiftrSheet<void>(
      context: context,
      title: 'Tempo de descanso',
      builder: (ctx) => LiftrListGroup(
        children: [
          for (final seconds in options)
            Semantics(
              selected: seconds == _restSeconds,
              child: LiftrListRow(
                label: AddExerciseToWorkoutScreen.formatRestOptionLabel(
                  seconds,
                ),
                showChevron: false,
                trailing: seconds == _restSeconds
                    ? LiftrIcon(
                        LiftrIconName.check,
                        size: 20,
                        color: colors.textPrimary,
                      )
                    : null,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _restSeconds = seconds);
                  Navigator.of(ctx).pop();
                },
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    if (_selectedExercise != null) {
      return _buildPrescribeSetsView();
    }

    final exercisesAsync = ref.watch(exerciseListStateProvider);
    final filteredExercisesAsync = exercisesAsync.whenData(
      (exercises) => filterExercises(
        exercises,
        query: _searchQuery,
        selectedMuscle: _selectedMuscle,
      ),
    );
    final hasActiveFilter = _searchQuery.isNotEmpty || _selectedMuscle != null;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            ResponsiveContainer(
              heightFactor: 1,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LiftrEditorialPageHeader(
                    title: 'Exercícios',
                    onBack: () => context.canPop()
                        ? context.pop()
                        : context.go('/training'),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: AppInput(
                      hint: 'Buscar exercício por nome...',
                      controller: _searchController,
                      prefix: Padding(
                        padding: const EdgeInsets.all(12),
                        child: LiftrIcon(
                          LiftrIconName.search,
                          size: 20,
                          color: colors.textTertiary,
                        ),
                      ),
                      suffix: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: LiftrIcon(
                                LiftrIconName.close,
                                size: 18,
                                color: colors.textSecondary,
                              ),
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              tooltip: 'Limpar busca',
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      onChanged: (value) {
                        setState(() => _searchQuery = value);
                      },
                    ),
                  ),
                  MuscleFilterChips(
                    horizontalPadding: 0,
                    selectedMuscle: _selectedMuscle,
                    onSelected: (value) =>
                        setState(() => _selectedMuscle = value),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
            Expanded(
              child: ResponsiveContainer(
                child: filteredExercisesAsync.when(
                  loading: () => const LiftrScreenSkeleton(showHero: false),
                  error: (err, st) => ErrorStateWidget(
                    message: userFacingMessage(
                      err,
                      stackTrace: st,
                      context: 'AddExerciseToWorkoutScreen.build',
                    ),
                    safetyNote: offlineSafetyNoteFor(err),
                    onRetry: () =>
                        ref.read(exerciseListStateProvider.notifier).refresh(),
                  ),
                  data: (exercises) {
                    if (exercises.isEmpty) {
                      return SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            LiftrBlankFiche(
                              title: 'Nenhum exercício encontrado',
                              description: hasActiveFilter
                                  ? 'Tente outro nome ou limpe os filtros.'
                                  : 'Nenhum exercício disponível no catálogo.',
                            ),
                            if (hasActiveFilter) ...[
                              const SizedBox(height: 16),
                              AppButton.secondary(
                                label: _searchQuery.isNotEmpty
                                    ? 'Limpar busca'
                                    : 'Limpar filtros',
                                onPressed: _clearFilters,
                              ),
                            ],
                          ],
                        ),
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: exercises.length,
                      itemBuilder: (context, index) {
                        final exercise = exercises[index];
                        return ExerciseCard(
                          exercise: exercise,
                          margin: EdgeInsets.zero,
                          onTap: () {
                            final recommendedRest = exercise.isCardio
                                ? 0
                                : RestDurationResolver.resolve(
                                    targetRepsMin: _repsMin,
                                    targetRepsMax: _repsMax,
                                    movementPattern: exercise.movementPattern,
                                    primaryMuscleGroup:
                                        exercise.primaryMuscleGroup,
                                    equipment: exercise.equipment,
                                  );
                            setState(() {
                              _selectedExercise = exercise;
                              _restSeconds = recommendedRest;
                            });
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrescribeSetsView() {
    final colors = context.appColors;
    final exercise = _selectedExercise!;
    final isCardio = exercise.isCardio;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          setState(() => _selectedExercise = null);
        }
      },
      child: Scaffold(
        backgroundColor: colors.background,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 40),
            children: [
              ResponsiveContainer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LiftrEditorialPageHeader(
                      title: 'Prescrever séries',
                      onBack: () => setState(() => _selectedExercise = null),
                    ),
                    ExerciseCard(
                      exercise: exercise,
                      margin: EdgeInsets.zero,
                    ),
                    const SizedBox(height: 20),
                    if (isCardio)
                      LiftrListGroup(
                        header: 'Duração do bloco',
                        children: [
                          LiftrListRow(
                            label: 'Duração mínima',
                            value: '$_cardioMinMinutes min',
                            valueColor: colors.primary,
                            onTap: () => _pickNumber(
                              title: 'Duração mínima',
                              current: _cardioMinMinutes,
                              min: 5,
                              max: _cardioMaxMinutes,
                              suffix: 'min',
                              onPicked: (v) =>
                                  setState(() => _cardioMinMinutes = v),
                            ),
                          ),
                          LiftrListRow(
                            label: 'Duração máxima',
                            value: '$_cardioMaxMinutes min',
                            valueColor: colors.primary,
                            onTap: () => _pickNumber(
                              title: 'Duração máxima',
                              current: _cardioMaxMinutes,
                              min: _cardioMinMinutes,
                              max: 120,
                              suffix: 'min',
                              onPicked: (v) =>
                                  setState(() => _cardioMaxMinutes = v),
                            ),
                          ),
                        ],
                      )
                    else ...[
                      LiftrListGroup(
                        header: 'Configuração de séries',
                        children: [
                          _CounterRow(
                            title: 'Aquecimento',
                            subtitle: 'Não entra no volume semanal',
                            value: _warmupSetsCount,
                            onDecrement: _warmupSetsCount > 0
                                ? () => setState(() => _warmupSetsCount--)
                                : null,
                            onIncrement: () =>
                                setState(() => _warmupSetsCount++),
                          ),
                          _CounterRow(
                            title: 'Séries válidas',
                            subtitle: 'Séries principais de trabalho (RIR 1–2)',
                            value: _workingSetsCount,
                            onDecrement: _workingSetsCount > 1
                                ? () => setState(() => _workingSetsCount--)
                                : null,
                            onIncrement: () =>
                                setState(() => _workingSetsCount++),
                          ),
                          LiftrListRow(
                            label: 'Repetições mínimas',
                            value: '$_repsMin reps',
                            valueColor: colors.primary,
                            onTap: () => _pickNumber(
                              title: 'Repetições mínimas',
                              current: _repsMin,
                              min: 1,
                              max: _repsMax,
                              suffix: 'reps',
                              onPicked: (v) => setState(() => _repsMin = v),
                            ),
                          ),
                          LiftrListRow(
                            label: 'Repetições máximas',
                            value: '$_repsMax reps',
                            valueColor: colors.primary,
                            onTap: () => _pickNumber(
                              title: 'Repetições máximas',
                              current: _repsMax,
                              min: _repsMin,
                              max: 50,
                              suffix: 'reps',
                              onPicked: (v) => setState(() => _repsMax = v),
                            ),
                          ),
                          LiftrListRow(
                            label: 'Tempo de descanso',
                            value: AddExerciseToWorkoutScreen
                                .formatRestOptionLabel(_restSeconds),
                            valueColor: colors.primary,
                            onTap: _pickRestSeconds,
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 32),
                    AppButton.primary(
                      label: 'Adicionar à ficha',
                      liftrIcon: LiftrIconName.check,
                      isLoading: _isLoading,
                      onPressed: _submit,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CounterRow extends StatelessWidget {
  const _CounterRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onDecrement,
    required this.onIncrement,
  });

  final String title;
  final String subtitle;
  final int value;
  final VoidCallback? onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: context.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: context.textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: LiftrIcon(
                  LiftrIconName.minus,
                  size: 20,
                  color: onDecrement != null
                      ? colors.textPrimary
                      : colors.textDisabled,
                ),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                tooltip: 'Diminuir $title',
                onPressed: onDecrement,
              ),
              SizedBox(
                width: 28,
                child: Text(
                  '$value',
                  textAlign: TextAlign.center,
                  style: context.textTheme.titleMedium?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                    fontFeatures: AppTypography.tabularFeatures,
                  ),
                ),
              ),
              IconButton(
                icon: LiftrIcon(
                  LiftrIconName.plus,
                  size: 20,
                  color: colors.textPrimary,
                ),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                tooltip: 'Aumentar $title',
                onPressed: onIncrement,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
