import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Size;

import 'package:just_game_engine/just_game_engine.dart' as jge;

import 'editor_view.dart';
import 'orbit_fly_editor_view.dart';

/// Puts points of the world on the screen through [view], as
/// [EditorView.projectToScreen] does, with the view's camera read once.
///
/// A view finds its camera through the editor each time it is asked, which
/// for a grid or a level's collider outlines, thousands of points a frame,
/// cost more than the drawing. Make one for a frame, or a paint: it does
/// not follow the camera after it is made.
final class ScreenProjector {
  /// A projector for [view] as it is now.
  ScreenProjector(this.view) : isPlanar = view.isPlanar {
    if (isPlanar) return;
    final camera = switch (view) {
      final OrbitFlyEditorView v => v.camera,
      final GameCameraEditorView v => v.camera,
      _ => null,
    };
    if (camera == null) return;
    // As each view's own projection: the orbit view always keeps to depth
    // 0..1; a game camera's view does when the camera is in space.
    _clipDepth = view is OrbitFlyEditorView || !camera.isPlanar;
    camera.canvasMatrixInto(_matrix);
    _known = true;
  }

  /// The view.
  final EditorView view;

  /// Whether the view is flat, where a point's z is ignored.
  final bool isPlanar;

  final jge.Matrix4 _matrix = jge.Matrix4.zero();
  bool _known = false;
  bool _clipDepth = true;
  final Float32List _one = Float32List(2);

  /// Where [point] is on the screen, or null when the view leaves it out
  /// (behind the viewer, past the far plane). In a flat view its z is
  /// ignored.
  Offset? project(jge.Vector3 point) {
    if (isPlanar) return view.worldToScreen(Offset(point.x, point.y));
    if (!_known) return view.projectToScreen(point);
    return put(point.x, point.y, point.z, _one, 0)
        ? Offset(_one[0], _one[1])
        : null;
  }

  /// Puts (x, y, z) on the screen into [out] at [at] and [at] + 1; false,
  /// writing nothing, when [project] would leave it out.
  bool put(double x, double y, double z, Float32List out, int at) {
    if (isPlanar || !_known) {
      final p = project(jge.Vector3(x, y, z));
      if (p == null) return false;
      out[at] = p.dx;
      out[at + 1] = p.dy;
      return true;
    }
    final m = _matrix.storage;
    var rx = m[0] * x + m[4] * y + m[8] * z + m[12];
    var ry = m[1] * x + m[5] * y + m[9] * z + m[13];
    var rz = m[2] * x + m[6] * y + m[10] * z + m[14];
    final rw = m[3] * x + m[7] * y + m[11] * z + m[15];
    // As `transformPointInto`, which the camera's own projection uses.
    if (rw != 1.0 && rw != 0.0) {
      final inv = 1.0 / rw;
      rx *= inv;
      ry *= inv;
      rz *= inv;
    }
    if (_clipDepth && (rz < 0 || rz > 1)) return false;
    out[at] = rx;
    out[at + 1] = ry;
    return true;
  }

  /// Puts the lines [from] to [to] of [points] (x, y, z of one end and then
  /// the other) that are in a view of [size] on the screen, x and y of each
  /// end, into [out] from [at] on; where the next would go. One with an end
  /// [put] leaves out is left out, and one off the screen by more than
  /// [half] its width.
  int putLines(
    Float32List points,
    int from,
    int to,
    Size size,
    double half,
    Float32List out,
    int at,
  ) {
    final right = size.width + half, bottom = size.height + half;
    var n = at;
    // One that starts where the last ended, as in a path, is half done.
    var ended = false;
    for (var i = from; i < to; i++) {
      final o = i * 6;
      if (ended &&
          points[o] == points[o - 3] &&
          points[o + 1] == points[o - 2] &&
          points[o + 2] == points[o - 1]) {
        out[n] = _end[0];
        out[n + 1] = _end[1];
      } else if (!put(points[o], points[o + 1], points[o + 2], out, n)) {
        ended = false;
        continue;
      }
      ended = put(points[o + 3], points[o + 4], points[o + 5], out, n + 2);
      if (!ended) continue;
      final ax = out[n], ay = out[n + 1], bx = out[n + 2], by = out[n + 3];
      _end[0] = bx;
      _end[1] = by;
      if (ax < -half && bx < -half ||
          ay < -half && by < -half ||
          ax > right && bx > right ||
          ay > bottom && by > bottom) {
        continue;
      }
      n += 4;
    }
    return n;
  }

