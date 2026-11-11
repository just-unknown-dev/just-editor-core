// What an overlay draws with: a point of the world on the screen where the
// view itself would put it, the camera read once for the frame; and many
// lines drawn in one call, those running behind the viewer left out.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_editor_core/just_editor_core.dart';
import 'package:just_game_engine/just_game_engine.dart';

/// A canvas that keeps what drawRawPoints was given.
final class _Points implements ui.Canvas {
  final List<Float32List> calls = [];

  @override
  void drawRawPoints(ui.PointMode mode, Float32List points, Paint paint) =>
      calls.add(Float32List.fromList(points));

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  final scope = EditorScope(world: World()..initialize());
  tearDownAll(scope.dispose);

  final view =
      OrbitFlyEditorView.of(OutputCamera(viewportSize: const Size(800, 600)))
        ..yaw = 0.4
        ..pitch = -0.3
        ..distance = 8
        ..sync();

  ViewportOverlayContext contextOn(ui.Canvas canvas) => ViewportOverlayContext(
    canvas: canvas,
    size: const Size(800, 600),
    view: view,
    scope: scope,
    isShown: (_) => true,
  );

  test('a point lands where the view puts it', () {
    final context = contextOn(_Points());
    for (final p in [
      Vector3(0, 0, 0),
      Vector3(1.5, -2, 3),
      Vector3(-4, 0.5, -1),
    ]) {
      final mine = context.project(p)!;
      final views = view.projectToScreen(p)!;
      expect(mine.dx, closeTo(views.dx, 1e-3));
      expect(mine.dy, closeTo(views.dy, 1e-3));
    }
    // Behind the viewer: left out by both.
    final behind = view.camera;
    final eye = Vector3(behind.position.dx, behind.position.dy, behind.z);
    final back = Vector3(eye.x, eye.y, eye.z) + (eye - view.pivot) * 3;
    expect(view.projectToScreen(back), isNull);
    expect(context.project(back), isNull);
  });

  test('many lines in one call, one behind the viewer left out', () {
    final canvas = _Points();
    final context = contextOn(canvas);
    final camera = view.camera;
    final eye = Vector3(camera.position.dx, camera.position.dy, camera.z);
    final back = eye + (eye - view.pivot) * 3;
    final lines = Float32List.fromList([
      0, 0, 0, 1, 0, 0, //
      0, 0, 0, back.x, back.y, back.z, //
      0, -1, 0, 0, -1, 2,
    ]);
    context.drawLines(lines, 3, Paint());
    expect(canvas.calls, hasLength(1));
    final drawn = canvas.calls.single;
    expect(drawn, hasLength(8), reason: 'two segments of two points');
    final first = view.projectToScreen(Vector3(1, 0, 0))!;
    expect(drawn[2], closeTo(first.dx, 1e-3));
    expect(drawn[3], closeTo(first.dy, 1e-3));
  });
}
