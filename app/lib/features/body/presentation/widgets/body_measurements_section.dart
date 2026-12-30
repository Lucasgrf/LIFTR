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

typedef _MeasurementDraft = ({
  DateTime measuredAt,
  double? waist,
  double? arm,
  double? chest,
  double? thigh,
  String? notes,
});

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

    final metrics =
        <({String label, double? Function(BodyMeasurementEntry) pick})>[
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

  Future<void> _openLogSheet(
    BuildContext context,
    WidgetRef ref, {
    BodyMeasurementEntry? existing,
  }) async {
    final result = await showLiftrSheet<_MeasurementDraft>(
      context: context,
      title: existing == null ? 'Registrar medidas' : 'Editar medidas',
      subtitle: 'Preencha ao menos uma medida em cm',
      isScrollable: true,
      builder: (_) => _LogBodyMeasurementsSheetBody(existing: existing),
    );
    if (result == null) return;
    final notifier = ref.read(bodyMeasurementsProvider.notifier);
    if (existing == null) {
      await notifier.addEntry(
        measuredAt: result.measuredAt,
        waistCm: result.waist,
        armCm: result.arm,
        chestCm: result.chest,
        thighCm: result.thigh,
        notes: result.notes,
      );
    } else {
      await notifier.updateEntry(
        BodyMeasurementEntry(
          id: existing.id,
          measuredAt: result.measuredAt,
          waistCm: result.waist,
          armCm: result.arm,
          chestCm: result.chest,
          thighCm: result.thigh,
          notes: result.notes,
        ),
      );
    }
    if (context.mounted) {
      context.showSnackBar(
        existing == null ? 'Medidas salvas.' : 'Medidas atualizadas.',
      );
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
                  final dateText = ptBrDateFormat(
                    "d 'de' MMM, yyyy",
                  ).format(entry.measuredAt);
                  final parts = <String>[
                    if (entry.waistCm != null)
                      'Cintura ${_fmtCm(entry.waistCm!)}',
                    if (entry.armCm != null) 'Braço ${_fmtCm(entry.armCm!)}',
                    if (entry.chestCm != null)
                      'Peito ${_fmtCm(entry.chestCm!)}',
                    if (entry.thighCm != null) 'Coxa ${_fmtCm(entry.thighCm!)}',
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
                            if (entry.notes != null &&
                                entry.notes!.trim().isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                entry.notes!.trim(),
                                style: ctx.textTheme.labelSmall?.copyWith(
                                  color: colors.textTertiary,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Editar medida de $dateText',
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onPressed: () {
                          Navigator.pop(sheetCtx);
                          _openLogSheet(context, ref, existing: entry);
                        },
                        icon: LiftrIcon(
                          LiftrIconName.edit,
                          size: 18,
                          color: colors.textSecondary,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Excluir medida de $dateText',
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onPressed: () async {
                          final notifier = sheetRef.read(
                            bodyMeasurementsProvider.notifier,
                          );
                          await notifier.deleteEntry(entry.id);
                          if (context.mounted) {
                            context.showUndoSnackBar(
                              'Medida removida.',
                              onUndo: () => notifier.restoreEntry(entry),
                            );
                          }
                        },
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
  const _LogBodyMeasurementsSheetBody({this.existing});

  final BodyMeasurementEntry? existing;

  @override
  State<_LogBodyMeasurementsSheetBody> createState() =>
      _LogBodyMeasurementsSheetBodyState();
}

class _LogBodyMeasurementsSheetBodyState
    extends State<_LogBodyMeasurementsSheetBody> {
  late final TextEditingController _waistCtrl;
  late final TextEditingController _armCtrl;
  late final TextEditingController _chestCtrl;
  late final TextEditingController _thighCtrl;
  late final TextEditingController _notesCtrl;
  late DateTime _measuredAt;

  String? _waistError;
  String? _armError;
  String? _chestError;
  String? _thighError;
  String? _formError;

  static String _initial(double? value) =>
      value == null ? '' : value.toStringAsFixed(1).replaceAll('.', ',');

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _waistCtrl = TextEditingController(text: _initial(e?.waistCm));
    _armCtrl = TextEditingController(text: _initial(e?.armCm));
    _chestCtrl = TextEditingController(text: _initial(e?.chestCm));
    _thighCtrl = TextEditingController(text: _initial(e?.thighCm));
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _measuredAt = e?.measuredAt ?? DateTime.now();
  }

  @override
  void dispose() {
    _waistCtrl.dispose();
    _armCtrl.dispose();
    _chestCtrl.dispose();
    _thighCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  ({double? value, String? error}) _parseBounded(
    String raw, {
    required double min,
    required double max,
    required String label,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return (value: null, error: null);
    final parsed = parsePtBrDouble(trimmed);
    if (parsed == null || parsed < min || parsed > max) {
      return (
        value: null,
        error:
            '$label deve estar entre ${min.round()} e ${max.round()} cm.',
      );
    }
    return (value: parsed, error: null);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _measuredAt,
      firstDate: DateTime(2015),
      lastDate: DateTime.now(),
    );
    if (picked != null && mounted) {
      setState(() => _measuredAt = picked);
    }
  }

  void _submit() {
    final waist = _parseBounded(
      _waistCtrl.text,
      min: 40,
      max: 200,
      label: 'Cintura',
    );
    final arm = _parseBounded(
      _armCtrl.text,
      min: 15,
      max: 80,
      label: 'Braço',
    );
    final chest = _parseBounded(
      _chestCtrl.text,
      min: 50,
      max: 200,
      label: 'Peito',
    );
    final thigh = _parseBounded(
      _thighCtrl.text,
      min: 25,
      max: 120,
      label: 'Coxa',
    );

    if (waist.error != null ||
        arm.error != null ||
        chest.error != null ||
        thigh.error != null) {
      setState(() {
        _waistError = waist.error;
        _armError = arm.error;
        _chestError = chest.error;
        _thighError = thigh.error;
        _formError = null;
      });
      return;
    }

    if (waist.value == null &&
        arm.value == null &&
        chest.value == null &&
        thigh.value == null) {
      setState(() {
        _waistError = null;
        _armError = null;
        _chestError = null;
        _thighError = null;
        _formError = 'Informe pelo menos uma medida.';
      });
      return;
    }

    final note = _notesCtrl.text.trim();
    Navigator.pop<_MeasurementDraft>(context, (
      measuredAt: _measuredAt,
      waist: waist.value,
      arm: arm.value,
      chest: chest.value,
      thigh: thigh.value,
      notes: note.isEmpty ? null : note,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final dateText = ptBrDateFormat("d 'de' MMM, yyyy").format(_measuredAt);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: _pickDate,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
            alignment: Alignment.centerLeft,
          ),
          icon: LiftrIcon(
            LiftrIconName.calendar,
            size: 18,
            color: colors.textSecondary,
          ),
          label: Text('Data: $dateText'),
        ),
        const SizedBox(height: 10),
        AppInput(
          label: 'Cintura (cm)',
          hint: 'Ex: 82,0',
          controller: _waistCtrl,
          errorText: _waistError,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 10),
        AppInput(
          label: 'Braço (cm)',
          hint: 'Ex: 38,5',
          controller: _armCtrl,
          errorText: _armError,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 10),
        AppInput(
          label: 'Peito (cm)',
          hint: 'Ex: 104,0',
          controller: _chestCtrl,
          errorText: _chestError,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 10),
        AppInput(
          label: 'Coxa (cm)',
          hint: 'Ex: 60,5',
          controller: _thighCtrl,
          errorText: _thighError,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 10),
        AppInput(
          label: 'Observação (opcional)',
          hint: 'Ex: em jejum pela manhã',
          controller: _notesCtrl,
        ),
        if (_formError != null) ...[
          const SizedBox(height: 10),
          Text(
            _formError!,
            style: context.textTheme.labelSmall?.copyWith(
              color: colors.danger,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 16),
        AppButton.primary(
          label: widget.existing == null ? 'Salvar medidas' : 'Atualizar medidas',
          onPressed: _submit,
        ),
      ],
    );
  }
}
