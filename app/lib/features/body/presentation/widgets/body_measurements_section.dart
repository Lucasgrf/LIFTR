import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/extensions/date_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/utils/pt_br_number_utils.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/app_input.dart';
import 'package:personal_fitness_os/core/widgets/liftr_eyebrow.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/features/body/domain/entities/body_measurement_entry.dart';
import 'package:personal_fitness_os/features/body/presentation/providers/body_measurements_provider.dart';

/// Editorial body circumference measurements block (`Cintura`, `Braço`,
/// `Peito`, `Coxa`) embedded inside the `Peso` tab of `Progresso`.
class BodyMeasurementsSection extends ConsumerWidget {
  const BodyMeasurementsSection({super.key});

  String _fmtCm(double value) =>
      '${value.toStringAsFixed(1).replaceAll('.', ',')} cm';

  String _fmtDelta(double delta) {
    final sign = delta > 0 ? '+' : '−';
    return '$sign${delta.abs().toStringAsFixed(1).replaceAll('.', ',')}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final entries = ref.watch(bodyMeasurementsProvider);
    final notifier = ref.read(bodyMeasurementsProvider.notifier);

    final metrics = <({String label, double? Function(BodyMeasurementEntry) pick})>[
      (label: 'Cintura', pick: (e) => e.waistCm),
      (label: 'Braço', pick: (e) => e.armCm),
      (label: 'Peito', pick: (e) => e.chestCm),
      (label: 'Coxa', pick: (e) => e.thighCm),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(context.appRadius.medium),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: LiftrEyebrow('Medidas corporais')),
              if (entries.isNotEmpty)
                Semantics(
                  button: true,
                  label: 'Ver histórico de medidas corporais',
                  child: TextButton(
                    onPressed: () => _openHistorySheet(context, ref),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text('Histórico'),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (entries.isEmpty)
            Text(
              'Acompanhe cintura, braço, peito e coxa em centímetros.',
              style: context.textTheme.bodySmall?.copyWith(
                color: colors.textSecondary,
              ),
            )
          else
            Column(
              children: [
                for (var i = 0; i < metrics.length; i++) ...[
                  if (i > 0) Divider(height: 12, color: colors.divider),
                  () {
                    final summary = notifier.metricSummary(metrics[i].pick);
                    return Row(
                      children: [
                        Expanded(
                          child: Text(
                            metrics[i].label,
                            style: context.textTheme.bodyMedium?.copyWith(
                              color: colors.textPrimary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        if (summary.latest == null)
                          Text(
                            '—',
                            style: context.textTheme.bodyMedium?.copyWith(
                              color: colors.textTertiary,
                            ),
                          )
                        else ...[
                          Text(
                            _fmtCm(summary.latest!),
                            style: context.textTheme.bodyMedium?.copyWith(
                              color: colors.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontFeatures: AppTypography.tabularFeatures,
                            ),
                          ),
                          if (summary.delta != null &&
                              summary.delta!.abs() >= 0.05) ...[
                            const SizedBox(width: 6),
                            Text(
                              '(${_fmtDelta(summary.delta!)})',
                              style: context.textTheme.labelSmall?.copyWith(
                                color: colors.primary,
                                fontWeight: FontWeight.w600,
                                fontFeatures: AppTypography.tabularFeatures,
                              ),
                            ),
                          ],
                        ],
                      ],
                    );
                  }(),
                ],
              ],
            ),
          const SizedBox(height: 12),
          AppButton.secondary(
            label: 'Registrar medidas',
            liftrIcon: LiftrIconName.plus,
            onPressed: () => _openLogSheet(context, ref),
          ),
        ],
      ),
    );
  }

  Future<void> _openLogSheet(BuildContext context, WidgetRef ref) async {
    final result = await showLiftrSheet<
        ({double? waist, double? arm, double? chest, double? thigh})>(
      context: context,
      title: 'Registrar medidas',
      subtitle: 'Preencha ao menos uma medida em cm',
      builder: (_) => const _LogBodyMeasurementsSheetBody(),
    );
    if (result == null) return;
    await ref.read(bodyMeasurementsProvider.notifier).addEntry(
          waistCm: result.waist,
          armCm: result.arm,
          chestCm: result.chest,
          thighCm: result.thigh,
        );
    if (context.mounted) {
      context.showSnackBar('Medidas salvas.');
    }
  }

  void _openHistorySheet(BuildContext context, WidgetRef ref) {
    showLiftrSheet<void>(
      context: context,
      title: 'Histórico de medidas',
      isScrollable: true,
      builder: (sheetCtx) => Consumer(
        builder: (ctx, sheetRef, _) {
          final colors = ctx.appColors;
          final list = sheetRef.watch(bodyMeasurementsProvider);
          if (list.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'Nenhuma medida registrada.',
                style: ctx.textTheme.bodyMedium?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < list.length; i++) ...[
                if (i > 0) Divider(height: 12, color: colors.divider),
                () {
                  final entry = list[i];
                  final dateText =
                      ptBrDateFormat("d 'de' MMM, yyyy").format(entry.measuredAt);
                  final parts = <String>[
                    if (entry.waistCm != null)
                      'Cintura ${_fmtCm(entry.waistCm!)}',
                    if (entry.armCm != null) 'Braço ${_fmtCm(entry.armCm!)}',
                    if (entry.chestCm != null)
                      'Peito ${_fmtCm(entry.chestCm!)}',
                    if (entry.thighCm != null)
                      'Coxa ${_fmtCm(entry.thighCm!)}',
                  ];
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              dateText,
                              style: ctx.textTheme.labelMedium?.copyWith(
                                color: colors.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontFeatures: AppTypography.tabularFeatures,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              parts.join(' · '),
                              style: ctx.textTheme.bodySmall?.copyWith(
                                color: colors.textSecondary,
                                fontFeatures: AppTypography.tabularFeatures,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Excluir medida de $dateText',
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onPressed: () => sheetRef
                            .read(bodyMeasurementsProvider.notifier)
                            .deleteEntry(entry.id),
                        icon: LiftrIcon(
                          LiftrIconName.trash,
                          size: 18,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  );
                }(),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _LogBodyMeasurementsSheetBody extends StatefulWidget {
  const _LogBodyMeasurementsSheetBody();

  @override
  State<_LogBodyMeasurementsSheetBody> createState() =>
      _LogBodyMeasurementsSheetBodyState();
}

class _LogBodyMeasurementsSheetBodyState
    extends State<_LogBodyMeasurementsSheetBody> {
  final _waistCtrl = TextEditingController();
  final _armCtrl = TextEditingController();
  final _chestCtrl = TextEditingController();
  final _thighCtrl = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _waistCtrl.dispose();
    _armCtrl.dispose();
    _chestCtrl.dispose();
    _thighCtrl.dispose();
    super.dispose();
  }

  double? _parseOptional(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final parsed = parsePtBrDouble(trimmed);
    if (parsed == null || parsed < 10 || parsed > 250) return -1;
    return parsed;
  }

  void _submit() {
    final waist = _parseOptional(_waistCtrl.text);
    final arm = _parseOptional(_armCtrl.text);
    final chest = _parseOptional(_chestCtrl.text);
    final thigh = _parseOptional(_thighCtrl.text);

    if (waist == -1 || arm == -1 || chest == -1 || thigh == -1) {
      setState(() => _errorText = 'Use valores válidos entre 10 e 250 cm.');
      return;
    }
    if (waist == null && arm == null && chest == null && thigh == null) {
      setState(() => _errorText = 'Informe pelo menos uma medida.');
      return;
    }
    Navigator.pop(
      context,
      (waist: waist, arm: arm, chest: chest, thigh: thigh),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppInput(
          label: 'Cintura (cm)',
          hint: 'Ex: 82,0',
          controller: _waistCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 10),
        AppInput(
          label: 'Braço (cm)',
          hint: 'Ex: 38,5',
          controller: _armCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 10),
        AppInput(
          label: 'Peito (cm)',
          hint: 'Ex: 104,0',
          controller: _chestCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 10),
        AppInput(
          label: 'Coxa (cm)',
          hint: 'Ex: 60,5',
          controller: _thighCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        if (_errorText != null) ...[
          const SizedBox(height: 10),
          Text(
            _errorText!,
            style: context.textTheme.labelSmall?.copyWith(
              color: colors.danger,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 16),
        AppButton.primary(
          label: 'Salvar medidas',
          onPressed: _submit,
        ),
      ],
    );
  }
}
