// The window for one file's import settings: an edit is an undo step,
// nothing is written until Save, and closing never loses what isn't.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_editor_core/host.dart';
import 'package:just_game_engine/just_game_engine.dart' show World;

void main() {
  late List<String> written, told;
  late int closed;
  Object? refuse;

  Future<ImportSettingsWindowState<String>> open(
    WidgetTester tester, {
    bool isWritable = true,
  }) async {
    written = [];
    told = [];
    closed = 0;
    refuse = null;
    final scope = EditorScope(world: World()..initialize(), modules: const []);
    addTearDown(scope.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ImportSettingsWindow<String>(
            workspace: WorkspaceContext(
              scope: scope,
              path: 'assets/a.png',
              onClose: () => closed++,
            ),
            icon: Icons.tune_rounded,
            title: 'Picture',
            path: 'assets/a.png',
            saved: 'plain',
            isWritable: isWritable,
            onSave: (settings) async {
              if (refuse case final error?) throw error;
              written.add(settings);
            },
            onChanged: told.add,
            panel: (context, settings, edit) => [
              TextButton(
                onPressed: () => edit('$settings+'),
                child: const Text('more'),
              ),
            ],
            preview: (context, settings) => Text('seen: $settings'),
          ),
        ),
      ),
    );
    return tester.state(find.byType(ImportSettingsWindow<String>));
  }

  testWidgets('an edit is a step to undo, and Save writes', (tester) async {
    final state = await open(tester);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('more'));
      await tester.pump();
    }
    expect(find.text('seen: plain++'), findsOneWidget);
    state.undo();
    await tester.pump();
    expect(find.text('seen: plain+'), findsOneWidget);
    expect(told, ['plain+', 'plain++', 'plain+']);
    expect(state.dirty, isTrue);
    expect(written, isEmpty);
    expect(await state.save(), isTrue);
    expect(state.dirty, isFalse);
    expect(written, ['plain+']);
    state.undo();
    expect(state.dirty, isTrue, reason: 'back before what was saved');
    state
      ..redo()
      ..edit('other')
      ..redo();
    expect(state.settings, 'other');
  });

  testWidgets('one that is not written stays, and says why', (tester) async {
    final state = await open(tester)
      ..edit('new');
    refuse = StateError('disk full');
    expect(await state.save(), isFalse);
    await tester.pump();
    expect(state.dirty, isTrue);
    expect(find.textContaining('disk full'), findsOneWidget);
  });

  testWidgets('closing asks about unsaved settings, and only '
      'then', (tester) async {
    final state = await open(tester);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(closed, 1);
    state.edit('new');
    await tester.pump();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(closed, 1);
    expect(written, isEmpty);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(closed, 2);
    expect(written, ['new']);
  });

  testWidgets("a package's file is shown and never saved", (tester) async {
    final state = await open(tester, isWritable: false)
      ..edit('new');
    await tester.pump();
    expect(state.dirty, isFalse);
    expect(await state.save(), isFalse);
    expect(written, isEmpty);
    expect(find.textContaining("A package's file"), findsOneWidget);
  });
}
