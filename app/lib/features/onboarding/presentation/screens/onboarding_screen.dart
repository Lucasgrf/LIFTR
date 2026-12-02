import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/constants/supabase_config.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/providers/clock_provider.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_motion.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/utils/pt_br_number_utils.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/app_input.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_list_group.dart';
import 'package:personal_fitness_os/core/widgets/liftr_progress_bar.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/features/body/presentation/providers/weight_providers.dart';
import 'package:personal_fitness_os/features/profile/presentation/providers/profile_providers.dart';
import 'package:personal_fitness_os/features/settings/presentation/providers/settings_providers.dart';
import 'package:personal_fitness_os/features/training/domain/constants/split_presets.dart';
import 'package:personal_fitness_os/routing/app_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef OnboardingCompleteHook = Future<void> Function(WidgetRef ref);

final onboardingCompleteHookProvider = Provider<OnboardingCompleteHook?>(
  (ref) => null,
);

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const int _totalSteps = 6;

  int _step = 0;
  int _direction = 1;
  bool _isSubmitting = false;

  // Step 1
  String _sex = 'M';
  late final TextEditingController _ageController;
  late final TextEditingController _heightController;
  late final TextEditingController _weightController;
  late final TextEditingController _bodyFatController;

  // Step 2
  UserGoal _goal = UserGoal.bulking;

  // Step 3
  UserExperience _experience = UserExperience.intermediate;

  // Step 4
  ActivityLevel _activityLevel = ActivityLevel.moderatelyActive;

  // Step 5
  int _daysPerWeek = 4;
  int _splitOptionIndex = 0;

  @override
  void initState() {
    super.initState();
    final initial = ref.read(userSettingsProvider);
    _sex = initial.biologicalSex;
    _ageController = TextEditingController(text: initial.age.toString());
    _heightController = TextEditingController(
      text: initial.heightCm.toString(),
    );
    _weightController = TextEditingController(
      text: formatPtBrDecimal(initial.weightKg, decimalDigits: 1),
    );
    _bodyFatController = TextEditingController(
      text: initial.bodyFatPercent != null
          ? formatPtBrDecimal(initial.bodyFatPercent!, decimalDigits: 1)
          : '',
    );
    _goal = initial.goal;
    _experience = initial.experience;
    _activityLevel = initial.activityLevel;
    _daysPerWeek = initial.trainingDaysPerWeek.clamp(2, 6);
  }

  @override
  void dispose() {
    _ageController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    _bodyFatController.dispose();
    super.dispose();
  }

  List<SplitPreset> get _currentSplitOptions =>
      SplitPresets.forDays(_daysPerWeek);

  SplitPreset get _selectedSplit =>
      _currentSplitOptions[_splitOptionIndex % _currentSplitOptions.length];

  String? get _ageError {
    final text = _ageController.text.trim();
    if (text.isEmpty) return 'Entre 12 e 100';
    final age = int.tryParse(text);
    if (age == null || age < 12 || age > 100) return 'Entre 12 e 100 anos';
    return null;
  }

  String? get _heightError {
    final text = _heightController.text.trim();
    if (text.isEmpty) return 'Entre 100 e 250';
    final height = int.tryParse(text);
    if (height == null || height < 100 || height > 250) {
      return 'Entre 100 e 250 cm';
    }
    return null;
  }

  String? get _weightError {
    final text = _weightController.text.trim();
    if (text.isEmpty) return 'Entre 20 e 400';
    final weight = parsePtBrDouble(text);
    if (weight == null || weight < 20 || weight > 400) {
      return 'Entre 20 e 400 kg';
    }
    return null;
  }

  String? get _bodyFatError {
    final text = _bodyFatController.text.trim();
    if (text.isEmpty) return null;
    final bodyFat = parsePtBrDouble(text);
    if (bodyFat == null || bodyFat < 3 || bodyFat > 60) {
      return 'Entre 3% e 60%';
    }
    return null;
  }

  bool get _isCurrentStepValid {
    if (_step == 0) {
      return _ageError == null &&
          _heightError == null &&
          _weightError == null &&
          _bodyFatError == null;
    }
    return true;
  }

  void _goBack() {
    if (_isSubmitting) return;
    if (_step > 0) {
      HapticFeedback.lightImpact();
      setState(() {
        _direction = -1;
        _step--;
      });
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go('/login');
    }
  }

  void _nextStep() {
    if (!_isCurrentStepValid) return;
    HapticFeedback.lightImpact();
    if (_step < _totalSteps - 1) {
      setState(() {
        _direction = 1;
        _step++;
      });
    }
  }

  Future<void> _finish({bool openAiGenerator = false}) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    HapticFeedback.mediumImpact();
    try {
      final notifier = ref.read(userSettingsProvider.notifier);
      final age = int.tryParse(_ageController.text.trim()) ?? 27;
      final height = int.tryParse(_heightController.text.trim()) ?? 178;
      final weight = parsePtBrDouble(_weightController.text) ?? 78.4;
      final bodyFat = parsePtBrDouble(_bodyFatController.text);

      notifier.updateBodyData(
        biologicalSex: _sex,
        age: age,
        heightCm: height,
        weightKg: weight,
        bodyFatPercent: bodyFat,
        clearBodyFat: bodyFat == null,
      );
      notifier.setGoal(_goal);
      notifier.setExperience(_experience);
      notifier.setActivityLevel(_activityLevel);
      notifier.setSchedule(
        daysPerWeek: _daysPerWeek,
        splitName: _selectedSplit.name,
      );
      notifier.completeOnboarding(whatsappConnected: false);

      final upsertWeight = ref.read(upsertDailyWeightUseCaseProvider);
      if (upsertWeight != null) {
        try {
          final weightResult = await upsertWeight.execute(
            weightKg: weight,
            measuredAt: ref.read(appClockProvider)(),
          );
          weightResult.fold(
            (_) {},
            (failure) => appErrorLogger(
              failure,
              stackTrace: failure.stackTrace,
              context: 'OnboardingScreen._finish.upsertDailyWeight',
            ),
          );
        } catch (e, st) {
          appErrorLogger(
            e,
            stackTrace: st,
            context: 'OnboardingScreen._finish.upsertDailyWeight',
          );
        }
        ref.invalidate(weightHistoryProvider);
        ref.invalidate(weightStatsProvider);
      }

      final targetRoute = openAiGenerator ? '/training/ai-generator' : '/';

      final completeHook = ref.read(onboardingCompleteHookProvider);
      if (completeHook != null) {
        await completeHook(ref);
      }

      if (!SupabaseConfig.isConfigured) {
        if (!mounted) return;
        syncActiveAuthSession(ref, isLoggedIn: true);
        context.go(targetRoute);
        return;
      }

      User? user;
      try {
        user = Supabase.instance.client.auth.currentUser;
      } catch (_) {
        user = null;
      }

      if (user != null) {
        final settings = ref.read(userSettingsProvider);
        try {
          await Supabase.instance.client.auth.updateUser(
            UserAttributes(data: settings.toJson()),
          );
        } catch (_) {
          // Best-effort metadata sync; local settings remain persisted.
        }
        unawaited(
          ref.read(profileControllerProvider.notifier).syncSettingsToRemote(),
        );
        if (!mounted) return;
        syncActiveAuthSession(ref, isLoggedIn: true, overrideUserId: user.id);
        context.go(targetRoute);
        return;
      }

      if (!mounted) return;
      context.showSnackBar(
        'Perfil salvo! Entre na sua conta para sincronizar.',
      );
      context.go('/login');
    } catch (e, st) {
      if (mounted) {
        context.showSnackBar(
          userFacingMessage(
            e,
            stackTrace: st,
            context: 'OnboardingScreen._finish',
          ),
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goBack();
      },
      child: Scaffold(
        backgroundColor: colors.background,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 18, 8),
                child: Column(
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) => Row(
                        children: [
                          Semantics(
                            label: 'Voltar',
                            button: true,
                            child: IconButton(
                              tooltip: 'Voltar',
                              onPressed: _goBack,
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              icon: LiftrIcon(
                                LiftrIconName.back,
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: LiftrProgressBar(
                              progress: (_step + 1) / _totalSteps,
                              height: 2,
                              trackColor: colors.divider,
                              borderRadius: 0,
                            ),
                          ),
                          const SizedBox(width: 12),
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: constraints.maxWidth * 0.42,
                            ),
                            child: Text(
                              'Passo ${_step + 1} de $_totalSteps',
                              maxLines: 2,
                              style: context.textTheme.labelMedium?.copyWith(
                                color: colors.textSecondary,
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

              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: ResponsiveContainer(
                    child: AnimatedSwitcher(
                      duration: context.appMotion.resolve(
                        context,
                        context.appMotion.standard,
                      ),
                      switchInCurve: context.appMotion.curveStandard,
                      switchOutCurve: context.appMotion.curveExit,
                      transitionBuilder: (child, animation) {
                        if (disableAnimations) return child;
                        final offsetAnimation = Tween<Offset>(
                          begin: Offset(0.05 * _direction, 0),
                          end: Offset.zero,
                        ).animate(animation);
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: offsetAnimation,
                            child: child,
                          ),
                        );
                      },
                      child: KeyedSubtree(
                        key: ValueKey(_step),
                        child: _buildStepBody(context),
                      ),
                    ),
                  ),
                ),
              ),

              if (_step < _totalSteps - 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                  child: ResponsiveContainer(
                    padding: EdgeInsets.zero,
                    child: AppButton.primary(
                      label: _step == 4 ? 'Confirmar programa' : 'Continuar',
                      onPressed: _isCurrentStepValid ? _nextStep : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStepBody(BuildContext context) {
    switch (_step) {
      case 0:
        return _buildBodyDataStep(context);
      case 1:
        return _buildGoalStep(context);
      case 2:
        return _buildExperienceStep(context);
      case 3:
        return _buildActivityStep(context);
      case 4:
        return _buildScheduleStep(context);
      default:
        return _buildReadyStep(context);
    }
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
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildPair(
    BuildContext context, {
    required bool isNarrow,
    required Widget first,
    required Widget second,
    CrossAxisAlignment rowCrossAxisAlignment = CrossAxisAlignment.start,
  }) {
    if (isNarrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [first, const SizedBox(height: 12), second],
      );
    }
    return Row(
      crossAxisAlignment: rowCrossAxisAlignment,
      children: [
        Expanded(child: first),
        const SizedBox(width: 12),
        Expanded(child: second),
      ],
    );
  }

  Widget _buildBodyDataStep(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(16);
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 340 || scale >= 21;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStepHeader(
              context,
              title: 'Seus dados corporais',
              subtitle:
                  'Usamos isso para calcular suas metas iniciais e acompanhar sua evolução.',
            ),
            LiftrListGroup(
              children: [
                _SelectableRuledOption(
                  title: 'Masculino',
                  selected: _sex == 'M',
                  onTap: () {
                    HapticFeedback.lightImpact();
                    setState(() => _sex = 'M');
                  },
                ),
                _SelectableRuledOption(
                  title: 'Feminino',
                  selected: _sex == 'F',
                  onTap: () {
                    HapticFeedback.lightImpact();
                    setState(() => _sex = 'F');
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),
            _buildPair(
              context,
              isNarrow: isNarrow,
              first: _NumericStepInput(
                label: 'Idade',
                controller: _ageController,
                suffix: 'anos',
                decimal: false,
                errorText: _ageError,
                onChanged: (_) => setState(() {}),
              ),
              second: _NumericStepInput(
                label: 'Altura',
                controller: _heightController,
                suffix: 'cm',
                decimal: false,
                errorText: _heightError,
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 12),
            _buildPair(
              context,
              isNarrow: isNarrow,
              first: _NumericStepInput(
                label: 'Peso atual',
                controller: _weightController,
                suffix: 'kg',
                decimal: true,
                errorText: _weightError,
                onChanged: (_) => setState(() {}),
              ),
              second: _NumericStepInput(
                label: '% Gordura (opc.)',
                controller: _bodyFatController,
                suffix: '%',
                decimal: true,
                errorText: _bodyFatError,
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildGoalStep(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildStepHeader(
          context,
          title: 'Qual é o seu objetivo?',
          subtitle:
              'Define o ritmo de ganho ou perda de peso nas tendências e comparações.',
        ),
        LiftrListGroup(
          children: UserGoal.values
              .map(
                (goal) => _SelectableRuledOption(
                  title: goal.label,
                  subtitle: goal.subtitle,
                  selected: _goal == goal,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    setState(() => _goal = goal);
                  },
                ),
              )
              .toList(),
        ),
      ],
    );
  }

  Widget _buildExperienceStep(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildStepHeader(
          context,
          title: 'Sua experiência na academia',
          subtitle:
              'Ajusta o ritmo de progressão inicial sugerido pelo motor de treino.',
        ),
        LiftrListGroup(
          children: UserExperience.values
              .map(
                (exp) => _SelectableRuledOption(
                  title: exp.label,
                  subtitle: exp.subtitle,
                  selected: _experience == exp,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    setState(() => _experience = exp);
                  },
                ),
              )
              .toList(),
        ),
      ],
    );
  }

  Widget _buildActivityStep(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildStepHeader(
          context,
          title: 'Atividade fora da academia',
          subtitle: 'Considera sua movimentação diária no trabalho e rotina.',
        ),
        LiftrListGroup(
          children: ActivityLevel.values
              .map(
                (level) => _SelectableRuledOption(
                  title: level.label,
                  subtitle: level.subtitle,
                  selected: _activityLevel == level,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    setState(() => _activityLevel = level);
                  },
                ),
              )
              .toList(),
        ),
      ],
    );
  }

  Widget _buildScheduleStep(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final split = _selectedSplit;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildStepHeader(
          context,
          title: 'Quantos dias por semana quer treinar?',
          subtitle:
              'Sua divisão funciona como fila rotativa — sem punição se pular um dia.',
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [2, 3, 4, 5, 6].map((days) {
            final isSelected = _daysPerWeek == days;
            return Semantics(
              label: '$days dias por semana',
              selected: isSelected,
              button: true,
              child: Material(
                color: isSelected ? colors.textPrimary : colors.surfaceSubtle,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    setState(() {
                      _daysPerWeek = days;
                      _splitOptionIndex = 0;
                    });
                  },
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: Center(
                      child: Text(
                        '$days',
                        style: context.textTheme.titleLarge?.copyWith(
                          color: isSelected
                              ? colors.background
                              : colors.textPrimary,
                          fontFeatures: AppTypography.tabularFeatures,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: colors.surfaceSubtle,
            borderRadius: BorderRadius.circular(radius.xl),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Sugestão automática',
                      style: context.textTheme.labelMedium?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                  AppButton.text(
                    label: 'Alternar',
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      setState(() => _splitOptionIndex++);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '$_daysPerWeek dias → ${split.name}',
                style: context.textTheme.titleLarge?.copyWith(
                  fontFeatures: AppTypography.tabularFeatures,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                split.queueDescription,
                style: context.textTheme.bodySmall?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: split.sessions.map((sessionName) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: colors.background,
                      borderRadius: BorderRadius.circular(radius.full),
                    ),
                    child: Text(
                      sessionName,
                      style: context.textTheme.labelMedium?.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              Text(
                'Divisões disponíveis para $_daysPerWeek dias',
                style: context.textTheme.labelMedium?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(_currentSplitOptions.length, (idx) {
                  final option = _currentSplitOptions[idx];
                  final isSelected =
                      (_splitOptionIndex % _currentSplitOptions.length) == idx;
                  return Semantics(
                    label: 'Divisão ${option.name}',
                    selected: isSelected,
                    button: true,
                    child: Material(
                      color: isSelected
                          ? colors.textPrimary
                          : colors.background,
                      shape: const StadiumBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _splitOptionIndex = idx);
                        },
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Text(
                            option.shortLabel,
                            style: context.textTheme.labelMedium?.copyWith(
                              color: isSelected
                                  ? colors.background
                                  : colors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReadyStep(BuildContext context) {
    final weightText = '${_weightController.text.trim()} kg';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildStepHeader(
          context,
          title: 'Tudo pronto',
          subtitle:
              'Seu perfil está configurado. Agora você já pode montar seu primeiro programa de treino ou ir direto para a fila de fichas.',
        ),
        LiftrListGroup(
          header: 'Resumo inicial',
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
              label: 'Peso inicial',
              value: weightText,
              showChevron: false,
            ),
            LiftrListRow(
              label: 'Divisão sugerida',
              value: '$_daysPerWeek dias · ${_selectedSplit.name}',
              showChevron: false,
            ),
          ],
        ),
        const SizedBox(height: 28),
        AppButton.primary(
          label: 'Montar meu treino com IA',
          isLoading: _isSubmitting,
          onPressed: _isSubmitting
              ? null
              : () => _finish(openAiGenerator: true),
        ),
        const SizedBox(height: 10),
        AppButton.secondary(
          label: 'Ir para o app',
          onPressed: _isSubmitting ? null : () => _finish(),
        ),
      ],
    );
  }
}

class _SelectableRuledOption extends StatelessWidget {
  const _SelectableRuledOption({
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
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: context.textTheme.titleMedium?.copyWith(
                        color: colors.textPrimary,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle!,
                        style: context.textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (selected)
                LiftrIcon(
                  LiftrIconName.check,
                  size: 18,
                  color: colors.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NumericStepInput extends StatelessWidget {
  const _NumericStepInput({
    required this.label,
    required this.controller,
    required this.suffix,
    required this.decimal,
    required this.onChanged,
    this.errorText,
  });

  final String label;
  final TextEditingController controller;
  final String suffix;
  final bool decimal;
  final ValueChanged<String> onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    return AppInput(
      label: label,
      controller: controller,
      onChanged: onChanged,
      usePenInk: true,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: [
        if (decimal)
          PtBrDecimalInputFormatter(maxDecimalDigits: 1)
        else
          FilteringTextInputFormatter.digitsOnly,
      ],
      suffixText: suffix,
      errorText: errorText,
      style: context.textTheme.titleLarge?.copyWith(
        fontFeatures: AppTypography.tabularFeatures,
      ),
    );
  }
}
