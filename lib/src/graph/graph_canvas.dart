import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../look/look.dart';
import 'graph_items.dart';
import 'graph_view_controller.dart';

/// A pannable, zoomable canvas of nodes and the links between them, for a
/// graph editor: a state machine, a dialogue, a shader. It knows nothing of
/// what the graph means — it shows [nodes] the caller builds, draws [links]
/// and [comments], and says what the user did: pressed, dragged, linked,
/// asked for a menu. The caller changes its model and builds the canvas
/// again.
///
/// - Drag the background to select a box of nodes (Shift adds to the
///   selection); drag with the middle or right button, or with Space or Alt
///   held, to pan; the wheel zooms at the pointer (Shift and the wheel
///   pans sideways), and a trackpad pans and pinches.
/// - Press a node to select it (Shift or Ctrl adds or takes away); drag it
///   to move every selected node, by [snap] graph units.
/// - A node's own widget starts a link with [GraphCanvasScope.beginLink]
///   (a handle on it, say), as does [beginLink]; the link follows the
///   pointer and is made on the node it is let go over. Esc gives it up.
/// - Click a link to select it. Right-click anything (or nothing) for
///   [onContextMenu]; double-click for [onDoubleTap].
/// - A link is a straight arrow between two nodes' edges (Unity's state
///   machines), a wire from pin to pin (Unreal's Blueprints), or a line
///   down from parent to child (a tree): see [GraphLinkStyle],
///   [GraphNode.inPin] and [GraphNode.outPin].
/// - Keys, while it has focus: F frames the selection (everything when
///   none), A frames everything, Delete or Backspace [onDelete], Ctrl+C,
///   Ctrl+V and Ctrl+D [onCopy], [onPaste] and [onDuplicate], Ctrl+A
///   selects every node, Esc clears the selection.
class GraphCanvas extends StatefulWidget {
  /// A canvas of [nodes], [links] and [comments], seen through
  /// [controller], with [selection] (ids of any of them) shown selected.
  const GraphCanvas({
    super.key,
    required this.controller,
    required this.nodes,
    this.links = const [],
    this.comments = const [],
    this.selection = const {},
    this.onSelect,
    this.onMoveNodes,
    this.onMoveComment,
    this.onLink,
    this.onLinkToNothing,
    this.canLinkFrom,
    this.onContextMenu,
    this.onDoubleTap,
    this.onDelete,
    this.onCopy,
    this.onPaste,
    this.onDuplicate,
    this.snap = 8,
    this.gridSpacing = 32,
    this.gridMajorEvery = 4,
    this.focusNode,
    this.autofocus = false,
  });

  /// Where it looks.
  final GraphViewController controller;

  /// The nodes, drawn in order: a later one over an earlier one.
  final List<GraphNode> nodes;

  /// The links, drawn under the nodes.
  final List<GraphLink> links;

  /// The comments, drawn under everything.
  final List<GraphComment> comments;

  /// What is selected: ids of nodes, links or comments.
  final Set<Object> selection;

  /// The user picked [ids]; with [additive] the caller adds them to (or,
  /// for ids already selected, takes them from) its selection, else
  /// replaces it. An empty set without [additive] clears it.
  final void Function(Set<Object> ids, {required bool additive})? onSelect;

  /// The selected nodes [ids] are being dragged by [delta] graph units from
  /// where they were when the drag began (snapped); [done] once let go.
  /// The caller moves them — one undo step when [done].
  final void Function(Set<Object> ids, Offset delta, {required bool done})?
  onMoveNodes;

  /// The comment [id] is being dragged by [delta] from where it began;
  /// [done] once let go.
  final void Function(Object id, Offset delta, {required bool done})?
  onMoveComment;

  /// A link was drawn from node [from] to node [to] (the same for a loop).
  final void Function(Object from, Object to)? onLink;

  /// A link drawn from node [from] was let go over nothing, at [graph]
  /// (graph coordinates; [global] on the screen): a place to offer a new
  /// node for it. It is given up when null.
  final void Function(Object from, Offset graph, Offset global)?
  onLinkToNothing;

  /// Whether a link may be drawn from node [id]; all may when null.
  final bool Function(Object id)? canLinkFrom;

  /// A right-click at [graph] (graph coordinates; [global] on the screen),
  /// on the node, link or comment [hit] — null for the background.
  final void Function(Offset graph, Offset global, Object? hit)? onContextMenu;

  /// A double-click at [graph] on [hit] (null for the background).
  final void Function(Offset graph, Object? hit)? onDoubleTap;

  /// Delete or Backspace.
  final VoidCallback? onDelete;

  /// Ctrl+C.
  final VoidCallback? onCopy;

  /// Ctrl+V, with the graph point the pointer was last over.
  final void Function(Offset graph)? onPaste;

  /// Ctrl+D.
  final VoidCallback? onDuplicate;

  /// What node moves snap to, in graph units; 0 for none.
  final double snap;

  /// The background grid's spacing, in graph units.
  final double gridSpacing;

  /// Every how many of the grid's lines one is drawn stronger: 4, or 8
  /// over a spacing of 16 for Unreal's grid.
  final int gridMajorEvery;

  /// Its focus; one of its own when null.
  final FocusNode? focusNode;

  /// Whether it takes focus when first shown.
  final bool autofocus;

  /// How close to a link, in canvas pixels, a click picks it.
  static const double linkSlop = 6;

