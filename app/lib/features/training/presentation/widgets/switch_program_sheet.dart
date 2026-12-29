import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/errors/failures.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/utils/pt_br_copy_utils.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/liftr_confirm_dialog.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet_header.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/training/domain/constants/split_presets.dart';
import 'package:personal_fitness_os/features/training/domain/entities/training_plan.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';
import 'package:personal_fitness_os/features/training/presentation/widgets/export_plan_sheet.dart';
import 'package:personal_fitness_os/features/training/presentation/widgets/import_plan_sheet.dart';

class SwitchProgramSheet extends ConsumerStatefulWidget {
  const SwitchProgramSheet({
    super.key,
    required this.plans,
    this.embedded = false,
  });

  final List<TrainingPlan> plans;
  final bool embedded;

  static Future<void> show(
    BuildContext context, {
    required List<TrainingPlan> plans,
  }) {
    return showLiftrSheet<void>(
      context: context,
      isScrollable: false,
      heightFactor: 0.84,
      builder: (_) => SwitchProgramSheet(plans: plans, embedded: true),
    );
  }

  @override
  ConsumerState<SwitchProgramSheet> createState() => _SwitchProgramSheetState();
}

class _SwitchProgramSheetState extends ConsumerState<SwitchProgramSheet> {
  String? _busyKey;
  late List<TrainingPlan> _plans;

  @override
  void initState() {
    super.initState();
    _plans = List<TrainingPlan>.from(widget.plans);
  }

