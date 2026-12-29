import 'dart:async';

import 'package:flutter/material.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';

/// Leaf widget that renders and ticks elapsed workout duration (`mm:ss`)
/// independently so the parent [WorkoutSessionScreen] never rebuilds every
/// second.
class SessionElapsedText extends StatefulWidget {
  const SessionElapsedText({
    super.key,
    required this.startedAt,
    this.nowProvider,
    this.style,
  });

  final DateTime startedAt;
  final DateTime Function()? nowProvider;
  final TextStyle? style;

  /// Returns non-negative elapsed seconds from [startedAt] until [now].
  static int computeElapsedSeconds(DateTime startedAt, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    final diff = reference.toUtc().difference(startedAt.toUtc()).inSeconds;
    return diff < 0 ? 0 : diff;
  }

  /// Formats [totalSeconds] as `mm:ss`.
  static String formatElapsed(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final m = safe ~/ 60;
    final s = safe % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  State<SessionElapsedText> createState() => _SessionElapsedTextState();
}

class _SessionElapsedTextState extends State<SessionElapsedText> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = SessionElapsedText.computeElapsedSeconds(
      widget.startedAt,
      now: widget.nowProvider?.call(),
    );
    final formatted = SessionElapsedText.formatElapsed(elapsed);
    final minutes = elapsed ~/ 60;
    final seconds = elapsed % 60;
    return Semantics(
      label: 'Tempo de treino: $minutes minutos e $seconds segundos',
      excludeSemantics: true,
      child: Text(
        formatted,
        maxLines: 1,
        softWrap: false,
        style: (widget.style ?? const TextStyle()).copyWith(
          fontFeatures: AppTypography.tabularFeatures,
        ),
      ),
    );
  }
}
