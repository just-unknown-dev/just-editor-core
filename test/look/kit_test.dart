// The editor's kit: what every panel is built from keeps its promises — a
// target never under 24 px, a toolbar that never spills over its edge, a
// field that keeps what was typed exactly once.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_editor_core/graph.dart';
import 'package:just_editor_core/host.dart';

Widget _host(Widget child, {double width = 400}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: SizedBox(width: width, child: child),
    ),
  ),
);

void main() {
  testWidgets('a toolbar narrower than what is in it scrolls, not spills', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        EditorToolbar(
          children: [
            for (var i = 0; i < 12; i++)
              EditorIconButton(
                icon: Icons.star,
                tooltip: 'Star $i',
                onTap: () {},
              ),
            const Spacer(),
            const Text('end'),
          ],
        ),
        width: 120,
      ),
    );
    expect(tester.takeException(), isNull, reason: 'no overflow');
    expect(find.byType(SingleChildScrollView), findsOneWidget);
  });

  testWidgets('wide enough, a Spacer in a toolbar still pushes right', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        EditorToolbar(
          children: [
            EditorIconButton(icon: Icons.star, tooltip: 'Star', onTap: () {}),
            const Spacer(),
            const Text('end'),
          ],
        ),
        width: 400,
      ),
    );
    final bar = tester.getRect(find.byType(EditorToolbar));
    final end = tester.getRect(find.text('end'));
    expect(bar.right - end.right, lessThan(12), reason: 'at the right edge');
  });

  testWidgets('an icon button is never a smaller target than 24 px', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        EditorIconButton(
          icon: Icons.close,
          tooltip: 'Close',
          shortcut: 'Esc',
          onTap: () {},
        ),
      ),
    );
    final size = tester.getSize(
      find
          .descendant(
            of: find.byType(EditorIconButton),
            matching: find.byType(SizedBox),
          )
          .first,
    );
    expect(size.width, greaterThanOrEqualTo(24));
    expect(find.byTooltip('Close  (Esc)'), findsOneWidget);
  });

  testWidgets('a disabled icon button says so by its colour', (tester) async {
    await tester.pumpWidget(
      _host(
        const EditorIconButton(icon: Icons.undo, tooltip: 'Undo', onTap: null),
      ),
    );
    final icon = tester.widget<Icon>(find.byIcon(Icons.undo));
    expect(icon.color!.a, lessThan(0.5));
  });

  testWidgets('a commit field keeps what was typed once: Enter, then the '
      'focus leaving, is one change', (tester) async {
    final kept = <String>[];
    await tester.pumpWidget(
      _host(
        Column(
          children: [
            CommitTextField(value: 'a', onCommit: kept.add),
            const TextField(),
          ],
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).first, 'b');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.tap(find.byType(TextField).last);
    await tester.pump();
    expect(kept, ['b']);
  });

  testWidgets('a commit field left untouched shows a value changed while it '
      'had the focus', (tester) async {
    final kept = <String>[];
    var value = 'a';
    late StateSetter set;
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, setState) {
            set = setState;
            return Column(
              children: [
                CommitTextField(value: value, onCommit: kept.add),
                const TextField(),
              ],
            );
          },
        ),
      ),
    );
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    // An undo while the field has the keyboard.
    set(() => value = 'b');
    await tester.pump();
    await tester.tap(find.byType(TextField).last);
    await tester.pump();
    await tester.pump();
    expect(find.text('b'), findsOneWidget);
    expect(kept, isEmpty, reason: 'nothing was typed');
  });

  testWidgets('a click away from a field gives a workspace its keys back', (
    tester,
  ) async {
    final heard = <LogicalKeyboardKey>[];
    await tester.pumpWidget(
      _host(
        WorkspaceKeyScope(
          onKey: (event) {
            if (event is KeyDownEvent) heard.add(event.logicalKey);
            return KeyEventResult.handled;
          },
          child: Column(
            children: [
              CommitTextField(value: 'name', onCommit: (_) {}),
              const ColoredBox(
                key: ValueKey('canvas'),
                color: Color(0x00000000),
                child: SizedBox(width: 300, height: 200),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    expect(heard, isEmpty, reason: 'typing: Delete is the field\'s');

    await tester.tap(find.byKey(const ValueKey('canvas')));
    await tester.pump();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    expect(heard, [LogicalKeyboardKey.delete]);
  });

  testWidgets('a canvas pressed in a workspace keeps the keys it uses', (
    tester,
  ) async {
    final heard = <LogicalKeyboardKey>[];
    var deleted = 0;
    await tester.pumpWidget(
      _host(
        WorkspaceKeyScope(
          onKey: (event) {
            if (event is KeyDownEvent) heard.add(event.logicalKey);
            return KeyEventResult.handled;
          },
          child: Column(
            children: [
              SizedBox(
                height: 200,
                child: GraphCanvas(
                  controller: GraphViewController(),
                  nodes: const [
                    GraphNode(
                      id: 'a',
                      rect: Rect.fromLTWH(20, 20, 80, 40),
                      child: SizedBox.expand(key: ValueKey('node')),
                    ),
                  ],
                  onDelete: () => deleted++,
                ),
              ),
              const ColoredBox(
                key: ValueKey('elsewhere'),
                color: Color(0x00000000),
                child: SizedBox(width: 300, height: 50),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('node')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    expect(deleted, 1);
    expect(heard, isEmpty);
    // What it has no use for reaches the workspace.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    expect(heard, [LogicalKeyboardKey.keyQ]);

    // A press elsewhere hands the keyboard back.
    await tester.tap(find.byKey(const ValueKey('elsewhere')));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    expect(deleted, 1);
    expect(heard, [LogicalKeyboardKey.keyQ, LogicalKeyboardKey.delete]);
  });

  testWidgets('a toggle switches, and says what it switches', (tester) async {
    var on = false;
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, setState) => EditorToggle(
            value: on,
            label: 'Snap',
            onChanged: (v) => setState(() => on = v),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(EditorToggle));
    await tester.pump();
    expect(on, isTrue);
    expect(find.bySemanticsLabel('Snap'), findsOneWidget);
  });
}