  @override
  void didUpdateWidget(covariant SwitchProgramSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.plans != widget.plans) {
      _plans = List<TrainingPlan>.from(widget.plans);
    }
  }

  Future<void> _activatePlan(TrainingPlan plan) async {
    if (plan.isActive || _busyKey != null) return;
    setState(() => _busyKey = plan.id);
    final result = await ref
        .read(setActiveTrainingPlanUseCaseProvider)
        .execute(plan.id);
    if (!mounted) return;
    setState(() => _busyKey = null);

    result.fold(
      (updated) {
        ref.read(trainingPlansStateProvider.notifier).refresh();
        ref.invalidate(dashboardDataProvider);
        context.showSnackBar('Programa "${updated.name}" ativado.');
        Navigator.pop(context);
      },
      (failure) => context.showSnackBar(
        userFacingMessage(failure, context: 'SwitchProgramSheet._activatePlan'),
        isError: true,
      ),
    );
  }

  Future<void> _deletePlan(TrainingPlan plan) async {
    if (_busyKey != null) return;
    final confirmed = await showLiftrConfirmDialog(
      context,
      title: 'Excluir "${plan.name}"?',
      message: plan.isActive
          ? 'Este é o seu programa ativo. O programa e suas fichas serão removidos, mas seu histórico de cargas e treinos concluídos continua preservado.'
          : 'O programa e suas fichas serão removidos. Seu histórico de cargas continua preservado.',
      confirmLabel: 'Excluir',
      liftrIcon: LiftrIconName.trash,
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busyKey = plan.id);
    final deleteResult = await ref
        .read(deleteTrainingPlanUseCaseProvider)
        .execute(plan.id);
    if (!mounted) return;

    await deleteResult.fold(
      (_) async {
        final remaining = _plans.where((p) => p.id != plan.id).toList();
        if (plan.isActive && remaining.isNotEmpty) {
          final fallback = remaining.first;
          final activateResult = await ref
              .read(setActiveTrainingPlanUseCaseProvider)
              .execute(fallback.id);
          activateResult.fold(
            (activated) {
              remaining[0] = activated;
            },
            (_) {},
          );
        }
        ref.read(trainingPlansStateProvider.notifier).refresh();
        ref.invalidate(dashboardDataProvider);
        if (!mounted) return;
        setState(() {
          _plans = remaining;
          _busyKey = null;
        });
        context.showSnackBar('Programa "${plan.name}" excluído.');
        if (remaining.isEmpty) {
          Navigator.pop(context);
        }
      },
      (failure) async {
        setState(() => _busyKey = null);
        context.showSnackBar(
          userFacingMessage(failure, context: 'SwitchProgramSheet._deletePlan'),
          isError: true,
        );
      },
    );
  }

  Future<void> _rollbackCreatedPlan(String planId) async {
    final deleteResult = await ref
        .read(deleteTrainingPlanUseCaseProvider)
        .execute(planId);
    deleteResult.fold(
      (_) {},
      (deleteFailure) => appErrorLogger(
        deleteFailure,
        stackTrace: deleteFailure.stackTrace,
        context: 'SwitchProgramSheet.rollback(planId=$planId)',
      ),
    );
  }

  Future<void> _createFromTemplate(SplitPreset template) async {
    if (_busyKey != null) return;
    final confirmed = await showLiftrConfirmDialog(
      context,
      title: 'Criar e ativar "${template.name}"?',
      message:
          'Um novo programa com ${pluralize(template.sessions.length, 'ficha', 'fichas')} será criado e ativado. Seu histórico de cargas continua preservado.',
      confirmLabel: 'Criar e ativar',
      liftrIcon: LiftrIconName.plus,
      isDestructive: false,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busyKey = template.id);

    final createResult = await ref
        .read(createTrainingPlanUseCaseProvider)
        .execute(
          name: template.name,
          description: template.queueDescription,
          isActive: false,
        );

    await createResult.fold(
      (plan) async {
        final addWorkout = ref.read(addWorkoutToPlanUseCaseProvider);
        Failure? firstFailure;
        for (int i = 0; i < template.sessions.length; i++) {
          final addResult = await addWorkout.execute(
            trainingPlanId: plan.id,
            name: template.sessions[i],
            sortOrder: i,
            estimatedDurationMinutes: 50,
          );
          addResult.fold((_) {}, (failure) => firstFailure ??= failure);
          if (firstFailure != null) break;
        }

        if (firstFailure != null) {
          await _rollbackCreatedPlan(plan.id);
          if (!mounted) return;
          context.showSnackBar(
            'Não foi possível criar o programa "${plan.name}". ${userFacingMessage(firstFailure!, context: 'SwitchProgramSheet._createFromTemplate')}',
            isError: true,
          );
          return;
        }

        final activateResult = await ref
            .read(setActiveTrainingPlanUseCaseProvider)
            .execute(plan.id);
        await activateResult.fold(
          (activated) async {
            ref.read(trainingPlansStateProvider.notifier).refresh();
            ref.invalidate(dashboardDataProvider);
            if (!mounted) return;
            context.showSnackBar(
              'Programa "${activated.name}" criado e ativado.',
            );
            Navigator.pop(context);
          },
          (activationFailure) async {
            await _rollbackCreatedPlan(plan.id);
            if (!mounted) return;
            context.showSnackBar(
              'Não foi possível criar o programa "${plan.name}". ${userFacingMessage(activationFailure, context: 'SwitchProgramSheet._createFromTemplate.activate')}',
              isError: true,
            );
          },
        );
      },
      (failure) async {
        if (!mounted) return;
        context.showSnackBar(
          userFacingMessage(
            failure,
            context: 'SwitchProgramSheet._createFromTemplate',
          ),
          isError: true,
        );
      },
    );

    if (mounted) setState(() => _busyKey = null);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final templates = SplitPresets.featuredTemplates;

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const LiftrSheetHeader(title: 'Trocar programa'),
        const SizedBox(height: 12),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(top: 4, bottom: 16),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LiftrIcon(
                      LiftrIconName.info,
                      size: 18,
                      color: colors.textSecondary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Seu histórico de cargas e progressões fica preservado ao trocar de programa.',
                        style: context.textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Criar com IA ou importar',
                style: context.textTheme.labelMedium?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              _ProgramActionRow(
                icon: LiftrIconName.plus,
                title: 'Montar treino com IA',
                subtitle:
                    'Estudo guiado com IA para gerar fichas e séries no seu perfil',
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.pop(context);
                  context.push('/training/ai-generator');
                },
              ),
              Divider(height: 1, color: colors.divider),
              _ProgramActionRow(
                icon: LiftrIconName.copy,
                title: 'Importar treino por código',
                subtitle: 'Cole um código LIFTR-PLAN-V1 compartilhado com você',
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.pop(context);
                  ImportPlanSheet.show(context);
                },
              ),
              const SizedBox(height: 18),
              if (_plans.isNotEmpty) ...[
                Text(
                  'Seus programas',
                  style: context.textTheme.labelMedium?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                ..._plans.map((plan) {
                  final busy = _busyKey == plan.id;
                  return Column(
                    children: [
                      InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          if (plan.isActive) {
                            Navigator.pop(context);
                            context.push('/training/${plan.id}');
                          } else {
                            _activatePlan(plan);
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      plan.name,
                                      style: context.textTheme.titleSmall,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${pluralize(plan.totalWorkoutsCount, 'ficha', 'fichas')} · ${pluralize(plan.totalWeeklySetsCount, 'série', 'séries')}',
                                      style: context.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.textSecondary,
                                            fontFeatures:
                                                AppTypography.tabularFeatures,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              if (busy)
                                const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              else if (plan.isActive)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    LiftrIcon(
                                      LiftrIconName.check,
                                      size: 18,
                                      color: colors.textPrimary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Ativo',
                                      style: context.textTheme.labelMedium
                                          ?.copyWith(color: colors.textPrimary),
                                    ),
                                  ],
                                )
                              else
                                Text(
                                  'Ativar',
                                  style: context.textTheme.labelMedium
                                      ?.copyWith(color: colors.textSecondary),
                                ),
                              Semantics(
                                label: 'Compartilhar ${plan.name}',
                                button: true,
                                child: IconButton(
                                  tooltip: 'Compartilhar ${plan.name}',
                                  onPressed: _busyKey != null
                                      ? null
                                      : () {
                                          HapticFeedback.selectionClick();
                                          ExportPlanSheet.show(
                                            context,
                                            plan: plan,
                                          );
                                        },
                                  constraints: const BoxConstraints(
                                    minWidth: 48,
                                    minHeight: 48,
                                  ),
                                  icon: LiftrIcon(
                                    LiftrIconName.share,
                                    size: 18,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ),
                              Semantics(
                                label: 'Excluir ${plan.name}',
                                button: true,
                                child: IconButton(
                                  tooltip: 'Excluir ${plan.name}',
                                  onPressed: _busyKey != null
                                      ? null
                                      : () {
                                          HapticFeedback.lightImpact();
                                          _deletePlan(plan);
                                        },
                                  constraints: const BoxConstraints(
                                    minWidth: 48,
                                    minHeight: 48,
                                  ),
                                  icon: LiftrIcon(
                                    LiftrIconName.trash,
                                    size: 18,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Divider(height: 1, color: colors.divider),
                    ],
                  );
                }),
                const SizedBox(height: 16),
              ],
              Text(
                'Modelos prontos (2 a 6 dias)',
                style: context.textTheme.labelMedium?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              ...templates.map((tpl) {
                final busy = _busyKey == tpl.id;
                return Column(
                  children: [
                    InkWell(
                      onTap: () => _createFromTemplate(tpl),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tpl.name,
                                    style: context.textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${tpl.daysPerWeek}×/sem${tpl.focusTag == null ? '' : ' · ${tpl.focusTag}'}',
                                    style: context.textTheme.bodySmall?.copyWith(
                                      color: colors.textSecondary,
                                      fontFeatures:
                                          AppTypography.tabularFeatures,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    tpl.queueDescription,
                                    style: context.textTheme.bodySmall
                                        ?.copyWith(color: colors.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (busy)
                              const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            else
                              LiftrIcon(
                                LiftrIconName.plus,
                                size: 20,
                                color: colors.textPrimary,
                              ),
                          ],
                        ),
                      ),
                    ),
                    Divider(height: 1, color: colors.divider),
                  ],
                );
              }),
            ],
          ),
        ),
        Divider(height: 1, color: colors.divider),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: AppButton.secondary(
            label: 'Criar programa personalizado',
            liftrIcon: LiftrIconName.plus,
            onPressed: () {
              Navigator.pop(context);
              context.push('/training/new');
            },
          ),
        ),
      ],
    );

    if (widget.embedded) {
      return body;
    }

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.84,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(radius.xl)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: body,
        ),
      ),
    );
  }
}

class _ProgramActionRow extends StatelessWidget {
  const _ProgramActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final LiftrIconName icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            LiftrIcon(icon, color: colors.textSecondary, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.textTheme.titleSmall),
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
            const SizedBox(width: 8),
            LiftrIcon(
              LiftrIconName.chevron,
              size: 20,
              color: colors.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}
