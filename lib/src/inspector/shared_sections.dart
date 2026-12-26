/// The inspector for several entities at once: a card per component they
/// all have, each edit made on every one of them and undone as one step.
library;

import 'package:flutter/material.dart';
import 'package:just_game_engine/just_game_engine.dart' as jge;

import '../history/entity_commands.dart';
import '../history/scope_history.dart';
import '../look/look.dart';
import '../scene/editor_scene_state.dart';
import '../scene/scope_scene.dart';
import '../scene/unknown_types_component.dart';
import '../scope/editor_scope.dart';
import 'component_reorder.dart' show isPinnedComponent;
import 'definition_section.dart';

/// One inspector section per component all of [entities] have, the first's
/// values shown — a field the others have another value of is marked — and
/// every edit made on all of them. An edit changes what was edited alone:
/// a new X leaves each its own Y.
///
/// Two that hold different things in one place — a circle and a rectangle —
/// share neither. Who is whose parent is each entity's own, and not shown.
/// What only some of them have is named under the cards. [hidden] leaves
/// out components of those types.
List<Widget> buildSharedSections({
  required List<jge.Entity> entities,
  required EditorSceneState sceneState,
  required EditorScope scope,
  Set<Type> hidden = const {},
}) {
  if (entities.isEmpty) return const [];
  final first = entities.first, rest = entities.skip(1).toList();
  final left = {...hidden, jge.ParentComponent, jge.ChildrenComponent};
  final cards = <Widget>[];
  final shared = <Type>{};
  for (final component in [
    ...first.components.where((c) => isPinnedComponent(c.componentType)),
    ...first.components.where((c) => !isPinnedComponent(c.componentType)),
  ]) {
    if (left.contains(component.runtimeType) ||
        component is UnknownTypesComponent) {
      continue;
    }
    final definition = scope.definitionForInspector(component);
    if (definition == null) continue;
    final others = [
      for (final entity in rest)
        if (entity.getComponentByType(component.componentType) case final c?
            when scope.definitionForInspector(c)?.type == definition.type)
          (entity: entity, component: c),
    ];
    if (others.length != rest.length) continue;
    shared.add(component.componentType);
    cards.add(
      DefinitionSection(
        key: ValueKey(component.componentType),
        entity: first,
        others: others,
        component: component,
        definition: definition,
        scope: scope,
        sceneState: sceneState,
        showAccessories: false,
        onDelete: () => scope.history.push(
          CompositeCommand(
            label:
                'Remove ${definition.hints.name ?? definition.type} '
                'from ${entities.length} entities',
            commands: [
              for (final (:entity, component: c) in [
                (entity: first, component: component),
                ...others,
              ])
                RemoveComponentCommand(
                  entity: entity,
                  component: c,
                  sceneState: sceneState,
                ),
            ],
          ),
        ),
        onChanged: () => sceneState
          ..markDirty()
          ..refresh(),
      ),
    );
  }
  // By name, how many have each that isn't shared.
  final some = <String, int>{};
  for (final entity in entities) {
    for (final c in entity.components) {
      if (left.contains(c.runtimeType) || shared.contains(c.componentType)) {
        continue;
      }
      final definition = scope.definitionForInspector(c);
      if (definition == null) continue;
      final name = definition.hints.name ?? definition.type;
      some[name] = (some[name] ?? 0) + 1;
    }
  }
  return [
    ...cards,
    if (some.isNotEmpty)
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Text(
          'Not on all of them: '
          '${[for (final MapEntry(:key, :value) in some.entries) '$key ($value)'].join(', ')}',
          style: TextStyle(
            color: EditorTheme.textMuted,
            fontSize: EditorMetrics.fontLabel,
          ),
        ),
      ),
  ];
}
