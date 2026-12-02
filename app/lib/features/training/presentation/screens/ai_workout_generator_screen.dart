import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/network/connectivity_providers.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/theme/workout_card_palette.dart';
import 'package:personal_fitness_os/core/utils/pt_br_copy_utils.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/app_input.dart';
import 'package:personal_fitness_os/core/widgets/liftr_brand_mark.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_list_group.dart';
import 'package:personal_fitness_os/core/widgets/liftr_progress_bar.dart';
import 'package:personal_fitness_os/core/widgets/liftr_workout_card.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/providers/exercise_providers.dart';
import 'package:personal_fitness_os/features/settings/presentation/providers/settings_providers.dart';
import 'package:personal_fitness_os/features/training/data/datasources/ai_workout_remote_datasource.dart';
import 'package:personal_fitness_os/features/training/domain/constants/split_presets.dart';
import 'package:personal_fitness_os/features/training/domain/entities/ai_generated_plan.dart';
import 'package:personal_fitness_os/features/training/domain/entities/ai_workout_request.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/ai_workout_providers.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';

class AiWorkoutGeneratorScreen extends ConsumerStatefulWidget {
  const AiWorkoutGeneratorScreen({super.key});

  @override
  ConsumerState<AiWorkoutGeneratorScreen> createState() =>
      _AiWorkoutGeneratorScreenState();
}

