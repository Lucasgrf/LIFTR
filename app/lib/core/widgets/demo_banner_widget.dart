import 'package:flutter/material.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';

/// Discreet editorial banner shown at the top of the app shell when running
/// with `--dart-define=DEMO_MODE=true`.
class DemoBannerWidget extends StatelessWidget {
  const DemoBannerWidget({
    super.key,
    required this.onReset,
    this.isResetting = false,
  });

  final VoidCallback onReset;
  final bool isResetting;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    const text = 'Modo Demo (dados locais · IA ativa)';

    return Semantics(
      explicitChildNodes: true,
      label: text,
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.only(left: 20, right: 8),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.divider)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.bodySmall?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ),
            Semantics(
              label: 'Resetar dados da demo',
              button: true,
              child: TextButton(
                onPressed: isResetting ? null : onReset,
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  foregroundColor: colors.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  textStyle: context.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(isResetting ? 'Resetando...' : 'Resetar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
