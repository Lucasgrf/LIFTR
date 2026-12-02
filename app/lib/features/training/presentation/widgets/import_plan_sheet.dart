import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/theme/workout_card_palette.dart';
import 'package:personal_fitness_os/core/utils/pt_br_copy_utils.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/app_input.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet_header.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/providers/exercise_providers.dart';
import 'package:personal_fitness_os/features/training/domain/entities/ai_generated_plan.dart';
import 'package:personal_fitness_os/features/training/domain/services/training_plan_share_codec.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/ai_workout_providers.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';

class ImportPlanSheet extends ConsumerStatefulWidget {
  const ImportPlanSheet({super.key, this.embedded = false});

  final bool embedded;

  static Future<void> show(BuildContext context) {
    return showLiftrSheet<void>(
      context: context,
      maxHeightFactor: 0.86,
      builder: (_) => const ImportPlanSheet(embedded: true),
    );
  }

  @override
  ConsumerState<ImportPlanSheet> createState() => _ImportPlanSheetState();
}

class _ImportPlanSheetState extends ConsumerState<ImportPlanSheet> {
  final TextEditingController _controller = TextEditingController();
  GeneratedTrainingPlan? _decodedPlan;
  String? _decodeError;
  bool _isSaving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onInputChanged(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _decodedPlan = null;
        _decodeError = null;
      });
      return;
    }

    try {
      final plan = TrainingPlanShareCodec.decode(trimmed);
      setState(() {
        _decodedPlan = plan;
        _decodeError = null;
      });
    } on FormatException catch (e) {
      setState(() {
        _decodedPlan = null;
        _decodeError = e.message;
      });
    } catch (_) {
      setState(() {
        _decodedPlan = null;
        _decodeError = 'Código inválido ou incompleto.';
      });
    }
  }

  Future<void> _pasteFromClipboard() async {
    HapticFeedback.selectionClick();
    final data = await Clipboard.getData('text/plain');
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      if (!mounted) return;
      context.showSnackBar('Área de transferência vazia.', isError: true);
      return;
    }
    _controller.text = text;
    _onInputChanged(text);
  }

  Future<void> _importAndActivate() async {
    final draft = _decodedPlan;
    if (draft == null || _isSaving) return;

    HapticFeedback.mediumImpact();
    setState(() => _isSaving = true);

    final result = await ref
        .read(planPersisterServiceProvider)
        .persistPlan(draft, activateImmediately: true);

    if (!mounted) return;
    setState(() => _isSaving = false);

    result.fold(
      (savedPlan) {
        ref.read(trainingPlansStateProvider.notifier).refresh();
        ref.read(exerciseListStateProvider.notifier).refresh();
        ref.invalidate(dashboardDataProvider);
        context.showSnackBar(
          'Programa "${savedPlan.name}" importado e ativado.',
        );
        Navigator.of(context).pop();
      },
      (failure) {
        context.showSnackBar(
          userFacingMessage(failure, context: 'ImportPlanSheet._import'),
          isError: true,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final preview = _decodedPlan;

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const LiftrSheetHeader(title: 'Colar código de programa'),
        const SizedBox(height: 6),
        Text(
          'Cole o código LIFTR-PLAN-V1:... ou a mensagem recebida para importar as fichas e séries na sua conta liftr.',
          style: context.textTheme.bodySmall?.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 14),
        AppInput(
          key: const Key('import_plan_code_input'),
          controller: _controller,
          onChanged: _onInputChanged,
          minLines: 2,
          maxLines: 4,
          hint: 'LIFTR-PLAN-V1:...',
          style: context.textTheme.bodySmall?.copyWith(
            color: colors.primary,
            fontFeatures: AppTypography.tabularFeatures,
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton.text(
            label: 'Colar da área de transferência',
            liftrIcon: LiftrIconName.copy,
            onPressed: _pasteFromClipboard,
          ),
        ),
        if (_decodeError != null) ...[
          const SizedBox(height: 8),
          Text(
            _decodeError!,
            style: context.textTheme.bodySmall?.copyWith(color: colors.danger),
          ),
        ],
        if (preview != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              border: Border.symmetric(
                horizontal: BorderSide(color: colors.divider),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Prévia do programa',
                  style: context.textTheme.labelMedium?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(preview.planName, style: context.textTheme.headlineSmall),
                const SizedBox(height: 4),
                Text(
                  '${pluralize(preview.totalWorkoutsCount, 'ficha', 'fichas')} · '
                  '${pluralize(preview.totalExercisesCount, 'exercício', 'exercícios')} · '
                  '${pluralize(preview.totalWorkingSetsCount, 'série', 'séries')}',
                  style: context.textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                    fontFeatures: AppTypography.tabularFeatures,
                  ),
                ),
                const SizedBox(height: 12),
                for (var i = 0; i < preview.workouts.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: colors.divider),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          width: 14,
                          height: 18,
                          decoration: BoxDecoration(
                            color: WorkoutCardPalette.forIndex(i),
                            borderRadius: BorderRadius.circular(3),
                            border: Border.all(
                              color: WorkoutCardPalette.ink.withValues(
                                alpha: 0.15,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            preview.workouts[i].name,
                            style: context.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          pluralize(
                            preview.workouts[i].exercises.length,
                            'exercício',
                            'exercícios',
                          ),
                          style: context.textTheme.bodySmall?.copyWith(
                            color: colors.textSecondary,
                            fontFeatures: AppTypography.tabularFeatures,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  'Exercícios personalizados que não existirem na sua conta serão criados automaticamente.',
                  style: context.textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        AppButton.primary(
          label: 'Importar e ativar treino',
          liftrIcon: LiftrIconName.check,
          isLoading: _isSaving,
          onPressed: preview != null && !_isSaving ? _importAndActivate : null,
        ),
      ],
    );

    if (widget.embedded) {
      return content;
    }

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.86,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(radius.xl)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: content,
          ),
        ),
      ),
    );
  }
}
