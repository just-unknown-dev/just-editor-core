import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Canvas, Paint, Size, Vertices;

import 'package:flutter/foundation.dart' show internal, visibleForTesting;

import 'editor_view.dart';
import 'screen_lines.dart';
import 'screen_projector.dart';

/// Lines of the world that an overlay draws again every frame from the same
/// list: a city's lanes, its walkways.
///
/// While neither they nor the view have changed, the triangles made the
/// frame before are drawn again. While the view moves, those off the screen
/// are left out a group at a time.
///
/// Who draws them may change the list as it likes: it is held against a
/// copy each frame, which takes a small part of the time the lines do.
@internal
final class KeptLines {
  KeptLines._();

  /// The fewest lines worth it.
  static const int fewest = 256;

  /// How many lines are left out or worked out together.
  static const int group = 32;

  static final Expando<KeptLines> _of = Expando('keptLines');

  /// Draws [count] lines of [points] as `ViewportOverlayContext.drawLines`
  /// does; false, having drawn nothing, when they are not worth keeping: a
  /// few, seen for the first time, or different every frame.
  static bool draw(
    Canvas canvas,
    ScreenProjector projector,
    Size size,
    Float32List points,
    int count,
    Paint paint,
  ) {
    if (count < fewest || !projector.hasMatrix) return false;
    final kept = _of[points];
    if (kept == null) {
      _of[points] = KeptLines._();
      return false;
    }
    return kept._draw(canvas, projector, size, points, count, paint);
  }

  Int32List _copy = Int32List(0);
  int _count = -1;

  // Of each group: the middle and the reach of a ball round its lines.
  Float32List _balls = Float32List(0);

  // How many frames running they were different.
  int _changes = 0;

  // As last drawn through each view.
  final Expando<_Shot> _shots = Expando('shots');

  /// How many lines were last put on the screen; 0 when those of the frame
  /// before were drawn again.
  @visibleForTesting
  static int worked = 0;

  bool _draw(
    Canvas canvas,
    ScreenProjector projector,
    Size size,
    Float32List points,
    int count,
    Paint paint,
  ) {
    if (_changes > 3) return false;
    if (!_same(points, count)) {
      _changes++;
      _take(points, count);
    } else {
      _changes = 0;
    }
    final width = math.max(paint.strokeWidth, 1.0);
    final shot = _shots[projector.view] ??= _Shot();
    if (shot.lines != _copy ||
        shot.width != width ||
        shot.size != size ||
        !projector.sameMatrix(shot.matrix)) {
      shot
        ..lines = _copy
        ..width = width
        ..size = size;
      projector.copyMatrix(shot.matrix);
      for (final vertices in shot.triangles) {
        vertices.dispose();
      }
      final n = _work(projector, size, points, width / 2);
      shot.triangles = ScreenLines.trianglesOf(_screen, n, width);
    } else {
      worked = 0;
    }
    ScreenLines.drawTriangles(canvas, shot.triangles, paint.color);
    return true;
  }

  bool _same(Float32List points, int count) {
    if (count != _count) return false;
    final now = Int32List.sublistView(points, 0, count * 6), copy = _copy;
    for (var i = 0; i < copy.length; i++) {
      if (now[i] != copy[i]) return false;
    }
    return true;
  }

  void _take(Float32List points, int count) {
    _count = count;
    _copy = Int32List.fromList(Int32List.sublistView(points, 0, count * 6));
    final groups = (count + group - 1) ~/ group;
    _balls = Float32List(groups * 4);
    for (var g = 0; g < groups; g++) {
      final from = g * group * 6, to = math.min(count * 6, from + group * 6);
      var x0 = double.infinity, y0 = x0, z0 = x0, x1 = -x0, y1 = x1, z1 = x1;
      for (var i = from; i < to; i += 3) {
        final x = points[i], y = points[i + 1], z = points[i + 2];
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
        if (z < z0) z0 = z;
        if (z > z1) z1 = z;
      }
      final dx = x1 - x0, dy = y1 - y0, dz = z1 - z0;
      _balls
        ..[g * 4] = (x0 + x1) / 2
        ..[g * 4 + 1] = (y0 + y1) / 2
        ..[g * 4 + 2] = (z0 + z1) / 2
        // A little over: these are rounded to 32 bits.
        ..[g * 4 + 3] =
            math.sqrt(dx * dx + dy * dy + dz * dz) / 2 * 1.001 + .01;
    }
  }

  /// Puts the lines in view on the screen, into [_screen]: how many.
  int _work(
    ScreenProjector projector,
    Size size,
    Float32List points,
    double half,
  ) {
    if (_screen.length < _count * 4) _screen = Float32List(_count * 4);
    var n = 0;
    worked = 0;
    for (var g = 0; g * 4 < _balls.length; g++) {
      final seen = projector.sizeOnScreen(
        _balls[g * 4],
        _balls[g * 4 + 1],
        _balls[g * 4 + 2],
        _balls[g * 4 + 3],
        size,
      );
      if (seen == 0) continue;
      final from = g * group, to = math.min(_count, from + group);
      worked += to - from;
      n = projector.putLines(points, from, to, size, half, _screen, n);
    }
    return n ~/ 4;
  }

  static Float32List _screen = Float32List(0);
}

/// What was drawn through one view.
final class _Shot {
  Int32List? lines;
  double width = 0;
  Size size = Size.zero;
  final Float64List matrix = Float64List(16);
  List<Vertices> triangles = const [];
}
