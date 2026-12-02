import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/workout_card_palette.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/app_input.dart';
import 'package:personal_fitness_os/core/widgets/liftr_editorial_page_header.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/workout_card_colors_provider.dart';

class AddWorkoutScreen extends ConsumerStatefulWidget {
  const AddWorkoutScreen({required this.planId, super.key});

  final String planId;

  @override
  ConsumerState<AddWorkoutScreen> createState() => _AddWorkoutScreenState();
}

class _AddWorkoutScreenState extends ConsumerState<AddWorkoutScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _durationController;
  late final TextEditingController _notesController;

  int? _selectedColorIndex;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _durationController = TextEditingController(text: '60');
    _notesController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _durationController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit(int effectiveColorIndex) async {
    if (_isLoading || !_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final duration = int.tryParse(_durationController.text.trim());
    final useCase = ref.read(addWorkoutToPlanUseCaseProvider);
    final result = await useCase.execute(
      trainingPlanId: widget.planId,
      name: _nameController.text.trim(),
      dayOfWeek: null,
      estimatedDurationMinutes: duration,
      notes: _notesController.text.trim().isEmpty
          ? null
          : _notesController.text.trim(),
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    result.fold(
      (created) {
        ref
            .read(workoutCardColorsProvider.notifier)
            .setColorIndex(created.id, effectiveColorIndex);
        ref.invalidate(trainingPlanDetailProvider(widget.planId));
        ref.read(trainingPlansStateProvider.notifier).refresh();
        ref.invalidate(dashboardDataProvider);
        context.showSnackBar('Ficha "${created.name}" adicionada.');
        context.pop();
      },
      (failure) {
        context.showSnackBar(
          'Erro ao adicionar ficha: ${failure.message}',
          isError: true,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final existingCount =
        ref
            .watch(trainingPlansStateProvider)
            .asData
            ?.value
            .where((p) => p.id == widget.planId)
            .firstOrNull
            ?.workouts
            .length ??
        0;
    final effectiveColorIndex =
        _selectedColorIndex ?? existingCount % WorkoutCardPalette.colors.length;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 40),
            children: [
              ResponsiveContainer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LiftrEditorialPageHeader(
                      title: 'Nova ficha',
                      onBack: () => context.canPop()
                          ? context.pop()
                          : context.go('/training'),
                    ),
                    AppInput(
                      label: 'Nome da ficha',
                      hint: 'Ex: Lower B, Upper A, Superior...',
                      controller: _nameController,
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return 'Informe o nome da ficha';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Cor da ficha no baralho',
                      style: context.textTheme.labelMedium?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (var i = 0; i < WorkoutCardPalette.colors.length; i++)
                          Semantics(
                            button: true,
                            selected: effectiveColorIndex == i,
                            label: 'Cor ${WorkoutCardPalette.nameForIndex(i)}',
                            child: InkWell(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _selectedColorIndex = i);
                              },
                              borderRadius: BorderRadius.circular(
                                radius.medium,
                              ),
                              child: Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: WorkoutCardPalette.colors[i],
                                  borderRadius: BorderRadius.circular(
                                    radius.medium,
                                  ),
                                  border: Border.all(
                                    color: effectiveColorIndex == i
                                        ? colors.textPrimary
                                        : WorkoutCardPalette.ink.withValues(
                                            alpha: 0.2,
                                          ),
                                    width: effectiveColorIndex == i ? 2.5 : 1,
                                  ),
                                ),
                                child: effectiveColorIndex == i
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
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    AppInput(
                      label: 'Duração estimada (minutos)',
                      hint: '60',
                      controller: _durationController,
                      keyboardType: TextInputType.number,
                      validator: (val) {
                        if (val != null && val.trim().isNotEmpty) {
                          final num = int.tryParse(val.trim());
                          if (num == null || num <= 0) {
                            return 'Informe uma duração válida em minutos';
                          }
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    AppInput(
                      label: 'Orientações gerais (opcional)',
                      hint:
                          'Ex: Foco em posterior de coxa e glúteos...',
                      controller: _notesController,
                      maxLines: 2,
                      keyboardType: TextInputType.multiline,
                    ),
                    const SizedBox(height: 32),
                    AppButton.primary(
                      label: 'Adicionar ficha',
                      liftrIcon: LiftrIconName.check,
                      isLoading: _isLoading,
                      onPressed: () => _submit(effectiveColorIndex),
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
