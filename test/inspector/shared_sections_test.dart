// Several entities edited at once: what they share is shown, an edit is
// made on each — what was edited, not the rest — and is one undo step.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_editor_core/host.dart';
import 'package:just_editor_core/src/inspector/field_carry.dart';
import 'package:just_game_engine/just_game_engine.dart';

import '../support/memory_settings_store.dart';

void main() {
  late EditorScope scope;

  setUp(() {
    scope = EditorScope(
      world: World(extensions: [BuiltInComponents.extension])..initialize(),
      settingsStore: MemorySettingsStore(),
    );
    addTearDown(scope.dispose);
  });

  Entity node(String name, double x, double y, [List<Component>? more]) =>
      scope.world.createEntityWithComponents([
        TransformComponent()..position.setValues(x, y, 0),
        ...?more,
      ], name: name);

  Future<void> show(WidgetTester tester, List<Entity> entities) async {
    tester.view
      ..physicalSize = const Size(800, 3000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: ListenableBuilder(
              listenable: Listenable.merge([scope.sceneState.revision]),
              builder: (context, _) => ListView(
                children: [
                  ...buildSharedSections(
                    entities: entities,
                    sceneState: scope.sceneState,
                    scope: scope,
                  ),
                  AddComponentPicker(
                    entity: entities.first,
                    others: entities.sublist(1),
                    sceneState: scope.sceneState,
                    scope: scope,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  List<double> ys(List<Entity> of) => [
    for (final e in of) e.getComponent<TransformComponent>()!.position.y,
  ];

  testWidgets('a field they differ in is marked, and the mark gives the '
      'first one\'s to all', (tester) async {
    final all = [node('A', 1, 10), node('B', 1, 20)];
    await show(tester, all);

    final mark = find.byIcon(Icons.call_split_rounded);
    expect(mark, findsOneWidget);
    await tester.tap(mark);
    await tester.pumpAndSettle();

    expect(ys(all), [10, 10]);
    expect(mark, findsNothing);
    scope.history.undo();
    await tester.pumpAndSettle();
    expect(ys(all), [10, 20]);
    expect(mark, findsOneWidget);
  });

  testWidgets('what only some have is named, and removing takes it from all', (
    tester,
  ) async {
    final all = [
      node('A', 0, 0, [VelocityComponent(), HealthComponent(maxHealth: 5)]),
      node('B', 0, 0, [VelocityComponent()]),
    ];
    await show(tester, all);

    expect(find.textContaining('Not on all of them: Health'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove Velocity (undo brings it back)'));
    await tester.pumpAndSettle();
    expect(all.any((e) => e.hasComponent<VelocityComponent>()), isFalse);
    scope.history.undo();
    expect(all.every((e) => e.hasComponent<VelocityComponent>()), isTrue);
  });

  testWidgets('a component is added to those that have none', (tester) async {
    final mine = HealthComponent(maxHealth: 7);
    final all = [
      node('A', 0, 0, [mine]),
      node('B', 0, 0),
      node('C', 0, 0),
    ];
    await show(tester, all);

    await tester.tap(find.text('Add Component'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'health');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(all.every((e) => e.hasComponent<HealthComponent>()), isTrue);
    expect(identical(all[0].getComponent<HealthComponent>(), mine), isTrue);
    expect(scope.history.undoDepth, 1);
    scope.history.undo();
    expect(
      [for (final e in all) e.hasComponent<HealthComponent>()],
      [true, false, false],
    );
  });

  test('an edit carried over is what was edited, and nothing else', () {
    expect(carryEdit({'x': 1, 'y': 2}, {'x': 5, 'y': 2}, {'x': 8, 'y': 9}), {
      'x': 5,
      'y': 9,
    });
    expect(carryEdit(1, 2, 7), 2);
    // Another shape: whole.
    expect(carryEdit({'r': 1}, {'r': 2}, {'w': 3, 'h': 4}), {'r': 2});
    // Tags have no order: one added, one taken off.
    expect(carryEdit(['a', 'b'], ['b', 'c'], ['a', 'd'], asTags: true), [
      'd',
      'c',
    ]);
  });
}