  @override
  State<GraphCanvas> createState() => GraphCanvasState();
}

/// What a node's widget reaches of the canvas it is on.
class GraphCanvasScope extends InheritedWidget {
  /// Hands [state] to [child]'s subtree.
  const GraphCanvasScope({
    super.key,
    required this.state,
    required super.child,
  });

  /// The canvas.
  final GraphCanvasState state;

  /// The canvas around [context], or null.
  static GraphCanvasState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GraphCanvasScope>()?.state;

  @override
  bool updateShouldNotify(GraphCanvasScope oldWidget) =>
      !identical(state, oldWidget.state);
}

enum _Drag { none, pan, box, nodes, comment, link }

/// A [GraphCanvas]'s state: what a node's widget or the caller can ask of
/// it.
class GraphCanvasState extends State<GraphCanvas> {
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  _Drag _drag = _Drag.none;
  int? _pointer;
  Offset _downAt = Offset.zero; // canvas
  Offset _downGraph = Offset.zero;
  Offset _pointerAt = Offset.zero; // canvas, the latest
  bool _moved = false;
  int _buttons = 0;
  Object? _dragged;
  bool _spaceHeld = false;
  Rect? _box;
  Object? _linkFrom;
  DateTime _lastTap = DateTime.fromMillisecondsSinceEpoch(0);
  Offset _lastTapAt = Offset.zero;

  /// The node a link being drawn leaves; null when none is.
  Object? get linkingFrom => _linkFrom;

  /// Starts drawing a link from node [from]: it follows the pointer and is
  /// made on the node it is let go (or clicked) over.
  void beginLink(Object from) {
    if (widget.canLinkFrom?.call(from) == false) return;
    setState(() {
      _linkFrom = from;
      _drag = _Drag.link;
    });
    _focus.requestFocus();
  }

  /// Gives up the link being drawn.
  void cancelLink() {
    if (_linkFrom == null) return;
    setState(() {
      _linkFrom = null;
      if (_drag == _Drag.link) _drag = _Drag.none;
    });
  }

