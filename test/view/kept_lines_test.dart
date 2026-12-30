// The lines an overlay draws again every frame from the same list look as
// they did when they were worked out each time, whatever moves or changes,
// and are worked out only when something did.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_editor_core/just_editor_core.dart';
import 'package:just_editor_core/src/view/kept_lines.dart';
import 'package:just_game_engine/just_game_engine.dart';

void main() {
  const size = Size(400, 300);
  final scope = EditorScope(world: World()..initialize());
  tearDownAll(scope.dispose);

  OrbitFlyEditorView viewOf({double yaw = 0.4, double distance = 30}) =>
      OrbitFlyEditorView.of(OutputCamera(viewportSize: size))
        ..viewportSize = size
        ..yaw = yaw
        ..pitch = -0.3
        ..distance = distance
        ..sync();

  /// 40 paths of 50 lines each, wandering over 400 m: some in view, some
  /// off it, some behind.
  Float32List city() {
    final random = math.Random(7);
    final out = <double>[];
    for (var path = 0; path < 40; path++) {
      var x = random.nextDouble() * 400 - 200,
          z = random.nextDouble() * 400 - 200;
      var way = random.nextDouble() * math.pi * 2;
      for (var i = 0; i < 50; i++) {
        way += random.nextDouble() * 0.4 - 0.2;
        final nx = x + math.cos(way) * 3, nz = z + math.sin(way) * 3;
        out.addAll([x, 0, z, nx, 0, nz]);
        x = nx;
        z = nz;
      }
    }
    return Float32List.fromList(out);
  }

  Future<Uint8List> drawn(
    EditorView view,
    Float32List lines, {
    double width = 2,
    Color color = const Color(0xFFFF0000),
  }) async {
    final recorder = ui.PictureRecorder();
    ViewportOverlayContext(
      canvas: ui.Canvas(recorder),
      size: size,
      view: view,
      scope: scope,
      isShown: (_) => true,
    ).drawLines(
      lines,
      lines.length ~/ 6,
      Paint()
        ..color = color
        ..strokeWidth = width,
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(400, 300);
    picture.dispose();
    final bytes = (await image.toByteData())!.buffer.asUint8List();
    image.dispose();
    return bytes;
  }

  /// [lines] drawn from a list never seen before, which nothing is kept of.
  Future<Uint8List> fresh(
    EditorView view,
    Float32List lines, {
    double width = 2,
    Color color = const Color(0xFFFF0000),
  }) => drawn(view, Float32List.fromList(lines), width: width, color: color);

  test('they look the same, and are worked out once while all stands '
      'still', () async {
    final view = viewOf(), lines = city();
    final expected = await fresh(view, lines);
    expect(expected.any((b) => b != 0), isTrue);
    await drawn(view, lines);
    expect(await drawn(view, lines), expected);
    expect(
      KeptLines.worked,
      inExclusiveRange(0, 1500),
      reason: 'not those off the view',
    );
    expect(await drawn(view, lines), expected);
    expect(KeptLines.worked, 0, reason: 'drawn again as they were');
    // In another colour they are the same lines.
    const blue = Color(0xFF0000FF);
    expect(
      await drawn(view, lines, color: blue),
      await fresh(view, lines, color: blue),
    );
    expect(KeptLines.worked, 0);
  });

  test('a view that moves, another view, another width', () async {
    final view = viewOf(), lines = city();
    await drawn(view, lines);
    for (var i = 0; i < 12; i++) {
      view
        ..yaw += 0.55
        ..distance = 10.0 + i * 25
        ..sync();
      expect(
        await drawn(view, lines),
        await fresh(view, lines),
        reason: 'step $i',
      );
    }
    final other = viewOf(yaw: 2);
    expect(await drawn(other, lines), await fresh(other, lines));
    await drawn(view, lines);
    expect(KeptLines.worked, 0, reason: 'each view has its own');
    expect(
      await drawn(view, lines, width: 5),
      await fresh(view, lines, width: 5),
    );
  });

  test('a list that is changed is drawn as it is now', () async {
    final view = viewOf(), lines = city();
    await drawn(view, lines);
    await drawn(view, lines);
    for (var i = 0; i < 8; i++) {
      // More often than it is worth keeping.
      for (var k = 0; k < 300; k += 3) {
        lines[k] = (k % 40) - 20.0 + i;
      }
      expect(
        await drawn(view, lines),
        await fresh(view, lines),
        reason: 'change $i',
      );
    }
  });
}
