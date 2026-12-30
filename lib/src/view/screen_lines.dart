import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show BlendMode, Canvas, Color, Paint, VertexMode, Vertices;

/// Draws thousands of straight lines on the screen as triangles, up to
/// 16,383 of them a draw call.
///
/// Flutter's renderer makes a draw call of every line it is given, however
/// they are given: a city's collider outlines took it a quarter of a second
/// a frame.
abstract final class ScreenLines {
  /// Draws [count] lines, x and y of one end and then the other in [lines],
  /// as wide and in the colour [paint] says, at least a pixel wide. With
  /// [colors] each end has its own (as `Color.toARGB32`), two a line: a line
  /// that fades out.
  static void draw(
    Canvas canvas,
    Float32List lines,
    int count,
    Paint paint, {
    Int32List? colors,
  }) {
    final made = trianglesOf(lines, count, paint.strokeWidth, colors: colors);
    drawTriangles(canvas, made, paint.color, ownColors: colors != null);
    for (final vertices in made) {
      vertices.dispose();
    }
  }

  /// The triangles [draw] draws, for lines that are drawn again the next
  /// frame; whoever asks disposes them.
  static List<Vertices> trianglesOf(
    Float32List lines,
    int count,
    double width, {
    Int32List? colors,
  }) {
    final half = math.max(width, 1.0) / 2;
    return [
      for (var from = 0; from < count; from += _most)
        _quadsOf(lines, from, math.min(count, from + _most), half, colors),
    ];
  }

  /// Draws what [trianglesOf] made, in [color], or with [ownColors] in the
  /// colours it was given.
  static void drawTriangles(
    Canvas canvas,
    List<Vertices> triangles,
    Color color, {
    bool ownColors = false,
  }) {
    _fill.color = color;
    for (final vertices in triangles) {
      // The ends' own colours where they have them ([BlendMode.dst]), else
      // the paint's.
      canvas.drawVertices(
        vertices,
        ownColors ? BlendMode.dst : BlendMode.srcOver,
        _fill,
      );
    }
  }

  static Vertices _quadsOf(
    Float32List lines,
    int from,
    int to,
    double half,
    Int32List? colors,
  ) {
    final corners = Float32List((to - from) * 8);
    final ends = colors == null ? null : Int32List((to - from) * 4);
    var o = 0;
    for (var i = from; i < to; i++) {
      final ax = lines[i * 4], ay = lines[i * 4 + 1];
      final bx = lines[i * 4 + 2], by = lines[i * 4 + 3];
      final dx = bx - ax, dy = by - ay;
      final length = math.sqrt(dx * dx + dy * dy);
      final wide = length > 0 ? half / length : 0.0;
      final nx = -dy * wide, ny = dx * wide;
      corners
        ..[o] = ax + nx
        ..[o + 1] = ay + ny
        ..[o + 2] = ax - nx
        ..[o + 3] = ay - ny
        ..[o + 4] = bx + nx
        ..[o + 5] = by + ny
        ..[o + 6] = bx - nx
        ..[o + 7] = by - ny;
      if (ends != null) {
        final c = (i - from) * 4;
        ends
          ..[c] = colors![i * 2]
          ..[c + 1] = colors[i * 2]
          ..[c + 2] = colors[i * 2 + 1]
          ..[c + 3] = colors[i * 2 + 1];
      }
      o += 8;
    }
    return Vertices.raw(
      VertexMode.triangles,
      corners,
      colors: ends,
      indices: Uint16List.sublistView(_quads, 0, (to - from) * 6),
    );
  }

  /// As many lines as 16-bit indices reach, four corners each, and those
  /// indices.
  static const int _most = 0xFFFF ~/ 4;
  static final Uint16List _quads = () {
    final out = Uint16List(_most * 6);
    for (var i = 0; i < _most; i++) {
      out.setAll(i * 6, [
        for (final corner in const [0, 1, 2, 2, 1, 3]) i * 4 + corner,
      ]);
    }
    return out;
  }();

  static final Paint _fill = Paint();
}
