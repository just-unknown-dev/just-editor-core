import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../look/look.dart';
import 'graph_view_controller.dart';

/// A small map of a whole graph: its [nodes] as boxes, and where the
/// [controller]'s view is. Press or drag on it to move the view there.
///
/// The map is scaled to the nodes, not to the view, so they fill it
/// however far out the canvas is zoomed; a view bigger than the graph
/// runs off its edges. With [hideWhenAllVisible] it shows only while some
/// node is off the canvas — when there is somewhere to go.
class GraphMinimap extends StatelessWidget {
  /// A map of [nodes] (graph rectangles) and [controller]'s view, [size]
  /// big; [highlighted] draws those nodes in the accent.
  const GraphMinimap({
    super.key,
    required this.controller,
    required this.nodes,
    this.highlighted = const {},
    this.size = const Size(180, 120),
    this.hideWhenAllVisible = false,
  });

  /// The view it shows and moves.
  final GraphViewController controller;

  /// Each node's rectangle, in graph coordinates.
  final Map<Object, Rect> nodes;

  /// The nodes drawn in the accent: the live state, the selection.
  final Set<Object> highlighted;

  /// How big it is.
  final Size size;

  /// Whether it hides while every node is on the canvas. Off by default.
  final bool hideWhenAllVisible;

  /// What it shows: every node, with a margin — the view alone when there
  /// are none.
  Rect _bounds() {
    Rect? bounds;
    for (final r in nodes.values) {
      bounds = bounds == null ? r : bounds.expandToInclude(r);
    }
    return (bounds ?? controller.visible).inflate(40);
  }

  /// Graph units per map pixel, and where the bounds sit in the map:
  /// centred, keeping their shape.
  ({double scale, Offset origin}) _fit(Rect bounds) {
    final scale = math.min(
      size.width / bounds.width,
      size.height / bounds.height,
    );
    final origin = Offset(
      (size.width - bounds.width * scale) / 2,
      (size.height - bounds.height * scale) / 2,
    );
    return (scale: scale, origin: origin);
  }

  void _moveTo(Offset local) {
    final bounds = _bounds();
    final fit = _fit(bounds);
    final graph = bounds.topLeft + (local - fit.origin) / fit.scale;
    final view = controller.viewport;
    controller.pan = view.center(Offset.zero) - graph * controller.zoom;
  }

  bool _allVisible() {
    final view = controller.visible;
    if (controller.viewport.isEmpty) return true;
    for (final r in nodes.values) {
      if (!view.contains(r.topLeft) || !view.contains(r.bottomRight)) {
        return false;
      }
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      if (hideWhenAllVisible && _allVisible()) return const SizedBox.shrink();
      final bounds = _bounds();
      final fit = _fit(bounds);
      return GestureDetector(
        onTapDown: (d) => _moveTo(d.localPosition),
        onPanUpdate: (d) => _moveTo(d.localPosition),
        child: SizedBox.fromSize(
          size: size,
          child: CustomPaint(
            painter: _MinimapPainter(
              bounds: bounds,
              scale: fit.scale,
              origin: fit.origin,
              view: controller.visible,
              nodes: nodes,
              highlighted: highlighted,
            ),
          ),
        ),
      );
    },
  );
}

final class _MinimapPainter extends CustomPainter {
  _MinimapPainter({
    required this.bounds,
    required this.scale,
    required this.origin,
    required this.view,
    required this.nodes,
    required this.highlighted,
  });

  final Rect bounds;
  final double scale;
  final Offset origin;
  final Rect view;
  final Map<Object, Rect> nodes;
  final Set<Object> highlighted;

  @override
  void paint(Canvas canvas, Size size) {
    final back = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(8),
    );
    canvas.drawRRect(
      back,
      Paint()..color = EditorTheme.surfaceDarkest.withValues(alpha: 0.88),
    );
    if (bounds.isEmpty) return;
    canvas.save();
    canvas.clipRRect(back);
    Rect map(Rect r) => Rect.fromLTWH(
      origin.dx + (r.left - bounds.left) * scale,
      origin.dy + (r.top - bounds.top) * scale,
      r.width * scale,
      r.height * scale,
    );
    for (final MapEntry(key: id, value: r) in nodes.entries) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(map(r), const Radius.circular(2)),
        Paint()
          ..color = highlighted.contains(id)
              ? EditorTheme.accent
              : EditorTheme.textMuted.withValues(alpha: 0.75),
      );
    }
    final seen = map(view);
    canvas.drawRect(
      seen,
      Paint()..color = EditorTheme.textPrimary.withValues(alpha: 0.06),
    );
    canvas.drawRect(
      seen,
      Paint()
        ..color = EditorTheme.textPrimary.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    canvas.restore();
    canvas.drawRRect(
      back,
      Paint()
        ..color = EditorTheme.textPrimary.withValues(alpha: 0.12)
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_MinimapPainter old) => true;
}
