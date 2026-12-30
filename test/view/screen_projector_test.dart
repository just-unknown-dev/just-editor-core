// What an overlay asks before it draws one of thousands of things: is any
// of it on the screen, and is it large enough to make out.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_editor_core/host.dart';
import 'package:just_game_engine/just_game_engine.dart';

void main() {
  const size = Size(800, 600);

  OrbitFlyEditorView view({bool orthographic = false}) =>
      OrbitFlyEditorView.of(OutputCamera())
        ..pivot.setZero()
        ..distance = 10
        ..yaw = 0.4
        ..pitch = 0.3
        ..orthographic = orthographic
        ..viewportSize = size
        ..sync();

  double reach(ScreenProjector p, Vector3 at, double radius) =>
      p.sizeOnScreen(at.x, at.y, at.z, radius, size);

  for (final orthographic in [false, true]) {
    test('a ball is as large as it is drawn (orthographic: $orthographic)', () {
      final v = view(orthographic: orthographic);
      final p = ScreenProjector(v);
      final middle = p.project(Vector3.zero())!;
      final side = p.project(v.right * 0.5)!;
      expect(
        reach(p, Vector3.zero(), 0.5),
        closeTo((side - middle).distance, 0.01),
      );
      expect(
        reach(p, v.forward * 40, 0.5),
        orthographic
            ? closeTo(reach(p, Vector3.zero(), 0.5), 0.01)
            : closeTo(reach(p, Vector3.zero(), 0.5) / 5, 0.01),
      );
    });

    test('no point on the screen is ever left out '
        '(orthographic: $orthographic)', () {
      final p = ScreenProjector(view(orthographic: orthographic));
      final random = math.Random(4);
      var on = 0, off = 0;
      for (var i = 0; i < 4000; i++) {
        final at = Vector3(
          random.nextDouble() * 60 - 30,
          random.nextDouble() * 60 - 30,
          random.nextDouble() * 60 - 30,
        );
        final shown = p.project(at);
        final inView = shown != null && (Offset.zero & size).contains(shown);
        final seen = reach(p, at, 1e-6) > 0;
        inView ? on++ : off++;
        expect(seen, inView, reason: '$at is at $shown');
      }
      expect(on, greaterThan(50));
      expect(off, greaterThan(50));
    });
  }

  test('a ball partly in view counts, one behind the viewer does not', () {
    final v = view();
    final p = ScreenProjector(v);
    // Its middle well off to the side, its edge in the picture.
    final aside = v.right * 12.0;
    expect(p.project(aside)!.dx, greaterThan(size.width));
    expect(reach(p, aside, 0.5), 0);
    expect(reach(p, aside, 8), greaterThan(0));
    expect(reach(p, v.eye - v.forward * 5, 1), 0);
    expect(reach(p, v.eye, 1), double.infinity);
  });

  test('another size of screen is another view', () {
    final p = ScreenProjector(view());
    final at = Vector3.zero();
    expect(p.sizeOnScreen(at.x, at.y, at.z, 0.1, size), greaterThan(0));
    expect(
      p.sizeOnScreen(at.x, at.y, at.z, 0.1, const Size(100, 100)),
      0,
      reason: 'the middle of an 800 x 600 view is past a 100 x 100 corner',
    );
  });
}