class _AiWorkoutGeneratorScreenState
    extends ConsumerState<AiWorkoutGeneratorScreen> {
  static const int _totalSteps = 5;
  static const List<String> _muscleFocusOptions = [
    'Glúteos',
    'Pernas',
    'Costas',
    'Peito',
    'Ombros',
    'Braços',
    'Core',
  ];

  int _step = 0;

  // Wizard study state
  late AiWorkoutGoal _goal;
  late AiWorkoutExperience _experience;
  AiEquipmentAccess _equipmentAccess = AiEquipmentAccess.fullGym;
  late int _daysPerWeek;
  int _sessionMinutes = 60;
  String? _preferredSplit;
  final Set<String> _focusMuscles = {};
  bool _includeCardio = true;
  int _cardioMinutes = 15;
  late String _biologicalSex;
  final TextEditingController _restrictionsController = TextEditingController();

  // Generation & persistence state
  bool _isGenerating = false;
  bool _isApplying = false;
  String? _errorMessage;
  GeneratedTrainingPlan? _generatedPlan;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(userSettingsProvider);
    _goal = switch (settings.goal) {
      UserGoal.bulking => AiWorkoutGoal.hypertrophy,
      UserGoal.cutting => AiWorkoutGoal.fatLoss,
      UserGoal.maintenance => AiWorkoutGoal.recomposition,
    };
    _experience = switch (settings.experience) {
      UserExperience.beginner => AiWorkoutExperience.beginner,
      UserExperience.intermediate => AiWorkoutExperience.intermediate,
      UserExperience.advanced => AiWorkoutExperience.advanced,
    };
    _daysPerWeek = settings.trainingDaysPerWeek.clamp(2, 6);
    _biologicalSex = settings.biologicalSex;
  }

  @override
  void dispose() {
    _restrictionsController.dispose();
    super.dispose();
  }

  void _handleBack() {
    if (_isGenerating || _isApplying) return;
    HapticFeedback.lightImpact();

    if (_generatedPlan != null || _errorMessage != null) {
      setState(() {
        _generatedPlan = null;
        _errorMessage = null;
      });
      return;
    }

    if (_step > 0) {
      setState(() => _step--);
      return;
    }

    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/training');
    }
  }

  void _nextStep() {
    HapticFeedback.lightImpact();
    if (_step < _totalSteps - 1) {
      setState(() => _step++);
    } else {
      _generatePlan();
    }
  }

  AiWorkoutRequest _buildRequest() {
    return AiWorkoutRequest(
      goal: _goal,
      experience: _experience,
      daysPerWeek: _daysPerWeek,
      sessionMinutes: _sessionMinutes,
      preferredSplit: _preferredSplit,
      focusMuscles: _focusMuscles.toList(),
      equipmentAccess: _equipmentAccess,
      includeCardio: _includeCardio,
      cardioMinutesPerSession: _cardioMinutes,
      restrictionsNotes: _restrictionsController.text.trim(),
      biologicalSex: _biologicalSex,
    );
  }

  Future<void> _generatePlan() async {
    if (_isGenerating) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _isGenerating = true;
      _errorMessage = null;
    });

    try {
      final remote = ref.read(aiWorkoutRemoteDataSourceProvider);
      final plan = await remote.generatePlan(_buildRequest());
      if (!mounted) return;
      setState(() {
        _generatedPlan = plan;
        _isGenerating = false;
      });
    } on AiWorkoutException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _isGenerating = false;
      });
    } catch (e, st) {
      if (!mounted) return;
      setState(() {
        _errorMessage = userFacingMessage(
          e,
          stackTrace: st,
          context: 'AiWorkoutGeneratorScreen._generatePlan',
        );
        _isGenerating = false;
      });
    }
  }

  Future<void> _applyGeneratedPlan() async {
    final plan = _generatedPlan;
    if (plan == null || _isApplying) return;

    HapticFeedback.mediumImpact();
    setState(() => _isApplying = true);

    final result = await ref
        .read(planPersisterServiceProvider)
        .persistPlan(plan, activateImmediately: true);

    if (!mounted) return;
    setState(() => _isApplying = false);

    result.fold(
      (saved) {
        ref.read(trainingPlansStateProvider.notifier).refresh();
        ref.read(exerciseListStateProvider.notifier).refresh();
        ref.invalidate(dashboardDataProvider);
        context.showSnackBar('Programa "${saved.name}" criado e ativado.');
        context.go('/training');
      },
      (failure) {
        context.showSnackBar(
          userFacingMessage(
            failure,
            context: 'AiWorkoutGeneratorScreen._applyGeneratedPlan',
          ),
          isError: true,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isOffline = ref.watch(isOfflineModeProvider);
    final showWizard =
        !isOffline &&
        !_isGenerating &&
        _errorMessage == null &&
        _generatedPlan == null;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 18, 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Voltar',
                    onPressed: _handleBack,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: LiftrIcon(
                      LiftrIconName.back,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: showWizard
                        ? LiftrProgressBar(
                            progress: (_step + 1) / _totalSteps,
                            height: 4,
                            color: colors.textPrimary,
                          )
                        : Text(
                            'Montar programa com IA',
                            style: context.textTheme.labelMedium?.copyWith(
                              color: colors.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                  ),
                  if (showWizard) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Passo ${_step + 1} de $_totalSteps',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: context.textTheme.labelMedium?.copyWith(
                          color: colors.textSecondary,
                          fontFeatures: AppTypography.tabularFeatures,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: ResponsiveContainer(
                  child: _buildBodyContent(context, isOffline: isOffline),
                ),
              ),
            ),
            if (showWizard)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: ResponsiveContainer(
                  padding: EdgeInsets.zero,
                  child: AppButton.primary(
                    label: _step == _totalSteps - 1
                        ? 'Gerar treino com IA'
                        : 'Continuar',
                    liftrIcon: _step == _totalSteps - 1
                        ? LiftrIconName.check
                        : null,
                    onPressed: _nextStep,
                  ),
                ),
              )
            else if (_generatedPlan != null)
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                decoration: BoxDecoration(
                  color: colors.background,
                  border: Border(top: BorderSide(color: colors.divider)),
                ),
                child: ResponsiveContainer(
                  padding: EdgeInsets.zero,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppButton.primary(
                        label: 'Aplicar este treino',
                        liftrIcon: LiftrIconName.check,
                        isLoading: _isApplying,
                        onPressed: _isApplying ? null : _applyGeneratedPlan,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 16,
                        runSpacing: 4,
                        children: [
                          AppButton.text(
                            label: 'Gerar outra opção',
                            liftrIcon: LiftrIconName.refresh,
                            onPressed: _isApplying ? null : _generatePlan,
                          ),
                          AppButton.text(
                            label: 'Ajustar respostas',
                            liftrIcon: LiftrIconName.edit,
                            onPressed: _isApplying
                                ? null
                                : () => setState(() => _generatedPlan = null),
                          ),
                        ],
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

  Widget _buildBodyContent(BuildContext context, {required bool isOffline}) {
    if (_isGenerating) {
      return _buildGeneratingState(context);
    }
    if (_errorMessage != null) {
      return _buildErrorState(context, _errorMessage!);
    }
    if (_generatedPlan != null) {
      return _buildPreviewState(context, _generatedPlan!);
    }
    if (isOffline) {
      return _buildOfflineState(context);
    }

    switch (_step) {
      case 0:
        return _buildGoalStep(context);
      case 1:
        return _buildExperienceAndEquipmentStep(context);
      case 2:
        return _buildScheduleAndSplitStep(context);
      case 3:
        return _buildFocusAndCardioStep(context);
      default:
        return _buildRestrictionsAndSummaryStep(context);
    }
  }

  Widget _buildOfflineState(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(radius.large),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: LiftrIcon(
              LiftrIconName.wifiOff,
              size: 32,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Sem internet no momento',
            style: context.textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'A criação de treino com IA precisa de conexão para montar e personalizar suas fichas.',
            style: context.textTheme.bodyMedium?.copyWith(
              color: colors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          AppButton.secondary(label: 'Voltar', onPressed: _handleBack),
        ],
      ),
    );
  }

  Widget _buildStepHeader(
    BuildContext context, {
    required String title,
    required String subtitle,
  }) {
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: context.textTheme.displaySmall),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: context.textTheme.bodyMedium?.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildGoalStep(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildStepHeader(
          context,
          title: 'Qual é o foco principal deste treino?',
          subtitle:
              'Calibramos volume de séries, faixas de repetições e intervalos para o seu objetivo.',
        ),
        LiftrListGroup(
          children: [
            for (final g in AiWorkoutGoal.values)
              _RuledOptionRow(
                title: g.label,
                subtitle: g.subtitle,
                selected: _goal == g,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _goal = g);
                },
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildExperienceAndEquipmentStep(BuildContext context) {
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildStepHeader(
          context,
          title: 'Experiência e equipamentos',
          subtitle:
              'Adequamos a complexidade dos exercícios e o volume semanal ao que você tem disponível.',
        ),
        Text(
          'Nível de experiência',
          style: context.textTheme.labelMedium?.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        LiftrListGroup(
          children: [
            for (final exp in AiWorkoutExperience.values)
              _RuledOptionRow(
                title: exp.label,
                subtitle: exp.subtitle,
                selected: _experience == exp,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _experience = exp);
                },
              ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          'Estrutura disponível',
          style: context.textTheme.labelMedium?.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        LiftrListGroup(
          children: [
            for (final eq in AiEquipmentAccess.values)
              _RuledOptionRow(
                title: eq.label,
                subtitle: eq.subtitle,
                selected: _equipmentAccess == eq,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _equipmentAccess = eq);
                },
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildScheduleAndSplitStep(BuildContext context) {
    final colors = context.appColors;
    final splitsForDays = SplitPresets.forDays(_daysPerWeek);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildStepHeader(
          context,
          title: 'Frequência, duração e divisão',
          subtitle:
              'Escolha quantos dias você treina e se prefere alguma divisão específica.',
        ),
        Text(
          'Dias por semana',
          style: context.textTheme.labelMedium?.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [2, 3, 4, 5, 6].map((days) {
            return _V3PillChip(
              label: '$days dias',
              selected: _daysPerWeek == days,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _daysPerWeek = days;
                  _preferredSplit = null;
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 20),
        Text(
          'Tempo por sessão',
          style: context.textTheme.labelMedium?.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [40, 50, 60, 75, 90].map((mins) {
            return _V3PillChip(
              label: '$mins min',
              selected: _sessionMinutes == mins,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _sessionMinutes = mins);
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 20),
        Text(
          'Divisão de treino',
          style: context.textTheme.labelMedium?.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        LiftrListGroup(
          children: [
            _RuledOptionRow(
              title: 'Sugestão automática da IA',
              subtitle:
                  'Escolher a melhor divisão para $_daysPerWeek dias/semana',
              selected: _preferredSplit == null,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _preferredSplit = null);
              },
            ),
            for (final preset in splitsForDays)
              _RuledOptionRow(
                title: preset.name,
                subtitle: preset.focusTag == null
                    ? preset.queueDescription
                    : '${preset.focusTag} · ${preset.queueDescription}',
                selected: _preferredSplit == preset.name,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _preferredSplit = preset.name);
                },
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildFocusAndCardioStep(BuildContext context) {
    final colors = context.appColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildStepHeader(
          context,
          title: 'Grupos prioritários e cardio',
          subtitle:
              'Marque até 3 grupos musculares caso queira dar foco extra (opcional) e configure seu cardio.',
        ),
        Text(
          'Ênfase muscular (opcional)',
          style: context.textTheme.labelMedium?.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _muscleFocusOptions.map((muscle) {
            final selected = _focusMuscles.contains(muscle);
            return _V3PillChip(
              label: muscle,
              selected: selected,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  if (selected) {
                    _focusMuscles.remove(muscle);
                  } else if (_focusMuscles.length < 3) {
                    _focusMuscles.add(muscle);
                  }
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 24),
        Text(
          'Cardio',
          style: context.textTheme.labelMedium?.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        LiftrListGroup(
          children: [
            LiftrListRow.toggle(
              label: 'Incluir cardio nas sessões',
              subtitle: 'Registrado em minutos para comparação semanal',
              value: _includeCardio,
              onChanged: (val) {
                HapticFeedback.selectionClick();
                setState(() => _includeCardio = val);
              },
            ),
          ],
        ),
        if (_includeCardio) ...[
          const SizedBox(height: 14),
          Text(
            'Duração alvo por sessão',
            style: context.textTheme.labelMedium?.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [10, 15, 20, 30, 40].map((mins) {
              return _V3PillChip(
                label: '$mins min',
                selected: _cardioMinutes == mins,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _cardioMinutes = mins);
                },
              );
            }).toList(),
          ),
        ],
      ],
    );
  }

  Widget _buildRestrictionsAndSummaryStep(BuildContext context) {
    final colors = context.appColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildStepHeader(
          context,
          title: 'Alguma restrição ou preferência?',
          subtitle:
              'Informe dores articulares, exercícios que prefere evitar ou qualquer detalhe adicional.',
        ),
        AppInput(
          key: const Key('ai_restrictions_input'),
          controller: _restrictionsController,
          minLines: 2,
          maxLines: 4,
          hint:
              'Ex: desconforto no ombro, foco em glúteos e posterior, evitar agachamento livre...',
          fillColor: colors.surfaceSubtle,
        ),
        const SizedBox(height: 20),
        LiftrListGroup(
          header: 'Resumo do perfil',
          children: [
            LiftrListRow(
              label: 'Objetivo',
              value: _goal.label,
              showChevron: false,
            ),
            LiftrListRow(
              label: 'Experiência',
              value: _experience.label,
              showChevron: false,
            ),
            LiftrListRow(
              label: 'Estrutura',
              value: _equipmentAccess.label,
              showChevron: false,
            ),
            LiftrListRow(
              label: 'Rotina',
              value: '$_daysPerWeek dias/sem · $_sessionMinutes min',
              showChevron: false,
            ),
            LiftrListRow(
              label: 'Divisão',
              value: _preferredSplit ?? 'Sugestão da IA',
              showChevron: false,
            ),
            LiftrListRow(
              label: 'Ênfase',
              value: _focusMuscles.isEmpty
                  ? 'Equilibrado'
                  : _focusMuscles.join(', '),
              showChevron: false,
            ),
            LiftrListRow(
              label: 'Cardio',
              value: _includeCardio
                  ? '$_cardioMinutes min/sessão'
                  : 'Não incluir',
              showChevron: false,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildGeneratingState(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    const steps = [
      'Perfil e divisão semanal',
      'Seleção do catálogo liftr',
      'Séries, descanso e cardio',
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Container(
        key: const Key('ai_generating_state'),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(radius.large),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const LiftrBrandMark(size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Montando programa',
                    style: context.textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: disableAnimations ? 0.5 : null,
              minHeight: 4,
              backgroundColor: colors.divider,
              color: colors.textPrimary,
              borderRadius: BorderRadius.circular(999),
            ),
            const SizedBox(height: 16),
            Text(
              'Estruturando ${pluralize(_daysPerWeek, 'ficha', 'fichas')} (${_goal.label}) para o seu nível.',
              style: context.textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            for (final step in steps)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: colors.textSecondary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        step,
                        style: context.textTheme.bodyMedium?.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(BuildContext context, String message) {
    final colors = context.appColors;
    final radius = context.appRadius;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(radius.large),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                LiftrIcon(LiftrIconName.info, size: 22, color: colors.danger),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Não foi possível concluir a geração',
                    style: context.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              message,
              style: context.textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            AppButton.primary(
              label: 'Tentar novamente',
              liftrIcon: LiftrIconName.refresh,
              onPressed: _generatePlan,
            ),
            const SizedBox(height: 10),
            AppButton.secondary(
              label: 'Ajustar respostas',
              onPressed: () => setState(() => _errorMessage = null),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewState(BuildContext context, GeneratedTrainingPlan plan) {
    final colors = context.appColors;
    final radius = context.appRadius;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Programa sugerido',
          style: context.textTheme.labelMedium?.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Text(plan.planName, style: context.textTheme.displaySmall),
        const SizedBox(height: 8),
        Text(
          '${plan.splitType} · ${pluralize(plan.totalWorkoutsCount, 'ficha', 'fichas')} · '
          '${pluralize(plan.totalExercisesCount, 'exercício', 'exercícios')} · '
          '${pluralize(plan.totalWorkingSetsCount, 'série/sem', 'séries/sem')}',
          style: context.textTheme.bodyMedium?.copyWith(
            color: colors.textSecondary,
            fontFeatures: AppTypography.tabularFeatures,
          ),
        ),
        if (plan.rationale != null && plan.rationale!.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(radius.large),
            ),
            child: Text(
              plan.rationale!,
              style: context.textTheme.bodySmall?.copyWith(
                color: colors.textPrimary,
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        ...plan.workouts.asMap().entries.map((entry) {
          final index = entry.key;
          final workout = entry.value;
          final cardColor = WorkoutCardPalette.forIndex(index);

          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: LiftrWorkoutCard(
              color: cardColor,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Ficha ${index + 1} de ${plan.workouts.length}',
                          style: context.textTheme.bodySmall?.copyWith(
                            color: WorkoutCardPalette.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '~${workout.estimatedDurationMinutes} min',
                        style: context.textTheme.bodySmall?.copyWith(
                          color: WorkoutCardPalette.ink,
                          fontWeight: FontWeight.w600,
                          fontFeatures: AppTypography.tabularFeatures,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    workout.name,
                    style: context.textTheme.headlineLarge?.copyWith(
                      color: WorkoutCardPalette.ink,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (var i = 0; i < workout.exercises.length; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: i == 0
                                ? WorkoutCardPalette.ink
                                : WorkoutCardPalette.ink.withValues(
                                    alpha: 0.22,
                                  ),
                            width: i == 0 ? 2 : 1,
                          ),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 3,
                            child: Text(
                              workout.exercises[i].exerciseName,
                              style: context.textTheme.bodyMedium?.copyWith(
                                color: WorkoutCardPalette.ink,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            flex: 2,
                            child: Text(
                              workout.exercises[i].prescriptionSummary,
                              textAlign: TextAlign.right,
                              style: context.textTheme.bodyMedium?.copyWith(
                                color: WorkoutCardPalette.penInk,
                                fontWeight: FontWeight.w600,
                                fontFeatures: AppTypography.tabularFeatures,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _RuledOptionRow extends StatelessWidget {
  const _RuledOptionRow({
    required this.title,
    this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      selected: selected,
      button: true,
      child: LiftrListRow(
        label: title,
        subtitle: subtitle,
        showChevron: false,
        trailing: selected
            ? LiftrIcon(
                LiftrIconName.check,
                size: 20,
                color: colors.textPrimary,
              )
            : null,
        onTap: onTap,
      ),
    );
  }
}

class _V3PillChip extends StatelessWidget {
  const _V3PillChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? colors.textPrimary : colors.surfaceSubtle,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 56),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Text(
              label,
              style: context.textTheme.labelMedium?.copyWith(
                color: selected ? colors.background : colors.textPrimary,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                fontFeatures: AppTypography.tabularFeatures,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
