import 'dart:typed_data';
import 'dart:ui' show Offset;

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
}
