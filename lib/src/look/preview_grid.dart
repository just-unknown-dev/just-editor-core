import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:flutter/rendering.dart';

import 'preview_look.dart';

/// The ground under a 3-D preview's model, drawn over the view as Rig
/// Studio draws it: a line every [step], every fourth brighter, the X axis
/// red and the Z axis blue where they cross it.
abstract final class PreviewGrid3D {
  /// Cells each way from the grid's middle, and every how many a line is
  /// brighter.
  static const int cells = 16, majorEvery = 4;

  /// A round grid spacing for a model [size] metres across: a sixth of it,
  /// rounded up to 1, 2.5 or 5 of a power of ten.
  static double stepFor(double size) {
    final want = math.max(size / 6, 1e-3);
    final unit = math.pow(10, (math.log(want) / math.ln10).floor()).toDouble();
    for (final f in const [1.0, 2.5, 5.0]) {
      if (unit * f >= want) return unit * f;
    }
    return unit * 10;
  }

  /// [x], [y], [z] (engine axes) on a view of [size] through [m]
  /// (projection · view; clip y points down); null behind the eye.
  static Offset? project(Matrix4 m, Size size, double x, double y, double z) {
    final s = m.storage;
    final cx = s[0] * x + s[4] * y + s[8] * z + s[12];
    final cy = s[1] * x + s[5] * y + s[9] * z + s[13];
    final w = s[3] * x + s[7] * y + s[11] * z + s[15];
    if (w <= 1e-6) return null;
    return Offset(
      (cx / w + 1) / 2 * size.width,
      (cy / w + 1) / 2 * size.height,
    );
  }

  /// Paints the ground at height [groundY] (the engine's +Y is down: a
  /// model's box's lowest point is its `max.y`), [step] metres a cell,
  /// centred on a bright line near [centreX], [centreZ], onto a view of
  /// [size] that [projectionView] (projection · view) draws, and nowhere
  /// outside it. Its lines are light over a dark [background], dark over a
  /// light one.
  static void paint(
    Canvas canvas,
    Size size,
    Matrix4 projectionView, {
    required double groundY,
    required double step,
    double centreX = 0,
    double centreZ = 0,
    Color background = PreviewLook.backdrop,
  }) {
    if (step <= 0 || size.isEmpty) return;
    final block = step * majorEvery;
    // Centred under the model, on a bright line, so the lines stay put.
    final cx = (centreX / block).roundToDouble() * block;
    final cz = (centreZ / block).roundToDouble() * block;
    final half = cells * step;
    final ink = PreviewLook.ink(background);
    final minor = <double>[], major = <double>[];
    final xAxis = <double>[], zAxis = <double>[];
    void line(double x0, double z0, double x1, double z1, List<double> into) {
      // In pieces, so a line reaching behind the viewer keeps its front.
      const pieces = 8;
      Offset? last;
      for (var k = 0; k <= pieces; k++) {
        final t = k / pieces;
        final p = project(
          projectionView,
          size,
          x0 + (x1 - x0) * t,
          groundY,
          z0 + (z1 - z0) * t,
        );
        if (p != null && last != null) {
          into.addAll([last.dx, last.dy, p.dx, p.dy]);
        }
        last = p;
      }
    }

    final firstX = (cx / step).round(), firstZ = (cz / step).round();
    for (var i = -cells; i <= cells; i++) {
      final x = cx + i * step, z = cz + i * step;
      line(
        x,
        cz - half,
        x,
        cz + half,
        x.abs() < step / 100
            ? zAxis
            : ((firstX + i) % majorEvery == 0 ? major : minor),
      );
      line(
        cx - half,
        z,
        cx + half,
        z,
        z.abs() < step / 100
            ? xAxis
            : ((firstZ + i) % majorEvery == 0 ? major : minor),
      );
    }
    void draw(List<double> points, Color color, double width) {
      if (points.isEmpty) return;
      canvas.drawRawPoints(
        PointMode.lines,
        Float32List.fromList(points),
        Paint()
          ..color = color
          ..strokeWidth = width,
      );
    }

    // The ground reaches past the view, and a painter's canvas past its
    // widget: unclipped, its lines went on over what stands beside it.
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    draw(minor, ink.withValues(alpha: 0.07), 1);
    draw(major, ink.withValues(alpha: 0.16), 1);
    draw(xAxis, const Color(0xFFE06A60).withValues(alpha: 0.75), 1.5);
    draw(zAxis, const Color(0xFF5B8FE0).withValues(alpha: 0.75), 1.5);
    canvas.restore();
  }
}

/// The background of a 2-D preview: a grid, every fourth line brighter,
/// and the ground line its sprite or skeleton stands on.
abstract final class PreviewGrid2D {
  /// Every how many cells a line is brighter.
  static const int majorEvery = 4;

  /// The closest lines are drawn; a cell any smaller is grown four times
  /// over until it is not.
  static const double minCell = 6;

  /// Paints over [area] a grid of [cell] logical pixels through [origin]
  /// (a bright line crosses there), and the ground line across the whole
  /// width at [groundY] when given. Its lines are light over a dark
  /// [background], dark over a light one.
  static void paint(
    Canvas canvas,
    Rect area, {
    required Offset origin,
    required double cell,
    double? groundY,
    Color background = PreviewLook.backdrop,
  }) {
    if (!(cell > 0) || area.isEmpty) return;
    var step = cell;
    while (step < minCell) {
      step *= majorEvery;
    }
    // Lines a whole number of cells from the origin, so they stay put as
    // the area grows.
    final ink = PreviewLook.ink(background);
    final minor = <double>[], major = <double>[];
    final firstX = ((area.left - origin.dx) / step).ceil();
    final lastX = ((area.right - origin.dx) / step).floor();
    for (var i = firstX; i <= lastX; i++) {
      final x = origin.dx + i * step;
      (i % majorEvery == 0 ? major : minor).addAll([
        x,
        area.top,
        x,
        area.bottom,
      ]);
    }
    final firstY = ((area.top - origin.dy) / step).ceil();
    final lastY = ((area.bottom - origin.dy) / step).floor();
    for (var i = firstY; i <= lastY; i++) {
      final y = origin.dy + i * step;
      (i % majorEvery == 0 ? major : minor).addAll([
        area.left,
        y,
        area.right,
        y,
      ]);
    }
    void draw(List<double> points, Color color, double width) {
      if (points.isEmpty) return;
      canvas.drawRawPoints(
        PointMode.lines,
        Float32List.fromList(points),
        Paint()
          ..color = color
          ..strokeWidth = width,
      );
    }

    draw(minor, ink.withValues(alpha: 0.05), 1);
    draw(major, ink.withValues(alpha: 0.12), 1);
    if (groundY != null && groundY >= area.top && groundY <= area.bottom) {
      draw(
        [area.left, groundY, area.right, groundY],
        ink.withValues(alpha: 0.4),
        1.5,
      );
    }
  }
}
