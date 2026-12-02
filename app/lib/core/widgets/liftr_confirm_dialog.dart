import 'package:flutter/material.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_spacing.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';

/// Unified confirmation dialog for destructive and guarded actions.
/// Returns `true` only when the user explicitly confirms; returns `false` on cancel or dismiss.
Future<bool> showLiftrConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancelar',
  IconData? icon,
  LiftrIconName? liftrIcon,
  bool isDestructive = true,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final colors = ctx.appColors;
      final spacing = ctx.appSpacing;
      final toneColor = isDestructive ? colors.danger : colors.textPrimary;

      return AlertDialog(
        contentPadding: EdgeInsets.fromLTRB(
          spacing.space20,
          spacing.space24,
          spacing.space20,
          spacing.space20,
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (liftrIcon != null) ...[
                Center(
                  child: LiftrIcon(liftrIcon, size: 24, color: toneColor),
                ),
                SizedBox(height: spacing.space12),
              ] else if (icon != null) ...[
                Center(child: Icon(icon, size: 24, color: toneColor)),
                SizedBox(height: spacing.space12),
              ],
              Text(
                title,
                style: ctx.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              SizedBox(height: spacing.space8),
              Text(
                message,
                style: ctx.textTheme.bodyMedium?.copyWith(
                  color: colors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: spacing.space24),
              if (isDestructive)
                AppButton.destructive(
                  label: confirmLabel,
                  autofocus: false,
                  onPressed: () => Navigator.of(ctx).pop(true),
                )
              else
                AppButton.primary(
                  label: confirmLabel,
                  autofocus: false,
                  onPressed: () => Navigator.of(ctx).pop(true),
                ),
              SizedBox(height: spacing.space8),
              AppButton.secondary(
                label: cancelLabel,
                autofocus: isDestructive,
                onPressed: () => Navigator.of(ctx).pop(false),
              ),
            ],
          ),
        ),
      );
    },
  );
  return result ?? false;
}
