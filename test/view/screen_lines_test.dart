// Lines drawn as triangles: as wide and in the colour the paint says, or
// each end in its own, for one that fades out.
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_editor_core/just_editor_core.dart';

void main() {
  /// The pixels of 40 x 40 with [lines] drawn on black.
  Future<Color Function(int x, int y)> drawn(
    List<double> lines, {
    double width = 4,
    List<int>? colors,
  }) async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawColor(const Color(0xFF000000), BlendMode.src);
    ScreenLines.draw(
      canvas,
      Float32List.fromList(lines),
      lines.length ~/ 4,
      Paint()
        ..color = const Color(0xFF00FF00)
        ..strokeWidth = width,
      colors: colors == null ? null : Int32List.fromList(colors),
    );
    final image = await recorder.endRecording().toImage(40, 40);
    final bytes = (await image.toByteData())!;
    image.dispose();
    return (x, y) {
      final i = (y * 40 + x) * 4;
      return Color.fromARGB(
        bytes.getUint8(i + 3),
        bytes.getUint8(i),
        bytes.getUint8(i + 1),
        bytes.getUint8(i + 2),
      );
    };
  }

  test("in the paint's colour and width", () async {
    final at = await drawn([4, 10, 36, 10, 20, 20, 20, 36]);
    const green = Color(0xFF00FF00), black = Color(0xFF000000);
    expect([at(6, 9), at(34, 10), at(19, 30), at(20, 22)], everyElement(green));
    expect([at(6, 14), at(6, 6), at(25, 30), at(2, 10)], everyElement(black));
  });

  test("each end in its own colour, whatever the paint's", () async {
    final at = await drawn([0, 10, 40, 10], colors: [0xFFFF0000, 0x00FF0000]);
    expect(at(1, 10).r, greaterThan(0.9));
    expect(at(20, 10).r, closeTo(0.5, 0.05));
    expect(at(38, 10).r, lessThan(0.1), reason: 'faded out');
    expect(at(20, 10).g, 0);
  });
}
