// The graph canvas: its view's mapping, and what presses, drags, the wheel
// and keys on it say to its owner — it changes nothing itself.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_editor_core/graph.dart';

void main() {
  group('the view', () {
    test('maps between graph and canvas, and zooms about a point', () {
      final c = GraphViewController(pan: const Offset(10, 20), zoom: 2);
      expect(c.toCanvas(const Offset(5, 5)), const Offset(20, 30));
      expect(c.toGraph(const Offset(20, 30)), const Offset(5, 5));
      const focal = Offset(100, 100);
      final under = c.toGraph(focal);
      c.zoomAt(focal, 0.5);
      expect(c.zoom, 1);
      expect(c.toGraph(focal), under, reason: 'the point stays put');
      c.zoomAt(focal, 1000);
      expect(c.zoom, GraphViewController.maxZoom);
    });

    test('frames a rectangle in the viewport, no further in than 1', () {
      final c = GraphViewController()..viewport = const Size(400, 300);
      c.frame(const Rect.fromLTWH(0, 0, 800, 100), padding: 0);
      expect(c.zoom, 0.5);
      expect(c.toCanvas(const Offset(400, 50)), const Offset(200, 150));
      c.frame(const Rect.fromLTWH(0, 0, 10, 10));
      expect(c.zoom, 1, reason: 'never zoomed past 1 to frame');
      c.frame(const Rect.fromLTWH(0, 0, 10, 10), maxZoom: 2);
      expect(c.zoom, 2, reason: 'unless asked to');
      c.frame(const Rect.fromLTWH(0, 0, 10, 10), maxZoom: 99);
      expect(c.zoom, GraphViewController.maxZoom);
    });
  });

  group('the canvas', () {
    late GraphViewController view;
    late List<String> log;
    late Set<Object> selection;
    Offset? movedBy;

    Future<void> pump(
      WidgetTester tester, {
      List<GraphLink> links = const [],
      List<GraphComment> comments = const [],
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: GraphCanvas(
                controller: view,
                autofocus: true,
                selection: selection,
                nodes: [
                  for (final (id, x) in [('a', 100.0), ('b', 400.0)])
                    GraphNode(
                      id: id,
                      rect: Rect.fromLTWH(x, 100, 120, 40),
                      child: Builder(
                        builder: (context) => Listener(
                          onPointerDown: (e) {
                            if (e.buttons & kTertiaryButton != 0) {
                              GraphCanvasScope.maybeOf(context)!.beginLink(id);
                            }
                          },
                          child: ColoredBox(
                            color: Colors.blue,
                            child: Text(id),
                          ),
                        ),
                      ),
                    ),
                ],
                links: links,
                comments: comments,
                onSelect: (ids, {required additive}) {
                  log.add('select ${ids.join(',')}${additive ? ' +' : ''}');
                  selection = additive ? {...selection, ...ids} : ids;
                },
                onMoveNodes: (ids, delta, {required done}) {
                  movedBy = delta;
                  if (done) log.add('moved ${ids.join(',')} by $delta');
                },
                onLink: (from, to) => log.add('link $from→$to'),
                onContextMenu: (graph, global, hit) => log.add('menu $hit'),
                onDoubleTap: (graph, hit) => log.add('double $hit'),
                onDelete: () => log.add('delete'),
                onCopy: () => log.add('copy'),
                onPaste: (at) => log.add('paste'),
                onDuplicate: () => log.add('duplicate'),
                snap: 10,
              ),
            ),
          ),
        ),
      );
    }

    setUp(() {
      view = GraphViewController();
      log = [];
      selection = {};
      movedBy = null;
    });

    testWidgets('places nodes through the view', (tester) async {
      await pump(tester);
      expect(tester.getTopLeft(find.text('a')), const Offset(100, 100));
      view
        ..zoom = 2
        ..pan = const Offset(50, 0);
      await tester.pump();
      // zoom 2 about the origin, then panned 50 across: x = 100·2 + 50.
      expect(tester.getTopLeft(find.text('a')).dx, closeTo(250, 1e-6));
      expect(tester.getSize(find.text('a')).height, greaterThan(0));
    });

    testWidgets('a press selects a node, a drag moves the selection by '
        'snapped steps, as one move when let go', (tester) async {
      await pump(tester);
      await tester.tapAt(const Offset(150, 120));
      expect(log, ['select a']);
      log.clear();
      await pump(tester); // the owner shows its new selection
      final drag = await tester.startGesture(const Offset(150, 120));
      await drag.moveBy(const Offset(23, 7));
      await drag.moveBy(const Offset(0, 1));
      expect(movedBy, const Offset(20, 10));
      await drag.up();
      expect(log, ['moved a by Offset(20.0, 10.0)']);
    });

    testWidgets('dragging the background selects a box of nodes', (
      tester,
    ) async {
      await pump(tester);
      final drag = await tester.startGesture(const Offset(50, 50));
      await drag.moveTo(const Offset(300, 200));
      await tester.pump();
      await drag.up();
      expect(log, ['select a']);
      log.clear();
      await tester.tapAt(const Offset(700, 500));
      expect(log, ['select '], reason: 'a click on nothing clears it');
    });

    testWidgets('a click near a link selects it', (tester) async {
      await pump(
        tester,
        links: const [GraphLink(id: 'a→b', from: 'a', to: 'b')],
      );
      await tester.tapAt(const Offset(300, 121));
      expect(log, ['select a→b']);
    });

    testWidgets('a link begun on a node is made on the node it is let go '
        'over; Esc gives one up', (tester) async {
      await pump(tester);
      final drag = await tester.startGesture(
        const Offset(150, 120),
        buttons: kTertiaryButton,
      );
      await drag.moveTo(const Offset(450, 120));
      await tester.pump();
      await drag.up();
      expect(log, ['link a→b']);
      log.clear();

      final again = await tester.startGesture(
        const Offset(150, 120),
        buttons: kTertiaryButton,
      );
      await again.up();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.tapAt(const Offset(450, 120));
      expect(log.where((l) => l.startsWith('link')), isEmpty);
    });

    testWidgets('right-click asks for a menu on what is under it; a '
        'double-click says what', (tester) async {
      await pump(tester);
      await tester.tapAt(const Offset(150, 120), buttons: kSecondaryButton);
      await tester.tapAt(const Offset(700, 500), buttons: kSecondaryButton);
      expect(log, ['menu a', 'menu null']);
      log.clear();
      await tester.tapAt(const Offset(450, 120));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(const Offset(450, 120));
      expect(log.last, 'double b');
    });

    testWidgets('the wheel zooms at the pointer; a middle drag pans', (
      tester,
    ) async {
      await pump(tester);
      final mouse = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(mouse.hover(const Offset(400, 300)));
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, -200)));
      expect(view.zoom, greaterThan(1));
      final under = view.toGraph(const Offset(400, 300));
      expect(under.dx, closeTo(400, 1e-6), reason: 'zoomed about the pointer');

      final pan = await tester.startGesture(
        const Offset(600, 500),
        buttons: kMiddleMouseButton,
      );
      final before = view.pan;
      await pan.moveBy(const Offset(40, -10));
      await pan.up();
      expect(view.pan - before, const Offset(40, -10));
    });

    testWidgets('keys: Delete, Ctrl+C/V/D, F frames', (tester) async {
      await pump(tester);
      await tester.tapAt(const Offset(150, 120));
      await pump(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(log, ['select a', 'delete', 'copy', 'paste', 'duplicate']);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.pump();
      final a = view.rectToCanvas(const Rect.fromLTWH(100, 100, 120, 40));
      expect(a.center.dx, closeTo(400, 1e-6), reason: 'the selection framed');
    });
  });

  testWidgets('a wire runs from out pin to in pin; going back, it goes '
      'round nodes rather than through them', (tester) async {
    final view = GraphViewController();
    final picked = <Object>[];
    Future<void> pump(GraphLink link) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 600,
            child: GraphCanvas(
              controller: view,
              nodes: [
                for (final (id, x) in [('a', 100.0), ('b', 400.0)])
                  GraphNode(
                    id: id,
                    rect: Rect.fromLTWH(x, 100, 120, 60),
                    inPin: const Offset(10, 20),
                    outPin: const Offset(110, 20),
                    child: const SizedBox(),
                  ),
              ],
              links: [link],
              onSelect: (ids, {required additive}) => picked.addAll(ids),
            ),
          ),
        ),
      ),
    );

    // Out of a's pin at (210, 120), into b's at (410, 120): level.
    await pump(
      const GraphLink(
        id: 'a→b',
        from: 'a',
        to: 'b',
        style: GraphLinkStyle.curved,
      ),
    );
    await tester.tapAt(const Offset(300, 121));
    expect(picked, ['a→b']);
    picked.clear();
    await tester.tapAt(const Offset(300, 131));
    expect(picked, isEmpty, reason: 'not the line between the middles');

    // Out of b's pin at (510, 120), back into a's at (110, 120): out past
    // b's side (538), over both nodes — 18 above their tops at 100, nearer
    // than under their feet — and down left of a (82) into its pin.
    await pump(
      const GraphLink(
        id: 'b→a',
        from: 'b',
        to: 'a',
        style: GraphLinkStyle.curved,
      ),
    );
    await tester.tapAt(const Offset(310, 121));
    expect(picked, isEmpty, reason: 'not through the gap between them');
    await tester.tapAt(const Offset(310, 82));
    expect(picked, ['b→a']);
    picked.clear();
    await tester.tapAt(const Offset(538, 100));
    expect(picked, ['b→a'], reason: 'out past b');
    picked.clear();
    await tester.tapAt(const Offset(82, 100));
    expect(picked, ['b→a'], reason: 'in from left of a');
    picked.clear();
    await tester.tapAt(const Offset(310, 178));
    expect(picked, isEmpty, reason: 'not under them');
  });

  testWidgets('lines of a family tree run square from under the parent, and to '
      'a hanging child down its left', (tester) async {
    final picked = <Object>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 600,
            child: GraphCanvas(
              controller: GraphViewController(),
              nodes: [
                for (final (id, rect) in const [
                  ('top', Rect.fromLTWH(300, 50, 200, 40)),
                  ('child', Rect.fromLTWH(550, 200, 200, 40)),
                  ('hung', Rect.fromLTWH(330, 300, 200, 40)),
                ])
                  GraphNode(id: id, rect: rect, child: const SizedBox()),
              ],
              links: const [
                GraphLink(
                  id: 'a',
                  from: 'top',
                  to: 'child',
                  style: GraphLinkStyle.tree,
                ),
                GraphLink(
                  id: 'b',
                  from: 'top',
                  to: 'hung',
                  style: GraphLinkStyle.hanging,
                ),
              ],
              onSelect: (ids, {required additive}) => picked.addAll(ids),
            ),
          ),
        ),
      ),
    );
    Future<Object?> at(double x, double y) async {
      picked.clear();
      await tester.tapAt(Offset(x, y));
      return picked.singleOrNull;
    }

    // Down from (400, 90), across at 178, into the top of the child at 650.
    expect(await at(400, 130), 'a');
    expect(await at(520, 178), 'a');
    expect(await at(650, 190), 'a');
    expect(await at(500, 130), isNull, reason: 'not straight across');
    // Down from 14 in from the parent's left, in at the child's left.
    expect(await at(314, 200), 'b');
    expect(await at(322, 320), 'b');
    expect(await at(430, 250), isNull);
  });

  testWidgets('a link let go over nothing says where; a node that reaches '
      'past its edge is pressed there', (tester) async {
    final log = <String>[];
    Widget canvas({required bool canAdd}) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 800,
          height: 600,
          child: GraphCanvas(
            controller: GraphViewController(pan: const Offset(100, 0)),
            nodes: [
              GraphNode(
                id: 'a',
                rect: const Rect.fromLTWH(100, 100, 120, 40),
                overhang: 10,
                child: Builder(
                  builder: (context) => Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (_) {
                      log.add('down');
                      GraphCanvasScope.maybeOf(context)!.beginLink('a');
                    },
                  ),
                ),
              ),
            ],
            onLink: (from, to) => log.add('link $from→$to'),
            onLinkToNothing: canAdd
                ? (from, graph, global) => log.add('$from→$graph, $global')
                : null,
          ),
        ),
      ),
    );
    await tester.pumpWidget(canvas(canAdd: true));
    // 6 over the node's top, on the canvas at (200, 100).
    final drag = await tester.startGesture(const Offset(240, 94));
    await drag.moveTo(const Offset(500, 400));
    await tester.pump();
    await drag.up();
    expect(log, ['down', 'a→Offset(400.0, 400.0), Offset(500.0, 400.0)']);
    log.clear();
    await tester.pumpWidget(canvas(canAdd: false));
    final again = await tester.startGesture(const Offset(240, 94));
    await again.moveTo(const Offset(500, 400));
    await again.up();
    expect(log, ['down']);
  });

  testWidgets('the minimap moves the view to where it is pressed', (
    tester,
  ) async {
    final view = GraphViewController()..viewport = const Size(800, 600);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: GraphMinimap(
            controller: view,
            nodes: const {'a': Rect.fromLTWH(0, 0, 100, 40)},
          ),
        ),
      ),
    );
    final before = view.pan;
    await tester.tapAt(
      tester.getBottomRight(find.byType(GraphMinimap)) - const Offset(5, 5),
    );
    expect(view.pan, isNot(before));
  });

  testWidgets('a minimap that hides while every node is on the canvas shows '
      'once one is off it', (tester) async {
    final view = GraphViewController()..viewport = const Size(800, 600);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: GraphMinimap(
            controller: view,
            nodes: const {'a': Rect.fromLTWH(0, 0, 100, 40)},
            hideWhenAllVisible: true,
          ),
        ),
      ),
    );
    final map = find.descendant(
      of: find.byType(GraphMinimap),
      matching: find.byType(CustomPaint),
    );
    expect(map, findsNothing, reason: 'all of it is in view');
    view.pan = const Offset(-500, 0);
    await tester.pump();
    expect(map, findsOneWidget);
  });

  testWidgets('the view controls zoom about the middle, go back to 100% and '
      'frame', (tester) async {
    final view = GraphViewController()..viewport = const Size(800, 600);
    var framed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: GraphViewControls(controller: view, onFrame: () => framed++),
        ),
      ),
    );
    expect(find.text('100%'), findsOneWidget);
    final middle = view.toGraph(const Offset(400, 300));
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pump();
    expect(view.zoom, closeTo(GraphViewControls.step, 1e-9));
    expect(view.toGraph(const Offset(400, 300)), middle);
    expect(find.text('125%'), findsOneWidget);
    await tester.tap(find.text('125%'));
    await tester.pump();
    expect(view.zoom, closeTo(1, 1e-9));
    await tester.tap(find.byTooltip('Frame everything (A)'));
    expect(framed, 1);
  });

  testWidgets('the breadcrumb goes back up, but not to where it is', (
    tester,
  ) async {
    final taps = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: GraphBreadcrumb(
          crumbs: const ['Base Layer', 'Locomotion', 'Air'],
          onTap: taps.add,
        ),
      ),
    );
    await tester.tap(find.text('Base Layer'));
    await tester.tap(find.text('Air'));
    expect(taps, [0]);
  });
}
