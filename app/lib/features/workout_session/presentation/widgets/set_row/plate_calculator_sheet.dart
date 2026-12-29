import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/utils/pt_br_copy_utils.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';

/// Standard gym plates available per side of a barbell (in kg, descending).
const List<double> kStandardBarbellPlatesKg = <double>[
  25,
  20,
  15,
  10,
  5,
  2.5,
  1.25,
];

/// Computes the greedy plate breakdown for one side of the barbell.
({List<double> platesPerSide, double achievedTotalKg, double remainderKg})
calculatePlatesPerSide({
  required double totalWeightKg,
  required double barWeightKg,
  List<double> availablePlatesKg = kStandardBarbellPlatesKg,
}) {
  if (totalWeightKg <= barWeightKg) {
    return (
      platesPerSide: const <double>[],
      achievedTotalKg: barWeightKg,
      remainderKg: 0.0,
    );
  }
  var remainingPerSide = (totalWeightKg - barWeightKg) / 2.0;
  final plates = <double>[];
  for (final plate in availablePlatesKg) {
    while (remainingPerSide + 0.001 >= plate) {
      plates.add(plate);
      remainingPerSide -= plate;
    }
  }
  final perSideTotal = plates.fold<double>(0.0, (sum, p) => sum + p);
  final achieved = barWeightKg + perSideTotal * 2.0;
  return (
    platesPerSide: plates,
    achievedTotalKg: achieved,
    remainderKg: (totalWeightKg - achieved).abs() < 0.01
        ? 0.0
        : totalWeightKg - achieved,
  );
}

Future<void> showPlateCalculatorSheet(
  BuildContext context, {
  required double targetWeightKg,
}) {
  return showLiftrSheet<void>(
    context: context,
    title: 'Calculadora de anilhas',
    builder: (_) => _PlateCalculatorBody(targetWeightKg: targetWeightKg),
  );
}

class _PlateCalculatorBody extends StatefulWidget {
  const _PlateCalculatorBody({required this.targetWeightKg});

  final double targetWeightKg;

  @override
  State<_PlateCalculatorBody> createState() => _PlateCalculatorBodyState();
}

class _PlateCalculatorBodyState extends State<_PlateCalculatorBody> {
  double _barWeightKg = 20.0;

  String _formatPlate(double kg) {
    if (kg == kg.roundToDouble()) return '${kg.toInt()}';
    return kg.toString().replaceAll('.', ',');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final result = calculatePlatesPerSide(
      totalWeightKg: widget.targetWeightKg,
      barWeightKg: _barWeightKg,
    );

    final groupedCounts = <double, int>{};
    for (final p in result.platesPerSide) {
      groupedCounts[p] = (groupedCounts[p] ?? 0) + 1;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Carga total: ${formatWeightKgPtBr(widget.targetWeightKg)}',
          style: context.textTheme.titleMedium?.copyWith(
            color: colors.primary,
            fontFeatures: AppTypography.tabularFeatures,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Peso da barra',
          style: context.textTheme.labelSmall?.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [20.0, 15.0, 10.0].map((bar) {
            final selected = (_barWeightKg - bar).abs() < 0.01;
            return Semantics(
              button: true,
              selected: selected,
              label: 'Barra de ${bar.toInt()} kg',
              child: Material(
                color: selected ? colors.textPrimary : colors.surfaceSubtle,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _barWeightKg = bar);
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 68,
                      minHeight: 48,
                    ),
                    child: Center(
                      widthFactor: 1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          '${bar.toInt()} kg',
                          style: context.textTheme.labelMedium?.copyWith(
                            color: selected
                                ? colors.background
                                : colors.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontFeatures: AppTypography.tabularFeatures,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 20),
        if (result.platesPerSide.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(radius.medium),
            ),
            child: Text(
              widget.targetWeightKg < _barWeightKg
                  ? 'A carga é menor que o peso da barra selecionada (${_barWeightKg.toInt()} kg).'
                  : 'Apenas a barra (${_barWeightKg.toInt()} kg), sem anilhas extras.',
              style: context.textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
          )
        else ...[
          Text(
            'Por lado da barra',
            style: context.textTheme.labelSmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(radius.medium),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 28,
                    height: 10,
                    decoration: BoxDecoration(
                      color: colors.textTertiary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  for (final plate in result.platesPerSide)
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      width: plate >= 15
                          ? 22
                          : plate >= 5
                          ? 18
                          : 14,
                      height: plate >= 20
                          ? 72
                          : plate >= 10
                          ? 58
                          : plate >= 5
                          ? 46
                          : 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.textPrimary,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Text(
                            _formatPlate(plate),
                            style: context.textTheme.labelSmall?.copyWith(
                              color: colors.background,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                              fontFeatures: AppTypography.tabularFeatures,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Container(
                    width: 14,
                    height: 10,
                    decoration: BoxDecoration(
                      color: colors.textTertiary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: groupedCounts.entries.map((entry) {
              return Text(
                '${entry.value}× ${_formatPlate(entry.key)} kg',
                style: context.textTheme.bodyMedium?.copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppTypography.tabularFeatures,
                ),
              );
            }).toList(),
          ),
          if (result.remainderKg.abs() >= 0.01) ...[
            const SizedBox(height: 8),
            Text(
              'Total montado: ${formatWeightKgPtBr(result.achievedTotalKg)} (diferença de ${formatWeightKgPtBr(result.remainderKg.abs())})',
              style: context.textTheme.bodySmall?.copyWith(
                color: colors.textSecondary,
                fontFeatures: AppTypography.tabularFeatures,
              ),
            ),
          ],
        ],
      ],
    );
  }
}
