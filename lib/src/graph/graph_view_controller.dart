import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Where a [GraphCanvas] looks: its pan and zoom, and the mapping between
/// the graph's coordinates and the canvas's. Listen to it to follow the
/// view (a minimap does).
class GraphViewController extends ChangeNotifier {
  /// A view of the graph's origin at the canvas's top left, at [zoom].
  GraphViewController({Offset pan = Offset.zero, double zoom = 1})
    : _pan = pan,
      _zoom = zoom.clamp(minZoom, maxZoom);

  /// The furthest out it zooms.
  static const double minZoom = 0.15;

  /// The furthest in it zooms.
  static const double maxZoom = 3;

  Offset _pan;
  double _zoom;

  /// Where the graph's origin is on the canvas, in canvas pixels.
  Offset get pan => _pan;
  set pan(Offset value) {
    if (value == _pan) return;
    _pan = value;
    notifyListeners();
  }

  /// Canvas pixels per graph unit.
  double get zoom => _zoom;
  set zoom(double value) => zoomAt(Offset.zero, value / _zoom);

  /// The canvas's size, as it was last laid out; empty before.
  Size viewport = Size.zero;

  /// [canvas], a point on the canvas, in graph coordinates.
  Offset toGraph(Offset canvas) => (canvas - _pan) / _zoom;

  /// [graph], a point of the graph, on the canvas.
  Offset toCanvas(Offset graph) => graph * _zoom + _pan;

  /// [graph], a rectangle of the graph, on the canvas.
  Rect rectToCanvas(Rect graph) =>
      Rect.fromPoints(toCanvas(graph.topLeft), toCanvas(graph.bottomRight));

  /// What of the graph the canvas shows, in graph coordinates.
  Rect get visible => Rect.fromPoints(
    toGraph(Offset.zero),
    toGraph(viewport.bottomRight(Offset.zero)),
  );

  /// Moves the view by [delta] canvas pixels.
  void panBy(Offset delta) => pan = _pan + delta;

  /// Zooms by [factor] keeping [focal], a canvas point, over the same
  /// graph point.
  void zoomAt(Offset focal, double factor) {
    final next = (_zoom * factor).clamp(minZoom, maxZoom);
    if (next == _zoom) return;
    final graph = toGraph(focal);
    _zoom = next;
    _pan = focal - graph * _zoom;
    notifyListeners();
  }

  /// Fits [graph], a rectangle of the graph, in the canvas with [padding]
  /// pixels round it, zoomed no further in than [maxZoom].
  void frame(Rect graph, {double padding = 48, double maxZoom = 1}) {
    final size = viewport;
    if (size.isEmpty ||
        graph.isEmpty && graph.width == 0 && graph.height == 0) {
      if (!size.isEmpty) {
        _pan = size.center(Offset.zero) - graph.center * _zoom;
        notifyListeners();
      }
      return;
    }
    final w = math.max(graph.width, 1.0), h = math.max(graph.height, 1.0);
    final fit = math.min(
      (size.width - padding * 2) / w,
      (size.height - padding * 2) / h,
    );
    final most = maxZoom.clamp(minZoom, GraphViewController.maxZoom);
    _zoom = fit.clamp(minZoom, most);
    _pan = size.center(Offset.zero) - graph.center * _zoom;
    notifyListeners();
  }
}
