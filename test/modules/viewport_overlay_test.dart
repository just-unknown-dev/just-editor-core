// What an overlay draws with: a point of the world on the screen where the
// view itself would put it, the camera read once for the frame; and many
// lines drawn in few calls, those running behind the viewer left out.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_editor_core/just_editor_core.dart';
import 'package:just_game_engine/just_game_engine.dart';

/// A canvas that counts the triangles' draw calls, and draws them.
final class _Counting implements ui.Canvas {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  late final ui.Canvas canvas = ui.Canvas(recorder);
  int calls = 0;

  @override
  void drawVertices(ui.Vertices vertices, BlendMode mode, Paint paint) {
    calls++;
    canvas.drawVertices(vertices, mode, paint);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      fail('not triangles: ${invocation.memberName}');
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
    final context = contextOn(_Counting());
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

  test('many lines in one call, one behind the viewer left out', () async {
    final canvas = _Counting();
    final context = contextOn(canvas);
    final camera = view.camera;
    final eye = Vector3(camera.position.dx, camera.position.dy, camera.z);
    final back = eye + (eye - view.pivot) * 3;
    final lines = Float32List.fromList([
      0, 0, 0, 1, 0, 0, //
      0, 0, 0, back.x, back.y, back.z, //
      0, -1, 0, 0, -1, 2,
    ]);
    context.drawLines(
      lines,
      3,
      Paint()
        ..color = const Color(0xFFFF0000)
        ..strokeWidth = 3,
    );
    expect(canvas.calls, 1);
    final picture = canvas.recorder.endRecording();
    addTearDown(picture.dispose);
    final image = await picture.toImage(800, 600);
    addTearDown(image.dispose);
    final pixels = (await image.toByteData())!;
    Color at(Offset p) {
      final i = (p.dy.floor() * 800 + p.dx.floor()) * 4;
      return Color.fromARGB(
        pixels.getUint8(i + 3),
        pixels.getUint8(i),
        pixels.getUint8(i + 1),
        pixels.getUint8(i + 2),
      );
    }

    var length = 0.0;
    for (final (from, to) in [
      (Vector3(0, 0, 0), Vector3(1, 0, 0)),
      (Vector3(0, -1, 0), Vector3(0, -1, 2)),
    ]) {
      final a = view.projectToScreen(from)!, b = view.projectToScreen(to)!;
      length += (b - a).distance;
      for (final along in [0.1, 0.5, 0.9]) {
        expect(at(Offset.lerp(a, b, along)!), const Color(0xFFFF0000));
      }
    }
    // Those two and nothing else: as long as they are, and 3 wide.
    var covered = 0.0;
    for (var i = 3; i < pixels.lengthInBytes; i += 4) {
      covered += pixels.getUint8(i) / 255;
    }
    expect(covered, closeTo(length * 3, length * 0.15));
  });

  test(
    'a city of lines takes a few calls, none for what is off the screen',
    () {
      final canvas = _Counting();
      final context = contextOn(canvas);
      Float32List many(int count, double x) => Float32List.fromList([
        for (var i = 0; i < count; i++) ...[x, 0, 0, x + 1, 0, 0],
      ]);
      context.drawLines(many(16383, 0), 16383, Paint());
      expect(canvas.calls, 1);
      context.drawLines(many(40000, 0), 40000, Paint());
      expect(canvas.calls, 4);
      context.drawLines(many(100, 500), 100, Paint());
      expect(canvas.calls, 4);
    },
  );
}
