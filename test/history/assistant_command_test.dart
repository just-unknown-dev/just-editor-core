// An assistant's edit is a step of its own in the author's history, with the
// assistant's name on it.

import 'package:flutter_test/flutter_test.dart';
import 'package:just_editor_core/host.dart';
import 'package:just_game_engine/just_game_engine.dart';

import '../support/memory_settings_store.dart';

class _Rules extends EditorModule {
  _Rules(this.id, this.rules);

  @override
  final String id;

  @override
  String get name => id;

  final AssistantRules? rules;

  @override
  AssistantRules? get assistantRules => rules;
}

void main() {
  late EditorScope scope;
  late HealthComponent health;

  setUp(() {
    scope = EditorScope(
      world: World(extensions: [BuiltInComponents.extension])..initialize(),
      settingsStore: MemorySettingsStore(),
      modules: [
        _Rules('quiet', null),
        _Rules('desert', const AssistantRules(name: 'Desert')),
      ],
    );
    health = HealthComponent(maxHealth: 3);
    final entity = scope.world.createEntityWithComponents([
      health,
    ], name: 'Knight');
    scope.sceneState
      ..openScene(EditorScene(name: 'test'))
      ..registerEntity(entity)
      ..markClean();
  });
  tearDown(() => scope.dispose());

  test('an edit taken is applied and not yet recorded', () {
    final edit = ComponentEdit.begin(scope, health);
    health.maxHealth = 9;
    final command = edit.take('Heal')!;
    expect(command.label, 'Heal');
    expect(scope.history.undoDepth, 0);
    expect(scope.sceneState.isDirty.value, isFalse);
    command.undo();
    expect(health.maxHealth, 3);
  });

  test('nothing changed is nothing to take', () {
    expect(ComponentEdit.begin(scope, health).take('Heal'), isNull);
  });

  test('its step says who made it, and is undone like any other', () {
    final edit = ComponentEdit.begin(scope, health);
    health.maxHealth = 9;
    scope.history.pushApplied(
      AssistantCommand(by: 'Claude Code', command: edit.take('Heal')!),
    );
    expect(scope.history.nextUndoLabel.value, 'Heal (Claude Code)');
    scope.history.undo();
    expect(health.maxHealth, 3);
    scope.history.redo();
    expect(health.maxHealth, 9);
  });

  test("the scope has the rules of the modules' games, and no others", () {
    expect([for (final r in scope.assistantRules) r.name], ['Desert']);
  });
}
