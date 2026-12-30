import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/features/history/domain/services/muscle_volume_heatmap_service.dart';

/// 100% offline vector anatomical human silhouette (Front & Back) shaded in
/// LIFTR's editorial palette (no neon glow, light & dark compatible).
class AnatomicalBodyHeatmap extends StatelessWidget {
  const AnatomicalBodyHeatmap({
    super.key,
    required this.report,
    this.selectedMuscle,
    this.onSelectMuscle,
    this.compact = false,
  });

  final MuscleHeatmapReport report;
  final AnatomicalMuscle? selectedMuscle;
  final ValueChanged<AnatomicalMuscle?>? onSelectMuscle;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final trained = report.trainedEntries;
    final maxFigureHeight = compact ? 200.0 : 280.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _FigureColumn(
                label: 'FRENTE',
                isFront: true,
                maxHeight: maxFigureHeight,
                report: report,
                selectedMuscle: selectedMuscle,
                onSelectMuscle: onSelectMuscle,
                isDark: isDark,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _FigureColumn(
                label: 'COSTAS',
                isFront: false,
                maxHeight: maxFigureHeight,
                report: report,
                selectedMuscle: selectedMuscle,
                onSelectMuscle: onSelectMuscle,
                isDark: isDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Editorial intensity legend (overflow-safe at 320dp @ 2.0x)
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 6,
          children: [
            _LegendItem(
              color: isDark
                  ? colors.surfaceVariant
                  : colors.surfaceSubtle,
              borderColor: colors.borderSubtle,
              label: 'Sem volume',
            ),
            _LegendItem(
              color: colors.primary.withValues(alpha: isDark ? 0.34 : 0.25),
              label: 'Leve',
            ),
            _LegendItem(
              color: colors.primary.withValues(alpha: isDark ? 0.65 : 0.58),
              label: 'Médio',
            ),
            _LegendItem(
              color: colors.primary,
              label: 'Intenso',
            ),
          ],
        ),
        if (trained.isNotEmpty && onSelectMuscle != null) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final entry in trained.take(compact ? 6 : 13))
                _MuscleChip(
                  entry: entry,
                  selected: selectedMuscle == entry.muscle,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSelectMuscle!(
                      selectedMuscle == entry.muscle ? null : entry.muscle,
                    );
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _FigureColumn extends StatelessWidget {
  const _FigureColumn({
    required this.label,
    required this.isFront,
    required this.maxHeight,
    required this.report,
    required this.selectedMuscle,
    required this.onSelectMuscle,
    required this.isDark,
  });

  final String label;
  final bool isFront;
  final double maxHeight;
  final MuscleHeatmapReport report;
  final AnatomicalMuscle? selectedMuscle;
  final ValueChanged<AnatomicalMuscle?>? onSelectMuscle;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final regions = _regionsForSide(isFront: isFront);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: context.textTheme.labelSmall?.copyWith(
            color: colors.textSecondary,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
          ),
        ),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: AspectRatio(
            aspectRatio: 100 / 210,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(constraints.maxWidth, constraints.maxHeight);
                final scaleX = size.width / 100.0;
                final scaleY = size.height / 210.0;
                final matrix = Matrix4.diagonal3Values(scaleX, scaleY, 1.0);

                return Semantics(
                  label: isFront
                      ? 'Silhueta anatômica frontal'
                      : 'Silhueta anatômica de costas',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: onSelectMuscle == null
                        ? null
                        : (details) {
                            final pt = details.localPosition;
                            for (final region in regions) {
                              for (final p in region.paths) {
                                final scaled = p.transform(matrix.storage);
                                if (scaled.contains(pt)) {
                                  HapticFeedback.selectionClick();
                                  onSelectMuscle!(
                                    selectedMuscle == region.muscle
                                        ? null
                                        : region.muscle,
                                  );
                                  return;
                                }
                              }
                            }
                          },
                    child: CustomPaint(
                      size: size,
                      painter: _AnatomicalSilhouettePainter(
                        regions: regions,
                        report: report,
                        selectedMuscle: selectedMuscle,
                        primaryColor: colors.primary,
                        baseFill: isDark
                            ? colors.surfaceVariant
                            : colors.surfaceSubtle,
                        outlineColor: colors.borderInteractive,
                        selectedStrokeColor: colors.textPrimary,
                        isDark: isDark,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _MuscleRegion {
  const _MuscleRegion(this.muscle, this.paths);

  final AnatomicalMuscle muscle;
  final List<Path> paths;
}

class _AnatomicalSilhouettePainter extends CustomPainter {
  const _AnatomicalSilhouettePainter({
    required this.regions,
    required this.report,
    required this.selectedMuscle,
    required this.primaryColor,
    required this.baseFill,
    required this.outlineColor,
    required this.selectedStrokeColor,
    required this.isDark,
  });

  final List<_MuscleRegion> regions;
  final MuscleHeatmapReport report;
  final AnatomicalMuscle? selectedMuscle;
  final Color primaryColor;
  final Color baseFill;
  final Color outlineColor;
  final Color selectedStrokeColor;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100.0, size.height / 210.0);

    final silhouette = _buildBodyOutline();
    final bodyPaint = Paint()
      ..color = baseFill
      ..style = PaintingStyle.fill;
    final outlinePaint = Paint()
      ..color = outlineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(silhouette, bodyPaint);

    // Draw muscle regions shaded by normalized intensity
    for (final region in regions) {
      final entry = report.entriesByMuscle[region.muscle];
      final intensity = entry?.intensity ?? 0.0;
      final isSelected = selectedMuscle == region.muscle;

      final Color fill;
      if (intensity <= 0) {
        fill = baseFill;
      } else if (intensity < 0.35) {
        fill = primaryColor.withValues(alpha: isDark ? 0.34 : 0.25);
      } else if (intensity < 0.70) {
        fill = primaryColor.withValues(alpha: isDark ? 0.65 : 0.58);
      } else {
        fill = primaryColor;
      }

      final fillPaint = Paint()
        ..color = fill
        ..style = PaintingStyle.fill;
      final strokePaint = Paint()
        ..color = isSelected
            ? selectedStrokeColor
            : outlineColor.withValues(alpha: intensity > 0 ? 0.45 : 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? 2.0 : 0.75
        ..strokeJoin = StrokeJoin.round;

      for (final path in region.paths) {
        canvas.drawPath(path, fillPaint);
        canvas.drawPath(path, strokePaint);
      }
    }

    // Crisp outer silhouette stroke on top
    canvas.drawPath(silhouette, outlinePaint);

    // Subtle head oval
    final headRect = const Rect.fromLTWH(39, 6, 22, 26);
    canvas.drawOval(headRect, bodyPaint);
    canvas.drawOval(headRect, outlinePaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AnatomicalSilhouettePainter oldDelegate) {
    return oldDelegate.report != report ||
        oldDelegate.selectedMuscle != selectedMuscle ||
        oldDelegate.primaryColor != primaryColor ||
        oldDelegate.isDark != isDark;
  }
}

Path _buildBodyOutline() {
  final p = Path()
    // Neck -> shoulders -> left arm
    ..moveTo(45, 32)
    ..lineTo(44, 38)
    ..lineTo(27, 43)
    ..quadraticBezierTo(19, 46, 17, 56)
    ..lineTo(13, 84)
    ..lineTo(8, 108)
    ..quadraticBezierTo(7, 114, 12, 115)
    ..quadraticBezierTo(16, 114, 18, 108)
    ..lineTo(24, 83)
    ..lineTo(29, 66)
    // Torso left -> hip -> left leg
    ..lineTo(31, 90)
    ..lineTo(29, 106)
    ..quadraticBezierTo(27, 126, 30, 146)
    ..lineTo(31, 168)
    ..lineTo(32, 198)
    ..quadraticBezierTo(31, 204, 37, 205)
    ..lineTo(43, 204)
    ..quadraticBezierTo(45, 198, 43, 192)
    ..lineTo(45, 166)
    ..lineTo(48, 126)
    ..lineTo(50, 114)
    // Right leg mirror
    ..lineTo(52, 126)
    ..lineTo(55, 166)
    ..lineTo(57, 192)
    ..quadraticBezierTo(55, 198, 57, 204)
    ..lineTo(63, 205)
    ..quadraticBezierTo(69, 204, 68, 198)
    ..lineTo(69, 168)
    ..lineTo(70, 146)
    ..quadraticBezierTo(73, 126, 71, 106)
    ..lineTo(69, 90)
    // Torso right -> right arm -> neck
    ..lineTo(71, 66)
    ..lineTo(76, 83)
    ..lineTo(82, 108)
    ..quadraticBezierTo(84, 114, 88, 115)
    ..quadraticBezierTo(93, 114, 92, 108)
    ..lineTo(87, 84)
    ..lineTo(83, 56)
    ..quadraticBezierTo(81, 46, 73, 43)
    ..lineTo(56, 38)
    ..lineTo(55, 32)
    ..close();
  return p;
}

Path _rrect(double left, double top, double right, double bottom, double r) {
  return Path()
    ..addRRect(
      RRect.fromLTRBR(left, top, right, bottom, Radius.circular(r)),
    );
}

Path _poly(List<Offset> pts) {
  final p = Path()..moveTo(pts.first.dx, pts.first.dy);
  for (var i = 1; i < pts.length; i++) {
    p.lineTo(pts[i].dx, pts[i].dy);
  }
  return p..close();
}

List<_MuscleRegion> _regionsForSide({required bool isFront}) {
  if (isFront) {
    return [
      _MuscleRegion(AnatomicalMuscle.shoulders, [
        _rrect(20, 44, 30, 58, 5),
        _rrect(70, 44, 80, 58, 5),
      ]),
      _MuscleRegion(AnatomicalMuscle.chest, [
        _poly(const [
          Offset(31, 46),
          Offset(49, 46),
          Offset(49, 64),
          Offset(34, 65),
          Offset(30, 57),
        ]),
        _poly(const [
          Offset(51, 46),
          Offset(69, 46),
          Offset(70, 57),
          Offset(66, 65),
          Offset(51, 64),
        ]),
      ]),
      _MuscleRegion(AnatomicalMuscle.biceps, [
        _rrect(17, 58, 26, 78, 4),
        _rrect(74, 58, 83, 78, 4),
      ]),
      _MuscleRegion(AnatomicalMuscle.forearms, [
        _rrect(12, 80, 21, 102, 4),
        _rrect(79, 80, 88, 102, 4),
      ]),
      _MuscleRegion(AnatomicalMuscle.abs, [
        _rrect(41, 66, 59, 98, 5),
      ]),
      _MuscleRegion(AnatomicalMuscle.quads, [
        _rrect(30, 108, 47, 152, 7),
        _rrect(53, 108, 70, 152, 7),
      ]),
      _MuscleRegion(AnatomicalMuscle.calves, [
        _rrect(32, 160, 44, 189, 5),
        _rrect(56, 160, 68, 189, 5),
      ]),
    ];
  }

  return [
    _MuscleRegion(AnatomicalMuscle.traps, [
      _poly(const [
        Offset(43, 36),
        Offset(57, 36),
        Offset(66, 48),
        Offset(50, 57),
        Offset(34, 48),
      ]),
    ]),
    _MuscleRegion(AnatomicalMuscle.shoulders, [
      _rrect(20, 44, 30, 58, 5),
      _rrect(70, 44, 80, 58, 5),
    ]),
    _MuscleRegion(AnatomicalMuscle.lats, [
      _poly(const [
        Offset(31, 52),
        Offset(49, 59),
        Offset(47, 81),
        Offset(34, 78),
        Offset(30, 63),
      ]),
      _poly(const [
        Offset(51, 59),
        Offset(69, 52),
        Offset(70, 63),
        Offset(66, 78),
        Offset(53, 81),
      ]),
    ]),
    _MuscleRegion(AnatomicalMuscle.triceps, [
      _rrect(17, 58, 26, 78, 4),
      _rrect(74, 58, 83, 78, 4),
    ]),
    _MuscleRegion(AnatomicalMuscle.forearms, [
      _rrect(12, 80, 21, 102, 4),
      _rrect(79, 80, 88, 102, 4),
    ]),
    _MuscleRegion(AnatomicalMuscle.lowerBack, [
      _rrect(39, 82, 61, 96, 4),
    ]),
    _MuscleRegion(AnatomicalMuscle.glutes, [
      _rrect(30, 98, 49, 118, 8),
      _rrect(51, 98, 70, 118, 8),
    ]),
    _MuscleRegion(AnatomicalMuscle.hamstrings, [
      _rrect(31, 121, 47, 154, 6),
      _rrect(53, 121, 69, 154, 6),
    ]),
    _MuscleRegion(AnatomicalMuscle.calves, [
      _rrect(32, 160, 44, 189, 5),
      _rrect(56, 160, 68, 189, 5),
    ]),
  ];
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.color,
    required this.label,
    this.borderColor,
  });

  final Color color;
  final Color? borderColor;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
            border: borderColor != null ? Border.all(color: borderColor!) : null,
          ),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.labelSmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _MuscleChip extends StatelessWidget {
  const _MuscleChip({
    required this.entry,
    required this.selected,
    required this.onTap,
  });

  final MuscleHeatmapEntry entry;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final setsLabel = MuscleVolumeHeatmapService.formatSets(entry.effectiveSets);

    return Semantics(
      button: true,
      selected: selected,
      label: '${entry.muscle.label}: $setsLabel séries efetivas',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(
              widthFactor: 1,
              child: Ink(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? colors.primary.withValues(alpha: 0.16)
                      : colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(radius.full),
                  border: Border.all(
                    color: selected ? colors.primary : colors.borderSubtle,
                    width: selected ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        entry.muscle.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.labelSmall?.copyWith(
                          color: selected ? colors.primary : colors.textPrimary,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      setsLabel,
                      style: context.textTheme.labelSmall?.copyWith(
                        color:
                            selected ? colors.primary : colors.textSecondary,
                        fontWeight: FontWeight.w700,
                        fontFeatures: AppTypography.tabularFeatures,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
