import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/app_input.dart';
import 'package:personal_fitness_os/core/widgets/error_widget.dart';
import 'package:personal_fitness_os/core/widgets/liftr_blank_fiche.dart';
import 'package:personal_fitness_os/core/widgets/liftr_editorial_page_header.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/loading_widget.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/providers/exercise_providers.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/widgets/exercise_card.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/widgets/muscle_filter_chips.dart';

class ExerciseListScreen extends ConsumerStatefulWidget {
  const ExerciseListScreen({super.key});

  @override
  ConsumerState<ExerciseListScreen> createState() => _ExerciseListScreenState();
}

class _ExerciseListScreenState extends ConsumerState<ExerciseListScreen> {
  late final TextEditingController _searchController;
  String _searchQuery = '';
  String? _selectedMuscle;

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

  @override
  Widget build(BuildContext context) {
    final exercisesAsync = ref.watch(exerciseListStateProvider);
    final hasActiveFilter = _searchQuery.isNotEmpty || _selectedMuscle != null;

    return Scaffold(
      backgroundColor: context.appColors.background,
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
                    onBack: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/');
                      }
                    },
                  ),
                  // Search input
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: AppInput(
                      hint: 'Buscar exercício por nome...',
                      controller: _searchController,
                      prefix: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: LiftrIcon(
                          LiftrIconName.search,
                          size: 18,
                          color: context.appColors.textTertiary,
                        ),
                      ),
                      suffix: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: LiftrIcon(
                                LiftrIconName.close,
                                size: 18,
                                color: context.appColors.textSecondary,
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

                  // Muscle group filter chips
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

            // Exercise List content
            Expanded(
              child: ResponsiveContainer(
                child: exercisesAsync.hasError && !exercisesAsync.hasValue
                    ? LayoutBuilder(
                        builder: (context, constraints) => RefreshIndicator(
                          color: context.appColors.primary,
                          onRefresh: () async {
                            await ref
                                .read(exerciseListStateProvider.notifier)
                                .refresh();
                          },
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: constraints.maxHeight,
                                ),
                                child: ErrorStateWidget(
                                  message: userFacingMessage(
                                    exercisesAsync.error!,
                                    stackTrace: exercisesAsync.stackTrace,
                                    context: 'ExerciseListScreen.build',
                                  ),
                                  safetyNote: offlineSafetyNoteFor(
                                    exercisesAsync.error!,
                                  ),
                                  onRetry: () => ref
                                      .read(exerciseListStateProvider.notifier)
                                      .refresh(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : exercisesAsync.when(
                        skipLoadingOnRefresh: exercisesAsync.hasValue,
                        skipError: exercisesAsync.hasValue,
                        loading: () => const LoadingWidget(),
                        error: (error, st) => ErrorStateWidget(
                          message: userFacingMessage(
                            error,
                            stackTrace: st,
                            context: 'ExerciseListScreen.build',
                          ),
                          safetyNote: offlineSafetyNoteFor(error),
                          onRetry: () => ref
                              .read(exerciseListStateProvider.notifier)
                              .refresh(),
                        ),
                        data: (allExercises) {
                          final exercises = filterExercises(
                            allExercises,
                            query: _searchQuery,
                            selectedMuscle: _selectedMuscle,
                          );
                          Future<void> refreshExercises() async {
                            final hadData = ref
                                .read(exerciseListStateProvider)
                                .hasValue;
                            final failure = await ref
                                .read(exerciseListStateProvider.notifier)
                                .refresh();
                            if (failure != null && hadData && context.mounted) {
                              final msg = userFacingMessage(
                                failure,
                                stackTrace: failure.stackTrace,
                                context: 'ExerciseListScreen.refreshExercises',
                              );
                              context.showSnackBar(
                                '$msg Mostrando dados salvos.',
                              );
                            }
                          }

                          if (exercises.isEmpty) {
                            return RefreshIndicator(
                              onRefresh: refreshExercises,
                              color: context.appColors.primary,
                              child: ListView(
                                physics:
                                    const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 24,
                                ),
                                children: [
                                  LiftrBlankFiche(
                                    title: 'Nenhum exercício encontrado',
                                    description: hasActiveFilter
                                        ? 'Tente buscar por outro nome ou limpar os filtros aplicados.'
                                        : 'Nenhum exercício cadastrado no momento.',
                                  ),
                                  const SizedBox(height: 16),
                                  AppButton.primary(
                                    label: _searchQuery.isNotEmpty
                                        ? 'Limpar busca'
                                        : (hasActiveFilter
                                              ? 'Limpar Filtros'
                                              : 'Criar Exercício'),
                                    onPressed: hasActiveFilter
                                        ? _clearFilters
                                        : () => context.push('/exercises/new'),
                                  ),
                                ],
                              ),
                            );
                          }

                          return RefreshIndicator(
                            onRefresh: refreshExercises,
                            color: context.appColors.primary,
                            child: ListView.builder(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.only(
                                top: 4,
                                bottom: 20,
                              ),
                              itemCount: exercises.length,
                              itemBuilder: (context, index) {
                                final exercise = exercises[index];
                                return ExerciseCard(
                                  exercise: exercise,
                                  onTap: () =>
                                      context.push('/exercises/${exercise.id}'),
                                );
                              },
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.appColors.background,
            border: Border(
              top: BorderSide(color: context.appColors.divider),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: ResponsiveContainer(
              heightFactor: 1,
              padding: EdgeInsets.zero,
              child: AppButton.secondary(
                label: 'Novo exercício',
                liftrIcon: LiftrIconName.plus,
                onPressed: () => context.push('/exercises/new'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
