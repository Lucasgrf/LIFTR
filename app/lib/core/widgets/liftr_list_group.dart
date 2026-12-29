import 'package:flutter/material.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';

/// Grouped surface container for settings and profile rows with hairline dividers.
class LiftrListGroup extends StatelessWidget {
  const LiftrListGroup({super.key, required this.children, this.header});

  final List<Widget> children;
  final String? header;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final cardRadius = BorderRadius.circular(radius.large);

    final group = Container(
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: cardRadius,
      ),
      child: ClipRRect(
        borderRadius: cardRadius,
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              for (int i = 0; i < children.length; i++) ...[
                children[i],
                if (i < children.length - 1)
                  Divider(height: 1, indent: 16, color: colors.divider),
              ],
            ],
          ),
        ),
      ),
    );

    if (header == null) {
      return group;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(
            header!,
            style: context.textTheme.headlineSmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ),
        group,
      ],
    );
  }
}

/// Interactive or informational row inside a [LiftrListGroup].
class LiftrListRow extends StatelessWidget {
  const LiftrListRow({
    super.key,
    required this.label,
    this.value = '',
    this.subtitle,
    this.valueColor,
    this.labelColor,
    this.leading,
    this.trailing,
    this.showChevron = true,
    this.onTap,
  });

  /// Accessible toggle row using [MergeSemantics], full-row [InkWell], and [Switch.adaptive].
  const factory LiftrListRow.toggle({
    Key? key,
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
    String? subtitle,
    Color? activeColor,
  }) = _LiftrToggleListRow;

  final String label;
  final String value;
  final String? subtitle;
  final Color? valueColor;
  final Color? labelColor;
  final Widget? leading;
  final Widget? trailing;
  final bool showChevron;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final labelColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          label,
          style: context.textTheme.bodyLarge?.copyWith(
            color: labelColor ?? colors.textPrimary,
            fontWeight: FontWeight.w500,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            style: context.textTheme.bodyMedium?.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ],
      ],
    );

    final Widget? trailingWidget = trailing != null
        ? trailing!
        : (showChevron
              ? LiftrIcon(
                  LiftrIconName.chevron,
                  size: 20,
                  color: colors.textTertiary,
                )
              : null);

    final rowContent = LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final stackValueBelow =
            value.isNotEmpty &&
            (constraints.maxWidth < 340 ||
                (textScale > 1.15 && value.length > 16));

        return Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: stackValueBelow
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          labelColumn,
                          const SizedBox(height: 4),
                          Text(
                            value,
                            style: context.textTheme.labelMedium?.copyWith(
                              color: valueColor ?? colors.textSecondary,
                              fontFeatures: AppTypography.tabularFeatures,
                            ),
                          ),
                        ],
                      )
                    : labelColumn,
              ),
              if (value.isNotEmpty && !stackValueBelow) ...[
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * 0.45,
                  ),
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: context.textTheme.labelMedium?.copyWith(
                      color: valueColor ?? colors.textSecondary,
                      fontFeatures: AppTypography.tabularFeatures,
                    ),
                  ),
                ),
              ],
              if (trailingWidget != null) ...[
                const SizedBox(width: 8),
                trailingWidget,
              ],
            ],
          ),
        );
      },
    );

    if (onTap == null) {
      return rowContent;
    }

    return Semantics(
      button: true,
      child: InkWell(onTap: onTap, child: rowContent),
    );
  }
}

class _LiftrToggleListRow extends LiftrListRow {
  const _LiftrToggleListRow({
    super.key,
    required super.label,
    required bool value,
    required this.onChanged,
    super.subtitle,
    this.activeColor,
  }) : toggleValue = value;

  final bool toggleValue;
  final ValueChanged<bool> onChanged;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return MergeSemantics(
      child: InkWell(
        onTap: () => onChanged(!toggleValue),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      label,
                      style: context.textTheme.bodyLarge?.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: context.textTheme.bodyMedium?.copyWith(
                          color: colors.textSecondary,
                          fontFeatures: AppTypography.tabularFeatures,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Switch.adaptive(
                value: toggleValue,
                activeTrackColor: activeColor ?? colors.textPrimary,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
