import 'package:flutter/material.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_spacing.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/theme/fitness_colors.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/set_row/tactile_stepper.dart';

/// Compact collapsed set row used for completed and inactive pending sets.
class LoggedSetCompactRow extends StatelessWidget {
  const LoggedSetCompactRow({
    super.key,
    required this.displayLabel,
    required this.badgeBox,
    required this.weightText,
    required this.repsText,
    required this.rirText,
    required this.showRir,
    required this.isDone,
    this.isPr = false,
    required this.isDropSet,
    required this.dropSets,
    required this.formatWeight,
    required this.compactCheckButton,
    this.onRequestExpand,
  });

  final String displayLabel;
  final Widget badgeBox;
  final String weightText;
  final String repsText;
  final String rirText;
  final bool showRir;
  final bool isDone;
  final bool isPr;
  final bool isDropSet;
  final List<DropSetEntry> dropSets;
  final String Function(double) formatWeight;
  final Widget compactCheckButton;
  final VoidCallback? onRequestExpand;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final fitnessColors = context.fitnessColors;
    final stateWord = isDone ? 'concluída' : 'pendente';
    final prWord = isDone && isPr ? ', novo recorde pessoal' : '';
    final compactSemanticLabel = isDropSet && dropSets.isNotEmpty
        ? '$displayLabel, drop-set, $weightText kg, $repsText repetições, drop ${dropSets.map((d) => '${formatWeight(d.weightKg)} kg por ${d.repsCompleted} repetições').join(', ')}, $stateWord$prWord. Toque duas vezes para editar'
        : '$displayLabel, $weightText kg, $repsText repetições, $stateWord$prWord. Toque duas vezes para editar';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Semantics(
            container: true,
            button: true,
            label: compactSemanticLabel,
            onTapHint: 'expandir para editar',
            onTap: onRequestExpand,
            child: ExcludeSemantics(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onRequestExpand,
                  borderRadius: BorderRadius.circular(radius.small),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            badgeBox,
                            AppSpacing.horizontalGap8,
                            Expanded(
                              flex: 12,
                              child: CompactValueCell(
                                valueText: weightText,
                                isCompleted: isDone,
                              ),
                            ),
                            AppSpacing.horizontalGap8,
                            Expanded(
                              flex: 10,
                              child: CompactValueCell(
                                valueText: repsText,
                                isCompleted: isDone,
                              ),
                            ),
                            if (showRir) ...[
                              AppSpacing.horizontalGap8,
                              SizedBox(
                                width: 52,
                                child: CompactValueCell(
                                  valueText: rirText,
                                  isCompleted: isDone,
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (isDone && isPr)
                          Padding(
                            padding: EdgeInsets.only(
                              top: context.appSpacing.space2,
                              left: 52,
                            ),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.primary.withValues(alpha: 0.14),
                                  borderRadius:
                                      BorderRadius.circular(radius.xs),
                                  border: Border.all(
                                    color: colors.primary.withValues(
                                      alpha: 0.4,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  'PR',
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: colors.primary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 10,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (isDropSet && dropSets.isNotEmpty)
                          Padding(
                            padding: EdgeInsets.only(
                              top: context.appSpacing.space4,
                              left: context.appSpacing.space4,
                            ),
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: context.appSpacing.space8,
                                vertical: context.appSpacing.space2,
                              ),
                              decoration: BoxDecoration(
                                color: fitnessColors.dropSetTag.withValues(
                                  alpha: 0.06,
                                ),
                                borderRadius: BorderRadius.circular(radius.xs),
                                border: Border(
                                  left: BorderSide(
                                    color: fitnessColors.dropSetTag,
                                    width: 2.5,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  LiftrIcon(
                                    LiftrIconName.chevron,
                                    size: 13,
                                    color: fitnessColors.dropSetTag,
                                  ),
                                  AppSpacing.horizontalGap4,
                                  Expanded(
                                    child: Text(
                                      dropSets
                                          .map(
                                            (d) =>
                                                '${formatWeight(d.weightKg)} kg × ${d.repsCompleted}',
                                          )
                                          .join(' · '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.textTheme.labelSmall
                                          ?.copyWith(
                                            color: fitnessColors.dropSetTag,
                                            fontWeight: FontWeight.w600,
                                            fontFeatures:
                                                AppTypography.tabularFeatures,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        AppSpacing.horizontalGap8,
        compactCheckButton,
      ],
    );
  }
}
