import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/app_input.dart';
import 'package:personal_fitness_os/core/widgets/liftr_editorial_page_header.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_list_group.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/providers/exercise_providers.dart';

class CreateCustomExerciseScreen extends ConsumerStatefulWidget {
  const CreateCustomExerciseScreen({super.key});

  @override
  ConsumerState<CreateCustomExerciseScreen> createState() =>
      _CreateCustomExerciseScreenState();
}

class _CreateCustomExerciseScreenState
    extends ConsumerState<CreateCustomExerciseScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _instructionsController;
  late final TextEditingController _mistakesController;
  late final TextEditingController _videoUrlController;
  late final TextEditingController _notesController;

  String? _selectedPrimaryMuscle;
  bool _primaryMuscleMissing = false;
  final List<String> _selectedSecondaryMuscles = [];
  String? _selectedEquipment;
  String? _selectedMovementPattern;
  bool _isLoading = false;

  static const List<Map<String, String>> primaryMuscles = [
    {'key': 'chest', 'label': 'Peito'},
    {'key': 'back', 'label': 'Costas'},
    {'key': 'quadriceps', 'label': 'Quadríceps'},
    {'key': 'hamstrings', 'label': 'Posterior de Coxa'},
    {'key': 'glutes', 'label': 'Glúteos'},
    {'key': 'calves', 'label': 'Panturrilhas'},
    {'key': 'anterior_deltoid', 'label': 'Deltoide Anterior (Ombro)'},
    {'key': 'lateral_deltoid', 'label': 'Deltoide Lateral (Ombro)'},
    {'key': 'posterior_deltoid', 'label': 'Deltoide Posterior (Ombro)'},
    {'key': 'biceps', 'label': 'Bíceps'},
    {'key': 'triceps', 'label': 'Tríceps'},
    {'key': 'forearms', 'label': 'Antebraço'},
    {'key': 'abs', 'label': 'Abdômen / Core'},
    {'key': 'obliques', 'label': 'Oblíquos'},
    {'key': 'lower_back', 'label': 'Lombar'},
    {'key': 'traps', 'label': 'Trapézio'},
  ];

  static const List<Map<String, String>> equipments = [
    {'key': 'barbell', 'label': 'Livre (barra)'},
    {'key': 'dumbbell', 'label': 'Livre (halteres)'},
    {'key': 'machine', 'label': 'Máquina'},
    {'key': 'cable', 'label': 'Polia / Cabo'},
    {'key': 'bodyweight', 'label': 'Peso corporal'},
    {'key': 'smith_machine', 'label': 'Smith'},
    {'key': 'kettlebell', 'label': 'Livre (kettlebell)'},
    {'key': 'band', 'label': 'Elástico'},
  ];

  static const List<Map<String, String>> movementPatterns = [
    {'key': 'horizontal_push', 'label': 'Empurrar Horizontal (Supino)'},
    {'key': 'horizontal_pull', 'label': 'Puxar Horizontal (Remada)'},
    {'key': 'vertical_push', 'label': 'Empurrar Vertical (Desenvolvimento)'},
    {'key': 'vertical_pull', 'label': 'Puxar Vertical (Puxada/Barra)'},
    {'key': 'squat', 'label': 'Agachamento / Flexão de Joelho'},
    {'key': 'hip_hinge', 'label': 'Extensão de Quadril (Stiff/Terra)'},
    {'key': 'lunge', 'label': 'Passada / Avanço Unilateral'},
    {'key': 'isolation', 'label': 'Isolamento Articular'},
    {'key': 'rotation', 'label': 'Rotação / Anti-rotação'},
    {'key': 'carry', 'label': 'Carregamento / Transporte'},
    {'key': 'isometric', 'label': 'Isometria / Por tempo'},
    {'key': 'cardio', 'label': 'Cardio (tempo)'},
  ];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _instructionsController = TextEditingController();
    _mistakesController = TextEditingController();
    _videoUrlController = TextEditingController();
    _notesController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _instructionsController.dispose();
    _mistakesController.dispose();
    _videoUrlController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String? _labelFor(List<Map<String, String>> options, String? key) {
    if (key == null) return null;
    for (final option in options) {
      if (option['key'] == key) return option['label'];
    }
    return key;
  }

  void _showOptionPicker({
    required String title,
    required List<Map<String, String>> options,
    required String? currentKey,
    required ValueChanged<String?> onSelect,
    bool allowClear = false,
  }) {
    showLiftrSheet<void>(
      context: context,
      title: title,
      builder: (ctx) {
        final colors = ctx.appColors;
        return LiftrListGroup(
          children: [
            if (allowClear && currentKey != null)
              LiftrListRow(
                label: 'Nenhum',
                showChevron: false,
                onTap: () {
                  onSelect(null);
                  Navigator.pop(ctx);
                },
              ),
            for (final option in options)
              Semantics(
                selected: option['key'] == currentKey,
                button: true,
                child: LiftrListRow(
                  label: option['label']!,
                  showChevron: false,
                  trailing: option['key'] == currentKey
                      ? LiftrIcon(LiftrIconName.check, color: colors.primary)
                      : null,
                  onTap: () {
                    onSelect(option['key']);
                    Navigator.pop(ctx);
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _submit() async {
    if (_isLoading) return;
    final formValid = _formKey.currentState!.validate();
    if (_selectedPrimaryMuscle == null) {
      setState(() => _primaryMuscleMissing = true);
      context.showSnackBar(
        'Por favor, selecione o grupo muscular principal.',
        isError: true,
      );
      return;
    }
    if (!formValid) return;

    setState(() => _isLoading = true);

    final useCase = ref.read(createCustomExerciseUseCaseProvider);
    final result = await useCase.execute(
      name: _nameController.text.trim(),
      primaryMuscleGroup: _selectedPrimaryMuscle!,
      secondaryMuscles: _selectedSecondaryMuscles.isEmpty
          ? null
          : _selectedSecondaryMuscles,
      equipment: _selectedEquipment,
      movementPattern: _selectedMovementPattern,
      instructions: _instructionsController.text.trim().isEmpty
          ? null
          : _instructionsController.text.trim(),
      commonMistakes: _mistakesController.text.trim().isEmpty
          ? null
          : _mistakesController.text.trim(),
      videoUrl: _videoUrlController.text.trim().isEmpty
          ? null
          : _videoUrlController.text.trim(),
      personalNotes: _notesController.text.trim().isEmpty
          ? null
          : _notesController.text.trim(),
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    result.fold(
      (created) {
        ref.read(exerciseListStateProvider.notifier).refresh();
        context.showSnackBar(
          'Exercício "${created.name}" cadastrado com sucesso!',
        );
        context.pop();
      },
      (failure) {
        context.showSnackBar(
          'Erro ao salvar exercício: ${failure.message}',
          isError: true,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final primaryLabel = _labelFor(primaryMuscles, _selectedPrimaryMuscle);
    final equipmentLabel = _labelFor(equipments, _selectedEquipment);
    final patternLabel = _labelFor(movementPatterns, _selectedMovementPattern);

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(0, 12, 0, 40),
            child: ResponsiveContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LiftrEditorialPageHeader(
                    title: 'Novo exercício',
                    onBack: () => context.pop(),
                  ),
                  Text(
                    'Informações Principais',
                    style: context.textTheme.titleMedium?.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),

                  AppInput(
                    label: 'Nome do Exercício *',
                    hint: 'Ex: Supino Reto com Halteres',
                    controller: _nameController,
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return 'Informe o nome do exercício';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 18),

                  _RuledPickerField(
                    label: 'Grupo Muscular Principal *',
                    value: primaryLabel,
                    placeholder: 'Selecione o músculo principal...',
                    hasError: _primaryMuscleMissing,
                    onTap: () => _showOptionPicker(
                      title: 'Grupo muscular principal',
                      options: primaryMuscles,
                      currentKey: _selectedPrimaryMuscle,
                      onSelect: (val) {
                        setState(() {
                          _selectedPrimaryMuscle = val;
                          _primaryMuscleMissing = false;
                          _selectedSecondaryMuscles.remove(val);
                        });
                      },
                    ),
                  ),
                  if (_primaryMuscleMissing) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Selecione o grupo muscular principal.',
                      style: context.textTheme.labelSmall?.copyWith(
                        color: colors.danger,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),

                  Text(
                    'Músculos Secundários (Opcional)',
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: colors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: primaryMuscles
                        .where((m) => m['key'] != _selectedPrimaryMuscle)
                        .map((m) {
                          final key = m['key']!;
                          final label = m['label']!;
                          final isSelected = _selectedSecondaryMuscles.contains(
                            key,
                          );
                          return Semantics(
                            label: label,
                            selected: isSelected,
                            button: true,
                            child: Material(
                              color: isSelected
                                  ? colors.textPrimary
                                  : colors.surfaceSubtle,
                              shape: const StadiumBorder(),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                customBorder: const StadiumBorder(),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    if (isSelected) {
                                      _selectedSecondaryMuscles.remove(key);
                                    } else {
                                      _selectedSecondaryMuscles.add(key);
                                    }
                                  });
                                },
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minHeight: 48,
                                    minWidth: 48,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  child: Text(
                                    label,
                                    style: context.textTheme.labelSmall
                                        ?.copyWith(
                                      color: isSelected
                                          ? colors.background
                                          : colors.textPrimary,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        })
                        .toList(),
                  ),
                  const SizedBox(height: 24),
                  Divider(height: 1, color: colors.divider),
                  const SizedBox(height: 20),

                  Text(
                    'Biomecânica & Equipamento',
                    style: context.textTheme.titleMedium?.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),

                  _RuledPickerField(
                    label: 'Equipamento',
                    value: equipmentLabel,
                    placeholder: 'Selecione o equipamento (opcional)...',
                    onTap: () => _showOptionPicker(
                      title: 'Equipamento',
                      options: equipments,
                      currentKey: _selectedEquipment,
                      allowClear: true,
                      onSelect: (val) =>
                          setState(() => _selectedEquipment = val),
                    ),
                  ),
                  const SizedBox(height: 16),

                  _RuledPickerField(
                    label: 'Padrão de Movimento',
                    value: patternLabel,
                    placeholder:
                        'Selecione o padrão de movimento (opcional)...',
                    onTap: () => _showOptionPicker(
                      title: 'Padrão de movimento',
                      options: movementPatterns,
                      currentKey: _selectedMovementPattern,
                      allowClear: true,
                      onSelect: (val) =>
                          setState(() => _selectedMovementPattern = val),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Divider(height: 1, color: colors.divider),
                  const SizedBox(height: 20),

                  Text(
                    'Instruções & Vídeo',
                    style: context.textTheme.titleMedium?.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),

                  AppInput(
                    label: 'Instruções de Execução',
                    hint:
                        'Passo a passo de como executar o movimento corretamente...',
                    controller: _instructionsController,
                    maxLines: 3,
                    keyboardType: TextInputType.multiline,
                  ),
                  const SizedBox(height: 16),

                  AppInput(
                    label: 'Erros Comuns',
                    hint: 'Ex: Projetar cotovelos para fora, arquear lombar...',
                    controller: _mistakesController,
                    maxLines: 2,
                    keyboardType: TextInputType.multiline,
                  ),
                  const SizedBox(height: 16),

                  AppInput(
                    label: 'Link do Vídeo (YouTube / URL)',
                    hint: 'https://youtube.com/watch?v=...',
                    controller: _videoUrlController,
                    keyboardType: TextInputType.url,
                  ),
                  const SizedBox(height: 16),

                  AppInput(
                    label: 'Minhas Anotações Iniciais',
                    hint: 'Ajustes pessoais ou observações...',
                    controller: _notesController,
                    maxLines: 2,
                    keyboardType: TextInputType.multiline,
                  ),
                  const SizedBox(height: 32),

                  AppButton.primary(
                    label: 'Salvar Exercício',
                    liftrIcon: LiftrIconName.check,
                    isLoading: _isLoading,
                    onPressed: _submit,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RuledPickerField extends StatelessWidget {
  const _RuledPickerField({
    required this.label,
    required this.value,
    required this.placeholder,
    required this.onTap,
    this.hasError = false,
  });

  final String label;
  final String? value;
  final String placeholder;
  final VoidCallback onTap;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: context.textTheme.bodyMedium?.copyWith(
            color: colors.textSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        Semantics(
          label: '$label: ${value ?? placeholder}',
          button: true,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: hasError ? colors.danger : colors.divider,
                    width: hasError ? 1.5 : 1,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      value ?? placeholder,
                      style: context.textTheme.bodyLarge?.copyWith(
                        color: value != null
                            ? colors.textPrimary
                            : colors.textTertiary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  LiftrIcon(
                    LiftrIconName.chevronDown,
                    size: 18,
                    color: colors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
