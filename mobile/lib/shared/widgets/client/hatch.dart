import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mobile/app/theme/client/client_theme.dart';

/// Diagonal hatching, rising to the right, over an optional [fill] and under
/// an optional [outline]. Marks what applies one week only and time off in
/// the trainer's availability week and its legend.
class HatchPainter extends CustomPainter {
  const HatchPainter({
    required this.color,
    required this.stroke,
    required this.gap,
    this.fill,
    this.outline,
    this.outlineWidth = 0,
  });

  /// Hatching with the stroke and gap of the theme config.
  factory HatchPainter.of(
    ClientTheme ct, {
    required Color color,
    Color? fill,
    Color? outline,
  }) => HatchPainter(
    color: color,
    stroke: ct.availability.hatchStroke,
    gap: ct.availability.hatchGap,
    fill: fill,
    outline: outline,
    outlineWidth: outline == null ? 0 : ct.availability.barOutline,
  );

  /// Colour of the hatch lines.
  final Color color;

  /// Width of a hatch line and the gap between two of them.
  final double stroke;
  final double gap;

  final Color? fill;
  final Color? outline;
  final double outlineWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    if (fill case final fill?) {
      canvas.drawRect(area, Paint()..color = fill);
    }
    canvas.save();
    canvas.clipRect(area);
    final line = Paint()
      ..color = color
      ..strokeWidth = stroke;
    final step = math.max(1.0, stroke + gap);
    // Each line runs from the bottom edge up to the right at 45°.
    for (var x = -size.height; x < size.width; x += step) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), line);
    }
    canvas.restore();
    if (outline case final outline? when outlineWidth > 0) {
      canvas.drawRect(
        area.deflate(outlineWidth / 2),
        Paint()
          ..color = outline
          ..style = PaintingStyle.stroke
          ..strokeWidth = outlineWidth,
      );
    }
  }

  @override
  bool shouldRepaint(HatchPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.stroke != stroke ||
      oldDelegate.gap != gap ||
      oldDelegate.fill != fill ||
      oldDelegate.outline != outline ||
      oldDelegate.outlineWidth != outlineWidth;
}
