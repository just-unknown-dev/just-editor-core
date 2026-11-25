// Every preview window shares one backdrop: 2-D ones paint
// PreviewLook.backdrop, and 3-D ones clear to the light the renderer's
// tonemap shows as that same colour.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_editor_core/kit.dart';

// just_graphics_engine's tonemap.frag: exposure, ACES (Narkowicz fit),
// then sRGB.
double _aces(double x) =>
    ((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14)).clamp(0.0, 1.0);

double _srgb(double l) =>
    l < 0.0031308 ? l * 12.92 : 1.055 * math.pow(l, 1 / 2.4) - 0.055;

int _shown(double light, double exposure) =>
    (_srgb(_aces(light * exposure)) * 255).round();

List<int> _channels(Color c) => [
  for (final v in [c.r, c.g, c.b]) (v * 255).round(),
];

void main() {
  test('the backdrop is a light black, with no tint', () {
    final [r, g, b] = _channels(PreviewLook.backdrop);
    expect(r, g);
    expect(g, b);
    expect(r, inInclusiveRange(0x14, 0x2A));
  });

  test('a 3-D clear colour shows on screen as the colour asked for', () {
    for (final shown in [
      PreviewLook.backdrop,
      const Color(0xFFD9DDE3),
      const Color(0xFF000000),
      const Color(0xFFFFFFFF),
      const Color(0xFF3B6FA0),
    ]) {
      for (final exposure in [1.0, 0.9, 0.8]) {
        final (r, g, b) = PreviewLook.clearLinear(shown, exposure: exposure);
        expect(
          [_shown(r, exposure), _shown(g, exposure), _shown(b, exposure)],
          _channels(shown),
          reason: '$shown at exposure $exposure',
        );
      }
    }
    expect(
      PreviewLook.sceneClearLinear(exposure: 0.8),
      PreviewLook.clearLinear(PreviewLook.backdrop, exposure: 0.8),
    );
    // No exposure is taken as 1, not a division by zero.
    expect(
      PreviewLook.clearLinear(PreviewLook.backdrop, exposure: 0),
      PreviewLook.clearLinear(PreviewLook.backdrop),
    );
  });

  test('the ink is light over the backdrop, dark over a light one', () {
    expect(PreviewLook.ink(PreviewLook.backdrop), const Color(0xFFFFFFFF));
    expect(PreviewLook.ink(const Color(0xFFD9DDE3)), const Color(0xFF000000));
  });

  test('3-D grid steps are round, a sixth of the model or so', () {
    expect(PreviewGrid3D.stepFor(1.8), 0.5);
    expect(PreviewGrid3D.stepFor(1), 0.25);
    expect(PreviewGrid3D.stepFor(30), 5);
    expect(PreviewGrid3D.stepFor(0), greaterThan(0));
  });

  test('a point ahead projects into the view; one behind does not', () {
    // Clip space as the renderer's: x right, y down; w = 1 ahead, 0 behind.
    final m = Matrix4.identity();
    expect(
      PreviewGrid3D.project(m, const Size(200, 100), 0, 0, 0),
      const Offset(100, 50),
    );
    m.setEntry(3, 3, 0);
    expect(PreviewGrid3D.project(m, const Size(200, 100), 0, 0, 0), isNull);
  });

  test('the 2-D grid and its ground line', () async {
    const size = Size(64, 64);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawRect(Offset.zero & size, Paint()..color = PreviewLook.backdrop);
    PreviewGrid2D.paint(
      canvas,
      Offset.zero & size,
      origin: const Offset(32, 40),
      cell: 8,
      groundY: 40,
    );
    final image = await recorder.endRecording().toImage(64, 64);
    addTearDown(image.dispose);
    final bytes = (await image.toByteData())!.buffer.asUint8List();
    int at(int x, int y) => bytes[(y * 64 + x) * 4];
    final plain = _channels(PreviewLook.backdrop).first;
    expect(at(36, 20), plain, reason: 'inside a cell');
    expect(at(36, 40), greaterThan(at(36, 24)), reason: 'the ground line');
    expect(at(32, 20), greaterThan(at(24, 20)), reason: 'a bright line');
    expect(at(24, 20), greaterThan(plain), reason: 'a faint line');
  });

  testWidgets('the loader spins over its label', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: PreviewLoader(label: 'Reading the model…')),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Reading the model…'), findsOneWidget);
  });
}