  final Float32List _end = Float32List(2);

  /// Whether the view is one in space whose camera is known: what
  /// [sameMatrix] and [copyMatrix] are about.
  bool get hasMatrix => !isPlanar && _known;

  /// Whether the camera stands as it did when [copyMatrix] wrote [matrix].
  bool sameMatrix(Float64List matrix) {
    final m = _matrix.storage;
    for (var i = 0; i < 16; i++) {
      if (m[i] != matrix[i]) return false;
    }
    return true;
  }

  /// Writes the camera's matrix into [matrix], 16 numbers.
  void copyMatrix(Float64List matrix) => matrix.setAll(0, _matrix.storage);

  /// How far a ball at (x, y, z) of [radius] reaches from its middle on a
  /// screen of [size], in pixels: 0 when no part of it is in view, infinity
  /// when the viewer stands in it. For an overlay with thousands of things
  /// to draw, to leave out those off the screen and those too small to make
  /// out before it works out their lines.
  ///
  /// Infinity too in a flat view, and in one whose camera is not known:
  /// nothing is left out there.
  double sizeOnScreen(double x, double y, double z, double radius, Size size) {
    if (isPlanar || !_known) return double.infinity;
    if (size != _planesFor) _makePlanes(size);
    final p = _planes;
    for (var i = 0; i < p.length; i += 4) {
      if (p[i] * x + p[i + 1] * y + p[i + 2] * z + p[i + 3] < -radius) return 0;
    }
    final m = _matrix.storage;
    final w = m[3] * x + m[7] * y + m[11] * z + m[15];
    final reach = radius * _ahead;
    return w <= reach ? double.infinity : radius * _focal / w;
  }

  // The view's sides, each as a plane's normal and distance with the inside
  // in front of it, and what [sizeOnScreen] takes from the matrix: how fast
  // w grows straight ahead, and the pixels a metre has at w = 1.
  final Float64List _planes = Float64List(6 * 4);
  Size? _planesFor;
  double _ahead = 0, _focal = 0;

  void _makePlanes(Size size) {
    final m = _matrix.storage;
    double at(int row, int column) => m[row + column * 4];
    void plane(int i, double Function(int column) of) {
      final a = of(0), b = of(1), c = of(2), d = of(3);
      final length = math.sqrt(a * a + b * b + c * c);
      // A side at no angle to anything (a flat depth): never in the way.
      final by = length > 0 ? 1 / length : 0.0;
      _planes
        ..[i * 4] = a * by
        ..[i * 4 + 1] = b * by
        ..[i * 4 + 2] = c * by
        ..[i * 4 + 3] = d * by;
    }

    plane(0, (k) => at(0, k));
    plane(1, (k) => size.width * at(3, k) - at(0, k));
    plane(2, (k) => at(1, k));
    plane(3, (k) => size.height * at(3, k) - at(1, k));
    // The depth: from 0 where the projection says so, else from the eye.
    plane(4, (k) => _clipDepth ? at(2, k) : at(3, k));
    plane(5, (k) => _clipDepth ? at(3, k) - at(2, k) : 0);
    double long(double Function(int column) of) =>
        math.sqrt(of(0) * of(0) + of(1) * of(1) + of(2) * of(2));
    _ahead = long((k) => at(3, k));
    _focal = long((k) => at(1, k) - size.height / 2 * at(3, k));
    _planesFor = size;
  }
}
