import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_spacing.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/utils/pt_br_number_utils.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';

class CompactValueCell extends StatelessWidget {
  const CompactValueCell({
    super.key,
    required this.valueText,
    required this.isCompleted,
  });

  final String valueText;
  final bool isCompleted;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(horizontal: context.appSpacing.space4),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          valueText,
          maxLines: 1,
          softWrap: false,
          style: context.textTheme.titleSmall?.copyWith(
            fontWeight: isCompleted ? FontWeight.w700 : FontWeight.w500,
            color: isCompleted ? colors.primary : colors.textSecondary,
            fontFeatures: AppTypography.tabularFeatures,
          ),
        ),
      ),
    );
  }
}

class TactileStepper extends StatelessWidget {
  const TactileStepper({
    super.key,
    required this.valueText,
    this.unitLabel,
    this.valueLabel,
    this.hasError = false,
    this.isPenInk = false,
    required this.decrementLabel,
    required this.incrementLabel,
    required this.onDecrement,
    required this.onIncrement,
    required this.onTapValue,
  });

  final String valueText;
  final String? unitLabel;
  final String? valueLabel;
  final bool hasError;
  final bool isPenInk;
  final String decrementLabel;
  final String incrementLabel;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;
  final VoidCallback onTapValue;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;

    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(radius.small),
        border: Border.all(
          color: hasError ? colors.danger : colors.border,
          width: hasError ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          Semantics(
            label: decrementLabel,
            button: true,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onDecrement,
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(radius.small),
                ),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: LiftrIcon(
                      LiftrIconName.minus,
                      size: 16,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
          AppSpacing.horizontalGap4,
          Container(width: 1, height: 24, color: colors.divider),
          AppSpacing.horizontalGap4,
          Expanded(
            child: Semantics(
              label: valueLabel ??
                  'Editar $valueText${unitLabel != null ? ' $unitLabel' : ''}',
              button: true,
              excludeSemantics: true,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onTapValue,
                  borderRadius: BorderRadius.circular(radius.small),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: context.appSpacing.space4,
                      ),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                valueText,
                                maxLines: 1,
                                softWrap: false,
                                style: context.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: isPenInk
                                      ? colors.primary
                                      : colors.textPrimary,
                                  fontFeatures: AppTypography.tabularFeatures,
                                ),
                              ),
                              if (unitLabel != null) ...[
                                AppSpacing.horizontalGap4,
                                Text(
                                  unitLabel!,
                                  maxLines: 1,
                                  softWrap: false,
                                  style:
                                      context.textTheme.labelSmall?.copyWith(
                                    color: colors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          AppSpacing.horizontalGap4,
          Container(width: 1, height: 24, color: colors.divider),
          AppSpacing.horizontalGap4,
          Semantics(
            label: incrementLabel,
            button: true,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onIncrement,
                borderRadius: BorderRadius.horizontal(
                  right: Radius.circular(radius.small),
                ),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: LiftrIcon(
                      LiftrIconName.plus,
                      size: 16,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class NumericEditDialog extends StatefulWidget {
  const NumericEditDialog({
    super.key,
    required this.title,
    required this.initialValue,
    required this.decimal,
    required this.formatWeight,
    this.quickRepsOptions,
    this.quickWeightDeltas,
    this.minValue,
    this.maxValue,
    this.rangeErrorMessage,
    this.onOpenPlateCalculator,
  });

  final String title;
  final String initialValue;
  final bool decimal;
  final String Function(double) formatWeight;
  final List<int>? quickRepsOptions;
  final List<double>? quickWeightDeltas;
  final double? minValue;
  final double? maxValue;
  final String? rangeErrorMessage;
  final ValueChanged<double>? onOpenPlateCalculator;

  @override
  State<NumericEditDialog> createState() => _NumericEditDialogState();
}

class _NumericEditDialogState extends State<NumericEditDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initialValue.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirm() {
    final text = _controller.text;
    final trimmed = text.trim();
    final min = widget.minValue;
    final max = widget.maxValue;
    if (trimmed.isNotEmpty && min != null && max != null) {
      final parsed = parsePtBrDouble(trimmed);
      if (parsed == null || parsed < min || parsed > max) {
        setState(() {
          _errorText =
              widget.rangeErrorMessage ?? 'Informe um valor entre $min e $max';
        });
        return;
      }
    }
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final quickReps = widget.quickRepsOptions;
    final quickDeltas = widget.quickWeightDeltas;

    return AlertDialog(
      backgroundColor: colors.surface,
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            style: context.textTheme.titleLarge?.copyWith(
              color: colors.primary,
              fontFeatures: AppTypography.tabularFeatures,
            ),
            keyboardType: TextInputType.numberWithOptions(
              decimal: widget.decimal,
            ),
            inputFormatters: [
              if (widget.decimal)
                PtBrDecimalInputFormatter(maxDecimalDigits: 2)
              else
                FilteringTextInputFormatter.digitsOnly,
            ],
            decoration: InputDecoration(
              errorText: _errorText,
              filled: false,
              border: UnderlineInputBorder(
                borderSide: BorderSide(color: colors.divider),
              ),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: colors.divider),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: colors.primary, width: 1.5),
              ),
            ),
            onChanged: (_) {
              if (_errorText != null) {
                setState(() => _errorText = null);
              }
            },
            onSubmitted: (_) => _confirm(),
          ),
          if (quickReps != null && quickReps.isNotEmpty) ...[
            AppSpacing.verticalGap12,
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: quickReps.map((val) {
                return ActionChip(
                  label: Text(
                    '$val',
                    style: context.textTheme.labelMedium?.copyWith(
                      fontFeatures: AppTypography.tabularFeatures,
                    ),
                  ),
                  backgroundColor: colors.surfaceSubtle,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  onPressed: () => Navigator.pop(context, '$val'),
                );
              }).toList(),
            ),
          ],
          if (quickDeltas != null && quickDeltas.isNotEmpty) ...[
            AppSpacing.verticalGap12,
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: quickDeltas.map((delta) {
                final sign = delta > 0 ? '+' : '';
                final label = delta == delta.toInt()
                    ? '$sign${delta.toInt()} kg'
                    : '$sign${delta.toStringAsFixed(1).replaceAll('.', ',')} kg';
                return ActionChip(
                  label: Text(
                    label,
                    style: context.textTheme.labelSmall?.copyWith(
                      fontFeatures: AppTypography.tabularFeatures,
                    ),
                  ),
                  backgroundColor: colors.surfaceSubtle,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  onPressed: () {
                    final currentVal =
                        parsePtBrDouble(_controller.text) ?? 0.0;
                    final nextVal = (currentVal + delta).clamp(0.0, 1000.0);
                    setState(() => _errorText = null);
                    _controller.text = widget.formatWeight(nextVal);
                    _controller.selection = TextSelection(
                      baseOffset: 0,
                      extentOffset: _controller.text.length,
                    );
                  },
                );
              }).toList(),
            ),
          ],
          if (widget.onOpenPlateCalculator != null) ...[
            AppSpacing.verticalGap8,
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  final parsed = parsePtBrDouble(_controller.text) ?? 20.0;
                  Navigator.pop(context);
                  widget.onOpenPlateCalculator!(parsed);
                },
                icon: const Icon(Icons.calculate_outlined, size: 18),
                label: const Text('Calcular anilhas'),
                style: TextButton.styleFrom(
                  foregroundColor: colors.primary,
                  minimumSize: const Size(48, 48),
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        AppButton.text(
          label: 'Cancelar',
          onPressed: () => Navigator.pop(context),
        ),
        AppButton.primary(
          label: 'Aplicar',
          compact: true,
          onPressed: _confirm,
        ),
      ],
    );
  }
}