  /// Frames [ids] — every node when empty — zoomed no further in than
  /// [maxZoom].
  void frame([Set<Object> ids = const {}, double maxZoom = 1]) {
    final rects = [
      for (final n in widget.nodes)
        if (ids.isEmpty || ids.contains(n.id)) n.rect,
    ];
    if (rects.isEmpty) return;
    widget.controller.frame(
      rects.reduce((a, b) => a.expandToInclude(b)),
      maxZoom: maxZoom,
    );
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onView);
  }

  @override
  void didUpdateWidget(GraphCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_onView);
      widget.controller.addListener(_onView);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onView);
    _ownFocus?.dispose();
    super.dispose();
  }

  void _onView() => setState(() {});

  // ── Hit testing ──────────────────────────────────────────────────────

  GraphNode? _nodeAt(Offset graph) {
    for (final n in widget.nodes.reversed) {
      if (n.rect.contains(graph)) return n;
    }
    return null;
  }

  GraphComment? _commentAt(Offset graph) {
    for (final c in widget.comments.reversed) {
      // Only its title strip picks it, so a box round nodes doesn't take
      // presses meant for the background between them.
      final strip = Rect.fromLTWH(c.rect.left, c.rect.top, c.rect.width, 24);
      if (strip.contains(graph)) return c;
    }
    return null;
  }

  GraphLink? _linkAt(Offset canvas) {
    final byId = {for (final n in widget.nodes) n.id: n};
    final links = widget.links;
    final shapes = _LinkShape.all(links, byId, widget.controller);
    GraphLink? best;
    var bestDistance = GraphCanvas.linkSlop;
    for (var i = 0; i < links.length; i++) {
      final d = shapes[i]?.distanceTo(canvas) ?? double.infinity;
      if (d < bestDistance) {
        bestDistance = d;
        best = links[i];
      }
    }
    return best;
  }

  Object? _hit(Offset canvas) {
    final graph = widget.controller.toGraph(canvas);
    return _nodeAt(graph)?.id ?? _linkAt(canvas)?.id ?? _commentAt(graph)?.id;
  }

  // ── Pointer ──────────────────────────────────────────────────────────

  bool get _additiveKeys {
    final keys = HardwareKeyboard.instance;
    return keys.isShiftPressed || keys.isControlPressed || keys.isMetaPressed;
  }

  void _onDown(PointerDownEvent e) {
    if (_pointer != null) return;
    _focus.requestFocus();
    _pointer = e.pointer;
    _buttons = e.buttons;
    _downAt = _pointerAt = e.localPosition;
    _downGraph = widget.controller.toGraph(e.localPosition);
    _moved = false;
    _dragged = null;

    if (_drag == _Drag.link) return; // a link is being drawn: wait for up

    final secondary = e.buttons & kSecondaryMouseButton != 0;
    final middle = e.buttons & kMiddleMouseButton != 0;
    final alt = HardwareKeyboard.instance.isAltPressed;
    if (middle || secondary || _spaceHeld || alt) {
      _drag = _Drag.pan;
      return;
    }
    final node = _nodeAt(_downGraph);
    if (node != null) {
      final picked = widget.selection.contains(node.id);
      if (_additiveKeys) {
        widget.onSelect?.call({node.id}, additive: true);
        _drag = _Drag.none;
        return;
      }
      if (!picked) widget.onSelect?.call({node.id}, additive: false);
      _dragged = node.id;
      _drag = node.movable ? _Drag.nodes : _Drag.none;
      return;
    }
    final link = _linkAt(e.localPosition);
    if (link != null) {
      widget.onSelect?.call({link.id}, additive: _additiveKeys);
      _drag = _Drag.none;
      return;
    }
    final comment = _commentAt(_downGraph);
    if (comment != null) {
      widget.onSelect?.call({comment.id}, additive: _additiveKeys);
      _dragged = comment.id;
      _drag = _Drag.comment;
      return;
    }
    _drag = _Drag.box;
  }

  Offset _snapped(Offset delta) {
    final s = widget.snap;
    if (s <= 0) return delta;
    return Offset((delta.dx / s).round() * s, (delta.dy / s).round() * s);
  }

  void _onMove(PointerMoveEvent e) {
    _pointerAt = e.localPosition;
    if (e.pointer != _pointer) {
      if (_drag == _Drag.link) setState(() {});
      return;
    }
    if (!_moved && (e.localPosition - _downAt).distance < 3) return;
    _moved = true;
    switch (_drag) {
      case _Drag.pan:
        widget.controller.panBy(e.delta);
      case _Drag.box:
        setState(() => _box = Rect.fromPoints(_downAt, e.localPosition));
      case _Drag.nodes:
        final delta = _snapped(
          widget.controller.toGraph(e.localPosition) - _downGraph,
        );
        widget.onMoveNodes?.call(_movingIds(), delta, done: false);
      case _Drag.comment:
        final delta = _snapped(
          widget.controller.toGraph(e.localPosition) - _downGraph,
        );
        widget.onMoveComment?.call(_dragged!, delta, done: false);
      case _Drag.link:
        setState(() {});
      case _Drag.none:
        break;
    }
  }

  Set<Object> _movingIds() {
    final nodeIds = {for (final n in widget.nodes) n.id};
    final picked = {
      for (final id in widget.selection)
        if (nodeIds.contains(id)) id,
    };
    return picked.contains(_dragged) ? picked : {_dragged!};
  }

  void _onHover(PointerHoverEvent e) {
    _pointerAt = e.localPosition;
    if (_drag == _Drag.link) setState(() {});
  }

  void _onUp(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final at = e.localPosition;
    final graph = widget.controller.toGraph(at);
    switch (_drag) {
      case _Drag.link:
        final to = _nodeAt(graph);
        final from = _linkFrom;
        if (from != null && to != null && (_moved || to.id != from)) {
          widget.onLink?.call(from, to.id);
          _linkFrom = null;
          _drag = _Drag.none;
        } else if (to == null) {
          // Let go, or clicked, over nothing.
          _linkFrom = null;
          _drag = _Drag.none;
          if (from != null) {
            widget.onLinkToNothing?.call(from, graph, e.position);
          }
        }
        // A press that only began the link, on its own node, waits for the
        // click on the node it goes to.
        setState(() {});
        return;
      case _Drag.pan:
        if (!_moved && _buttons & kSecondaryMouseButton != 0) {
          widget.onContextMenu?.call(graph, e.position, _hit(at));
        }
      case _Drag.box:
        final box = _box;
        if (box != null) {
          final graphBox = Rect.fromPoints(
            widget.controller.toGraph(box.topLeft),
            widget.controller.toGraph(box.bottomRight),
          );
          widget.onSelect?.call({
            for (final n in widget.nodes)
              if (graphBox.overlaps(n.rect)) n.id,
          }, additive: _additiveKeys);
        } else if (!_additiveKeys) {
          widget.onSelect?.call(const {}, additive: false);
        }
      case _Drag.nodes:
        if (_moved) {
          final delta = _snapped(graph - _downGraph);
          widget.onMoveNodes?.call(_movingIds(), delta, done: true);
        }
      case _Drag.comment:
        if (_moved) {
          final delta = _snapped(graph - _downGraph);
          widget.onMoveComment?.call(_dragged!, delta, done: true);
        }
      case _Drag.none:
        break;
    }
    if (!_moved && _buttons & kPrimaryMouseButton != 0) _tapped(at);
    setState(() {
      _box = null;
      _drag = _Drag.none;
      _dragged = null;
    });
  }

  void _tapped(Offset at) {
    final now = DateTime.now();
    final again =
        now.difference(_lastTap) < kDoubleTapTimeout &&
        (at - _lastTapAt).distance < kDoubleTapSlop;
    _lastTap = again ? DateTime.fromMillisecondsSinceEpoch(0) : now;
    _lastTapAt = at;
    if (again) {
      widget.onDoubleTap?.call(widget.controller.toGraph(at), _hit(at));
    }
  }

  void _onCancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    setState(() {
      _box = null;
      _drag = _linkFrom != null ? _Drag.link : _Drag.none;
    });
  }

  void _onSignal(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      if (HardwareKeyboard.instance.isShiftPressed) {
        widget.controller.panBy(Offset(-e.scrollDelta.dy, 0));
        return;
      }
      final factor = math.pow(1.0015, -e.scrollDelta.dy).toDouble();
      widget.controller.zoomAt(e.localPosition, factor);
    } else if (e is PointerScaleEvent) {
      widget.controller.zoomAt(e.localPosition, e.scale);
    }
  }

  void _onPanZoomUpdate(PointerPanZoomUpdateEvent e) {
    widget.controller.panBy(e.panDelta);
    if (e.scale != 1) {
      widget.controller.zoomAt(e.localPosition, 1 + (e.scale - 1) * 0.1);
    }
  }

  // ── Keys ─────────────────────────────────────────────────────────────

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e.logicalKey == LogicalKeyboardKey.space) {
      _spaceHeld = e is! KeyUpEvent;
      return KeyEventResult.handled;
    }
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    final command = keys.isControlPressed || keys.isMetaPressed;
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (_linkFrom != null) {
        cancelLink();
      } else {
        widget.onSelect?.call(const {}, additive: false);
      }
      return KeyEventResult.handled;
    }
    if (command) {
      if (key == LogicalKeyboardKey.keyC && widget.onCopy != null) {
        widget.onCopy!();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyV && widget.onPaste != null) {
        widget.onPaste!(widget.controller.toGraph(_pointerAt));
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyD && widget.onDuplicate != null) {
        widget.onDuplicate!();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyA) {
        widget.onSelect?.call({
          for (final n in widget.nodes) n.id,
        }, additive: false);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.delete ||
        key == LogicalKeyboardKey.backspace) {
      if (widget.onDelete == null) return KeyEventResult.ignored;
      widget.onDelete!();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyF) {
      final nodeIds = {for (final n in widget.nodes) n.id};
      frame({
        for (final id in widget.selection)
          if (nodeIds.contains(id)) id,
      });
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyA) {
      frame();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ── Building ─────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return GraphCanvasScope(
      state: this,
      child: Focus(
        focusNode: _focus,
        autofocus: widget.autofocus,
        onKeyEvent: _onKey,
        child: LayoutBuilder(
          builder: (context, constraints) {
            c.viewport = constraints.biggest;
            final byId = {for (final n in widget.nodes) n.id: n};
            return Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onDown,
              onPointerMove: _onMove,
              onPointerUp: _onUp,
              onPointerHover: _onHover,
              onPointerCancel: _onCancel,
              onPointerSignal: _onSignal,
              onPointerPanZoomUpdate: _onPanZoomUpdate,
              child: ClipRect(
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _BackPainter(
                          controller: c,
                          spacing: widget.gridSpacing,
                          majorEvery: math.max(1, widget.gridMajorEvery),
                          comments: widget.comments,
                          selection: widget.selection,
                          links: widget.links,
                          nodes: byId,
                          linkingFrom: _linkFrom == null
                              ? null
                              : byId[_linkFrom],
                          pointer: _pointerAt,
                        ),
                      ),
                    ),
                    for (final n in widget.nodes)
                      Positioned(
                        left:
                            c.toCanvas(n.rect.topLeft).dx - n.overhang * c.zoom,
                        top:
                            c.toCanvas(n.rect.topLeft).dy - n.overhang * c.zoom,
                        child: Transform.scale(
                          scale: c.zoom,
                          alignment: Alignment.topLeft,
                          child: SizedBox.fromSize(
                            size: n.rect.inflate(n.overhang).size,
                            child: n.child,
                          ),
                        ),
                      ),
                    if (_box != null)
                      Positioned.fromRect(
                        rect: _box!,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: EditorTheme.accent.withValues(alpha: 0.08),
                              border: Border.all(
                                color: EditorTheme.accent.withValues(
                                  alpha: 0.7,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A link's line on the canvas, in canvas pixels, for drawing it and
/// picking it.
final class _LinkShape {
  _LinkShape(
    this.points,
    this.arrowAt,
    this.arrowDir, {
    this.arrow = true,
    Offset? labelAt,
  }) : labelAt = labelAt ?? arrowAt;

  /// The line, as points along it.
  final List<Offset> points;

  /// Where its arrow sits, and the way it points.
  final Offset arrowAt;
  final Offset arrowDir;

  /// Whether its arrow is drawn: not when it ends in a pin, which says the
  /// way itself.
  final bool arrow;

  /// Where a ×N badge goes by it.
  final Offset labelAt;

  /// Every link's line among [nodes], seen through [view], in [links]'
  /// order — null for one whose end is missing. Wires going back are
  /// routed in turn, each kept clear of the lanes and runs of those before
  /// it.
  static List<_LinkShape?> all(
    List<GraphLink> links,
    Map<Object, GraphNode> nodes,
    GraphViewController view,
  ) {
    final pairs = {for (final l in links) (l.from, l.to)};
    final boxes = [for (final n in nodes.values) view.rectToCanvas(n.rect)];
    final wires = _Wires();
    return [for (final l in links) _of(l, nodes, pairs, boxes, wires, view)];
  }

  static _LinkShape? _of(
    GraphLink link,
    Map<Object, GraphNode> nodes,
    Set<(Object, Object)> pairs,
    List<Rect> boxes,
    _Wires wires,
    GraphViewController view,
  ) {
    final a = nodes[link.from], b = nodes[link.to];
    if (a == null || b == null) return null;
    final from = view.rectToCanvas(a.rect), to = view.rectToCanvas(b.rect);
    if (link.style == GraphLinkStyle.curved) {
      final start = pinOf(a, view, out: true);
      final end = pinOf(b, view, out: false);
      final arrow = b.inPin == null;
      if (link.from == link.to || end.dx < start.dx) {
        return _route(
          start,
          end,
          from,
          to,
          link,
          boxes,
          wires,
          view.zoom,
          arrow: arrow,
        );
      }
      return wire(start, end, view.zoom, arrow: arrow);
    }
    if (link.isOfTree) {
      return tree(
        from,
        to,
        view.zoom,
        hangs: link.style == GraphLinkStyle.hanging,
      );
    }
    return _straight(
      link,
      from,
      to,
      both: pairs.contains((link.to, link.from)) && link.from != link.to,
    );
  }

  /// Where [node]'s out pin is on the canvas ([out]), or its in pin.
  static Offset pinOf(
    GraphNode node,
    GraphViewController view, {
    required bool out,
  }) {
    final pin = out ? node.outPin : node.inPin;
    if (pin != null) return view.toCanvas(node.rect.topLeft + pin);
    final r = view.rectToCanvas(node.rect);
    return out ? r.centerRight : r.centerLeft;
  }

  /// Unreal's wire from [a] to [b], at [zoom]: it leaves rightwards and
  /// comes in from the left, bending by how far it goes — the further back
  /// left, the wider it swings.
  static _LinkShape wire(Offset a, Offset b, double zoom, {bool arrow = true}) {
    final dx = b.dx - a.dx, dy = (b.dy - a.dy).abs();
    final tangent = dx >= 0
        ? math.min(dx, 1000 * zoom) + math.min(dy, 1000 * zoom)
        : 3 * math.min(-dx, 200 * zoom) + 1.5 * math.min(dy, 200 * zoom);
    // A Hermite tangent as a Bézier's handles: a third of it.
    final pull = math.max(tangent, 30 * zoom) / 3;
    return _curve(a, a + Offset(pull, 0), b + Offset(-pull, 0), b, arrow);
  }

  /// A family tree's line from [parent] down to [child], both on the
  /// canvas, at [zoom]; to the child's left side when it [hangs].
  static _LinkShape tree(
    Rect parent,
    Rect child,
    double zoom, {
    required bool hangs,
  }) {
    final radius = 8 * zoom;
    if (hangs) {
      final x = parent.left + GraphLinkStyle.spine * zoom;
      final y = child.top + GraphLinkStyle.hangAt * zoom;
      return _rounded(
        [Offset(x, parent.bottom), Offset(x, y), Offset(child.left, y)],
        radius,
        arrow: false,
      );
    }
    final a = parent.bottomCenter, b = child.topCenter;
    if (b.dy < a.dy + 8 * zoom) {
      // The child isn't below: out down and in from above all the same.
      final pull = 48 * zoom;
      return _curve(a, a + Offset(0, pull), b - Offset(0, pull), b, false);
    }
    if ((a.dx - b.dx).abs() < 0.5) {
      return _LinkShape([a, b], b, b - a, arrow: false);
    }
    // Across just over the child, so that all in a row share one line.
    final y = math.max((a.dy + b.dy) / 2, b.dy - 22 * zoom);
    return _rounded(
      [a, Offset(a.dx, y), Offset(b.dx, y), b],
      radius,
      arrow: false,
    );
  }

  /// [link]'s wire going back left — or round to its own node — from [a]
  /// on node [from] to [b] on node [to], drawn square with round corners:
  /// out of [from] to the right, along a lane over the nodes, under them or
  /// through the gap between them — whichever is clear and shortest — and
  /// in to [b] from the left. It keeps out of every node in [nodes], and
  /// off the [wires] routed before it, but for those going into the same
  /// pin, which it may share a way with.
  static _LinkShape _route(
    Offset a,
    Offset b,
    Rect from,
    Rect to,
    GraphLink link,
    List<Rect> nodes,
    _Wires wires,
    double zoom, {
    required bool arrow,
  }) {
    final clear = 18 * zoom, margin = 8 * zoom, thin = 1 * zoom;
    final outPin = (true, link.from), inPin = (false, link.to);
    var right = math.max(a.dx, from.right) + clear;
    var left = math.min(b.dx, to.left) - clear;

    // What is first in the way of [band]: a node, or a wire of [taken]
    // that isn't at [pin]; and how far past it the band must go.
    (Rect, double)? hit(Rect band, List<(Rect, Object)> taken, Object pin) {
      for (final n in nodes) {
        if (n.overlaps(band)) return (n, clear);
      }
      for (final (w, at) in taken) {
        if (at != pin && w.overlaps(band)) return (w, margin + 0.5);
      }
      return null;
    }

    (Rect, double)? laneHit(double y) => hit(
      Rect.fromLTRB(left, y - margin, right, y + margin),
      wires.lanes,
      inPin,
    );
    double push(double y, {required bool down}) {
      for (var i = 0; i < 64; i++) {
        final h = laneHit(y);
        if (h == null) break;
        y = down ? h.$1.bottom + h.$2 : h.$1.top - h.$2;
      }
      return y;
    }

    double run(double x, double y1, double y2, Object pin, bool rightwards) {
      final top = math.min(y1, y2), bottom = math.max(y1, y2);
      for (var i = 0; i < 64; i++) {
        final h = hit(
          Rect.fromLTRB(x - margin, top, x + margin, bottom),
          wires.runs,
          pin,
        );
        if (h == null) break;
        x = rightwards ? h.$1.right + h.$2 : h.$1.left - h.$2;
      }
      return x;
    }

    double cost(double y) => (y - a.dy).abs() + (y - b.dy).abs();
    final below = push(math.max(from.bottom, to.bottom) + clear, down: true);
    final above = push(math.min(from.top, to.top) - clear, down: false);
    var lane = cost(below) <= cost(above) ? below : above;
    // One above the other with room between: through the gap, beside any
    // wire already in it.
    final (double, double)? gap = from.bottom <= to.top
        ? (from.bottom, to.top)
        : to.bottom <= from.top
        ? (to.bottom, from.top)
        : null;
    if (gap != null) {
      final middle = (gap.$1 + gap.$2) / 2, step = margin + thin + 0.5;
      for (var k = 0; k < 9; k++) {
        final y = middle + (k.isOdd ? 1 : -1) * ((k + 1) ~/ 2) * step;
        if (laneHit(y) == null) {
          if (cost(y) <= cost(lane)) lane = y;
          break;
        }
      }
    }
    // A lane a wire before took into the same pin, if it's clear and not
    // much longer: joined, the two are one way in.
    double? joined;
    for (final (w, at) in wires.lanes) {
      final y = w.center.dy;
      if (at != inPin || laneHit(y) != null) continue;
      if (joined == null || cost(y) < cost(joined)) joined = y;
    }
    if (joined != null && cost(joined) <= cost(lane) + 4 * clear) {
      lane = joined;
    }
    // The runs up or down at either end, clear of what stands there; then
    // the lane, wider now, past anything it has come to meet.
    for (var i = 0; i < 3; i++) {
      right = run(right, a.dy, lane, outPin, true);
      left = run(left, lane, b.dy, inPin, false);
      if (laneHit(lane) == null) break;
      lane = push(lane, down: lane >= (a.dy + b.dy) / 2);
    }
    wires.lanes.add((
      Rect.fromLTRB(left, lane - thin, right, lane + thin),
      inPin,
    ));
    wires.runs
      ..add((
        Rect.fromLTRB(
          right - thin,
          math.min(a.dy, lane),
          right + thin,
          math.max(a.dy, lane),
        ),
        outPin,
      ))
      ..add((
        Rect.fromLTRB(
          left - thin,
          math.min(lane, b.dy),
          left + thin,
          math.max(lane, b.dy),
        ),
        inPin,
      ));
    return _rounded(
      [
        a,
        Offset(right, a.dy),
        Offset(right, lane),
        Offset(left, lane),
        Offset(left, b.dy),
        b,
      ],
      14 * zoom,
      arrow: arrow,
    );
  }

  /// A line through [corners], each corner rounded to [radius] (less where
  /// a side is short); its badge goes halfway along its third side.
  static _LinkShape _rounded(
    List<Offset> corners,
    double radius, {
    required bool arrow,
  }) {
    final pts = <Offset>[corners.first];
    for (var i = 1; i < corners.length - 1; i++) {
      final p = corners[i], before = corners[i - 1], after = corners[i + 1];
      final inLen = (p - before).distance, outLen = (after - p).distance;
      if (inLen < 1e-6 || outLen < 1e-6) continue;
      final r = math.min(radius, math.min(inLen, outLen) / 2);
      final start = p - (p - before) / inLen * r;
      final end = p + (after - p) / outLen * r;
      // A quadratic Bézier with its handle on the corner: near enough a
      // quarter circle.
      for (var k = 0; k <= 6; k++) {
        final t = k / 6, u = 1 - t;
        pts.add(start * (u * u) + p * (2 * u * t) + end * (t * t));
      }
    }
    pts.add(corners.last);
    return _LinkShape(
      pts,
      corners.last,
      corners.last - pts[pts.length - 2],
      arrow: arrow,
      labelAt: corners.length > 3
          ? Offset.lerp(corners[2], corners[3], 0.5)!
          : corners[1],
    );
  }

  static _LinkShape _curve(
    Offset a,
    Offset c1,
    Offset c2,
    Offset b,
    bool arrow,
  ) {
    const steps = 32;
    final pts = [
      for (var i = 0; i <= steps; i++) _cubic(a, c1, c2, b, i / steps),
    ];
    return _LinkShape(
      pts,
      b,
      b - pts[steps - 1],
      arrow: arrow,
      labelAt: _cubic(a, c1, c2, b, 0.5),
    );
  }

  /// A straight arrow from edge to edge, or a loop over the node's corner.
  static _LinkShape _straight(
    GraphLink link,
    Rect from,
    Rect to, {
    required bool both,
  }) {
    if (link.from == link.to) {
      // A loop over the node's top right corner.
      final c = from.topRight + Offset(-from.height * 0.3, 0);
      final r = math.max(10.0, from.height * 0.35);
      final pts = [
        for (var i = 0; i <= 24; i++)
          c +
              Offset(
                r * math.cos(math.pi + i * 1.5 * math.pi / 24),
                r * math.sin(math.pi + i * 1.5 * math.pi / 24),
              ),
      ];
      final last = pts.length - 1;
      return _LinkShape(pts, pts[last], pts[last] - pts[last - 1]);
    }
    var a = from.center, b = to.center;
    final dir = b - a;
    final len = dir.distance;
    if (len < 1e-6) return _LinkShape([a, b], a, const Offset(1, 0));
    final unit = dir / len;
    if (both) {
      // Two ways between the same nodes: each to its own side.
      final side = Offset(-unit.dy, unit.dx) * 6;
      a += side;
      b += side;
    }
    a = _edge(from, a, unit);
    b = _edge(to, b, -unit);
    return _LinkShape([a, b], Offset.lerp(a, b, 0.5)!, unit);
  }

  /// Where the ray from [inside] along [dir] leaves [rect].
  static Offset _edge(Rect rect, Offset inside, Offset dir) {
    var t = double.infinity;
    if (dir.dx > 1e-9) t = math.min(t, (rect.right - inside.dx) / dir.dx);
    if (dir.dx < -1e-9) t = math.min(t, (rect.left - inside.dx) / dir.dx);
    if (dir.dy > 1e-9) t = math.min(t, (rect.bottom - inside.dy) / dir.dy);
    if (dir.dy < -1e-9) t = math.min(t, (rect.top - inside.dy) / dir.dy);
    return t.isFinite ? inside + dir * math.max(0, t) : inside;
  }

  static Offset _cubic(Offset a, Offset b, Offset c, Offset d, double t) {
    final u = 1 - t;
    return a * (u * u * u) +
        b * (3 * u * u * t) +
        c * (3 * u * t * t) +
        d * (t * t * t);
  }

  double distanceTo(Offset p) {
    var best = double.infinity;
    for (var i = 0; i < points.length - 1; i++) {
      best = math.min(best, _segment(p, points[i], points[i + 1]));
    }
    return best;
  }

  static double _segment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
    if (len2 < 1e-9) return (p - a).distance;
    final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2).clamp(
      0.0,
      1.0,
    );
    return (p - (a + ab * t)).distance;
  }

  /// How long it is.
  late final double length = () {
    var total = 0.0;
    for (var i = 0; i < points.length - 1; i++) {
      total += (points[i + 1] - points[i]).distance;
    }
    return total;
  }();

  /// The point [t] of the way along it, by length.
  Offset at(double t) {
    final goal = t.clamp(0.0, 1.0) * length;
    var walked = 0.0;
    for (var i = 0; i < points.length - 1; i++) {
      final side = (points[i + 1] - points[i]).distance;
      if (walked + side >= goal) {
        return side < 1e-9
            ? points[i]
            : Offset.lerp(points[i], points[i + 1], (goal - walked) / side)!;
      }
      walked += side;
    }
    return points.last;
  }
}

/// The lanes and the runs up and down of the wires routed so far, for the
/// next to keep off: each a thin box, with the pin it shares — wires into
/// one pin may share their way to it, and wires out of one pin theirs.
final class _Wires {
  final List<(Rect, Object)> lanes = [];
  final List<(Rect, Object)> runs = [];
}

/// The grid, the comments and the links, under the nodes; and a link
/// being drawn.
final class _BackPainter extends CustomPainter {
  _BackPainter({
    required this.controller,
    required this.spacing,
    required this.majorEvery,
    required this.comments,
    required this.selection,
    required this.links,
    required this.nodes,
    required this.linkingFrom,
    required this.pointer,
  });

  final GraphViewController controller;
  final double spacing;
  final int majorEvery;
  final List<GraphComment> comments;
  final Set<Object> selection;
  final List<GraphLink> links;
  final Map<Object, GraphNode> nodes;
  final GraphNode? linkingFrom;
  final Offset pointer;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = EditorTheme.surfaceDarker,
    );
    _grid(canvas, size);
    for (final c in comments) {
      _comment(canvas, c);
    }
    final shapes = _LinkShape.all(links, nodes, controller);
    for (var i = 0; i < links.length; i++) {
      final shape = shapes[i];
      if (shape == null) continue;
      _link(canvas, links[i], shape, selection.contains(links[i].id));
    }
    final from = linkingFrom;
    if (from != null) {
      final paint = Paint()
        ..color = EditorTheme.accent
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      if (from.outPin != null) {
        // A wire out of its pin, as the link will be.
        final a = _LinkShape.pinOf(from, controller, out: true);
        final wire = _LinkShape.wire(a, pointer, controller.zoom);
        canvas.drawPath(Path()..addPolygon(wire.points, false), paint);
        canvas.drawCircle(pointer, 3.5, Paint()..color = EditorTheme.accent);
      } else if (links.isNotEmpty && links.first.isOfTree) {
        final a = controller.rectToCanvas(from.rect).bottomCenter;
        final pull = Offset(0, math.max(24, (pointer.dy - a.dy).abs() / 2));
        final line = _LinkShape._curve(
          a,
          a + pull,
          pointer - pull,
          pointer,
          false,
        );
        canvas.drawPath(Path()..addPolygon(line.points, false), paint);
        canvas.drawCircle(pointer, 3.5, Paint()..color = EditorTheme.accent);
      } else {
        final a = controller.rectToCanvas(from.rect).center;
        canvas.drawLine(a, pointer, paint);
        _arrow(canvas, pointer, pointer - a, EditorTheme.accent, 8);
      }
    }
  }

  /// The grid: felt more than seen. A hint of the text colour over the
  /// background, never the theme's border — which may be the accent at a
  /// few percent, and would shout at any other opacity — so it is quiet
  /// in any palette and the nodes stand out. Every [majorEvery]th line is
  /// a little stronger; zoomed out, only those are drawn.
  void _grid(Canvas canvas, Size size) {
    final step = spacing * controller.zoom;
    if (step * majorEvery < 12) return;
    final ink = EditorTheme.textPrimary;
    final minor = Paint()
      ..color = ink.withValues(alpha: 0.035)
      ..strokeWidth = 1;
    final major = Paint()
      ..color = ink.withValues(alpha: 0.075)
      ..strokeWidth = 1;
    final showMinor = step >= 12;
    // On the pixel's middle, so a line is one crisp pixel, not two blurred.
    double crisp(double v) => v.floorToDouble() + 0.5;
    final origin = controller.pan;
    final startX = origin.dx % step, startY = origin.dy % step;
    final firstX = ((-origin.dx) / step).ceil();
    final firstY = ((-origin.dy) / step).ceil();
    var i = firstX;
    for (var x = startX; x < size.width; x += step, i++) {
      final isMajor = i % majorEvery == 0;
      if (!isMajor && !showMinor) continue;
      canvas.drawLine(
        Offset(crisp(x), 0),
        Offset(crisp(x), size.height),
        isMajor ? major : minor,
      );
    }
    i = firstY;
    for (var y = startY; y < size.height; y += step, i++) {
      final isMajor = i % majorEvery == 0;
      if (!isMajor && !showMinor) continue;
      canvas.drawLine(
        Offset(0, crisp(y)),
        Offset(size.width, crisp(y)),
        isMajor ? major : minor,
      );
    }
  }

  /// A comment, Unreal's way: a tinted box with its text in a stronger
  /// strip along its top — the strip that picks it and drags it.
  void _comment(Canvas canvas, GraphComment c) {
    final rect = controller.rectToCanvas(c.rect);
    final color = c.color ?? EditorTheme.textSecondary;
    final selected = selection.contains(c.id);
    const corner = Radius.circular(6);
    final r = RRect.fromRectAndRadius(rect, corner);
    canvas.drawRRect(r, Paint()..color = color.withValues(alpha: 0.08));
    final strip = Rect.fromLTWH(
      rect.left,
      rect.top,
      rect.width,
      math.min(rect.height, 24 * controller.zoom),
    );
    canvas.drawRRect(
      RRect.fromRectAndCorners(strip, topLeft: corner, topRight: corner),
      Paint()..color = color.withValues(alpha: 0.26),
    );
    canvas.drawRRect(
      r,
      Paint()
        ..color = selected ? EditorTheme.accent : color.withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 2 : 1,
    );
    if (c.text.isEmpty) return;
    final text = TextPainter(
      text: TextSpan(
        text: c.text,
        style: TextStyle(
          color: EditorTheme.textPrimary,
          fontSize: 12 * controller.zoom.clamp(0.6, 1.6),
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: math.max(0, rect.width - 16));
    text.paint(
      canvas,
      rect.topLeft + Offset(8, math.max(0, (strip.height - text.height) / 2)),
    );
  }

  void _link(Canvas canvas, GraphLink l, _LinkShape shape, bool selected) {
    final zoom = controller.zoom;
    final color = selected
        ? EditorTheme.accent
        : (l.color ?? EditorTheme.textSecondary);
    final paint = Paint()
      ..color = color
      ..strokeWidth = math.max(1.0, l.width * zoom * (selected ? 1.6 : 1))
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final path = Path()..addPolygon(shape.points, false);
    if (selected) {
      // A soft glow round the picked one.
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.22)
          ..strokeWidth = paint.strokeWidth + 6
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );
    }
    if (l.dashed) {
      _dashed(canvas, path, paint, 6 * zoom, 4 * zoom);
    } else if (l.isOfTree) {
      // Siblings share the line down from their parent: a casing would cut
      // it where one turns off.
      canvas.drawPath(path, paint);
    } else {
      // A casing of the background under it: where links cross, each
      // stays a line of its own.
      canvas.drawPath(
        path,
        Paint()
          ..color = EditorTheme.surfaceDarker.withValues(alpha: 0.9)
          ..strokeWidth = paint.strokeWidth + 3
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawPath(path, paint);
    }
    final progress = l.progress;
    if (progress != null && progress > 0) {
      final lit = Paint()
        ..color = EditorTheme.success
        ..strokeWidth = paint.strokeWidth + 2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final steps = 24;
      final pts = [
        for (var i = 0; i <= steps; i++) shape.at(progress * i / steps),
      ];
      canvas.drawPath(Path()..addPolygon(pts, false), lit);
    }
    final size = math.max(7.0, 10 * zoom);
    if (shape.arrow) {
      _arrow(canvas, shape.arrowAt, shape.arrowDir, color, size);
    }
    if (l.count > 1) {
      final at = shape.labelAt + Offset(0, -size * 1.6);
      final text = TextPainter(
        text: TextSpan(
          text: '×${l.count}',
          style: TextStyle(
            color: color,
            fontSize: math.max(8.0, 10 * zoom),
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, at - Offset(text.width / 2, text.height / 2));
    }
  }

  static void _arrow(
    Canvas canvas,
    Offset tip,
    Offset dir,
    Color color,
    double size,
  ) {
    final len = dir.distance;
    if (len < 1e-6) return;
    final u = dir / len;
    final n = Offset(-u.dy, u.dx);
    final back = tip - u * size;
    final path = Path()
      ..moveTo(tip.dx + u.dx * size * 0.4, tip.dy + u.dy * size * 0.4)
      ..lineTo(back.dx + n.dx * size * 0.6, back.dy + n.dy * size * 0.6)
      ..lineTo(back.dx - n.dx * size * 0.6, back.dy - n.dy * size * 0.6)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  static void _dashed(
    Canvas canvas,
    Path path,
    Paint paint,
    double dash,
    double gap,
  ) {
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        final end = math.min(d + dash, metric.length);
        canvas.drawPath(metric.extractPath(d, end), paint);
        d = end + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_BackPainter old) => true;
}
