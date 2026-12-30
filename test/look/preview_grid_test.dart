// The ground's grid keeps to its own picture: it reaches past the view, and
// what stands beside the preview (a window's settings) is not drawn over.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_editor_core/kit.dart';
import 'package:just_game_engine/just_game_engine.dart';

void main() {
  test('nothing of the grid is drawn outside its picture', () async {
    const all = Size(300, 200), view = Rect.fromLTWH(100, 50, 100, 100);
    // From 1.5 m up, looking along the ground (+Z ahead, +Y down): the grid
    // passes under the viewer and out of the view on every side.
    final seen = Matrix4.identity()..setPerspectiveYDown(1, 1, 0.1, 100);
    final view3D = Matrix4.translationValues(0, 1.5, 1);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..translate(view.left, view.top);
    final saves = canvas.getSaveCount();
    PreviewGrid3D.paint(
      canvas,
      view.size,
      seen.multiplied(view3D),
      groundY: 0,
      step: 0.5,
    );
    expect(canvas.getSaveCount(), saves);
    final picture = recorder.endRecording();
    addTearDown(picture.dispose);
    final image = await picture.toImage(all.width.toInt(), all.height.toInt());
    addTearDown(image.dispose);
    final pixels = (await image.toByteData())!;
    var inside = 0, outside = 0;
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        if (pixels.getUint8((y * image.width + x) * 4 + 3) == 0) continue;
        view.contains(Offset(x + 0.5, y + 0.5)) ? inside++ : outside++;
      }
    }
    expect(inside, greaterThan(500), reason: 'the grid is drawn');
    expect(outside, 0);
  });
}
