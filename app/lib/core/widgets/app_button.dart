import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_motion.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_spacing.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';

enum AppButtonType { primary, secondary, text, destructive }

class AppButton extends StatefulWidget {
  const AppButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
    this.liftrIcon,
    this.compact = false,
    this.autofocus = false,
  }) : _type = AppButtonType.primary;

  const AppButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
    this.liftrIcon,
    this.compact = false,
    this.autofocus = false,
  }) : _type = AppButtonType.secondary;

  const AppButton.text({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
    this.liftrIcon,
    this.compact = false,
    this.autofocus = false,
  }) : _type = AppButtonType.text;

  const AppButton.destructive({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
    this.liftrIcon,
    this.compact = false,
    this.autofocus = false,
  }) : _type = AppButtonType.destructive;

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final IconData? icon;
  final LiftrIconName? liftrIcon;
  final bool compact;
  final bool autofocus;
  final AppButtonType _type;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _isPressed = false;

  void _handleTap() {
    if (widget.onPressed == null || widget.isLoading) return;
    HapticFeedback.lightImpact();
    widget.onPressed!();
  }

  void _setPressed(bool pressed) {
    if (_isPressed == pressed) return;
    setState(() => _isPressed = pressed);
  }

  Widget _buttonLabel(BuildContext context, Color foreground) {
    final isText = widget._type == AppButtonType.text;
    final baseStyle = (widget.compact || isText)
        ? Theme.of(context).textTheme.labelMedium
        : Theme.of(context).textTheme.labelLarge;

    return Text(
      widget.label,
      textAlign: TextAlign.center,
      style: baseStyle?.copyWith(
        color: foreground,
        decoration: isText ? TextDecoration.underline : null,
        decorationColor: isText ? foreground : null,
        decorationThickness: isText ? 1.5 : null,
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  ButtonStyle _focusRing(
    ButtonStyle base,
    Color focusColor, {
    BorderSide? restingSide,
  }) {
    return base.copyWith(
      side: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.focused)) {
          return BorderSide(color: focusColor, width: 2);
        }
        return restingSide;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final motion = context.appMotion;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final isDisabled = widget.onPressed == null || widget.isLoading;

    final Color fgColor;
    switch (widget._type) {
      case AppButtonType.primary:
        fgColor = isDisabled ? colors.textDisabled : colors.background;
        break;
      case AppButtonType.destructive:
        fgColor = isDisabled ? colors.textDisabled : colors.onPrimary;
        break;
      case AppButtonType.secondary:
      case AppButtonType.text:
        fgColor = isDisabled ? colors.textDisabled : colors.textPrimary;
        break;
    }

    final isTextButton = widget._type == AppButtonType.text;
    final shrinkWrap = isTextButton || widget.compact;
    final iconSize = widget.compact ? 20.0 : 22.0;

    final content = Row(
      mainAxisSize: shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.isLoading) ...[
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              value: disableAnimations ? 0.75 : null,
              valueColor: AlwaysStoppedAnimation<Color>(fgColor),
            ),
          ),
          AppSpacing.horizontalGap8,
        ] else if (widget.liftrIcon != null) ...[
          LiftrIcon(
            widget.liftrIcon!,
            size: iconSize,
            color: fgColor,
            strokeWidth: 2.0,
          ),
          AppSpacing.horizontalGap8,
        ] else if (widget.icon != null) ...[
          Icon(widget.icon, size: 20, color: fgColor),
          AppSpacing.horizontalGap8,
        ],
        if (shrinkWrap)
          Flexible(child: _buttonLabel(context, fgColor))
        else
          Expanded(child: _buttonLabel(context, fgColor)),
      ],
    );

    final minHeight = widget.compact ? 48.0 : 56.0;
    final hPad = widget.compact ? 16.0 : 20.0;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius.medium),
    );

    final Widget button;
    switch (widget._type) {
      case AppButtonType.primary:
        button = ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: widget.compact ? 48 : double.infinity,
            minHeight: minHeight,
          ),
          child: ElevatedButton(
            autofocus: widget.autofocus,
            onPressed: isDisabled ? null : _handleTap,
            style: _focusRing(
              ElevatedButton.styleFrom(
                padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 12),
                backgroundColor: colors.textPrimary,
                foregroundColor: colors.background,
                disabledBackgroundColor: colors.surfaceElevated,
                disabledForegroundColor: colors.textDisabled,
                shape: shape,
                elevation: 0,
                shadowColor: Colors.transparent,
              ),
              colors.borderFocus,
              restingSide: BorderSide.none,
            ),
            child: content,
          ),
        );
        break;
      case AppButtonType.destructive:
        button = ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: widget.compact ? 48 : double.infinity,
            minHeight: minHeight,
          ),
          child: ElevatedButton(
            autofocus: widget.autofocus,
            onPressed: isDisabled ? null : _handleTap,
            style: _focusRing(
              ElevatedButton.styleFrom(
                padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 12),
                backgroundColor: colors.danger,
                foregroundColor: colors.onPrimary,
                disabledBackgroundColor: colors.surfaceElevated,
                disabledForegroundColor: colors.textDisabled,
                shape: shape,
                elevation: 0,
                shadowColor: Colors.transparent,
              ),
              colors.borderFocus,
              restingSide: BorderSide.none,
            ),
            child: content,
          ),
        );
        break;
      case AppButtonType.secondary:
        final lineColor =
            isDisabled ? colors.borderSubtle : colors.textPrimary;
        button = ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: widget.compact ? 48 : double.infinity,
            minHeight: minHeight,
          ),
          child: OutlinedButton(
            autofocus: widget.autofocus,
            onPressed: isDisabled ? null : _handleTap,
            style: _focusRing(
              OutlinedButton.styleFrom(
                padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 12),
                foregroundColor: colors.textPrimary,
                disabledForegroundColor: colors.textDisabled,
                backgroundColor: Colors.transparent,
                side: BorderSide(color: lineColor, width: 1.5),
                shape: shape,
              ),
              colors.borderFocus,
              restingSide: BorderSide(color: lineColor, width: 1.5),
            ),
            child: content,
          ),
        );
        break;
      case AppButtonType.text:
        button = TextButton(
          autofocus: widget.autofocus,
          onPressed: isDisabled ? null : _handleTap,
          style: _focusRing(
            TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: colors.textPrimary,
              disabledForegroundColor: colors.textDisabled,
              shape: shape,
            ),
            colors.borderFocus,
            restingSide: BorderSide.none,
          ),
          child: content,
        );
        break;
    }

    return Listener(
      onPointerDown: isDisabled ? null : (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: (!disableAnimations && _isPressed && !isDisabled) ? 0.96 : 1.0,
        duration: motion.resolve(context, motion.fast),
        curve: motion.curveStandard,
        child: button,
      ),
    );
  }
}
