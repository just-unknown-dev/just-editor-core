import '../scene/scene_mode_filters.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:just_game_engine/just_game_engine.dart' as jge;

import '../look/look.dart';
import 'package:just_signals/just_signals.dart';
import '../scope/editor_scope.dart';
import '../scene/unknown_types_component.dart';
import '../scene/editor_scene_state.dart';
import '../history/entity_commands.dart';
import '../history/editor_history.dart';
import 'component_extras.dart';
import 'component_reorder.dart';
import 'field_carry.dart';
import 'field_editor.dart';
import 'rows/number_field_rows.dart';
import 'live_preview.dart';
import '../history/scope_history.dart';
import '../scene/scope_scene.dart';
import 'inspector_contributions.dart';
import 'scope_inspector.dart';

/// One inspector section per component on [entity], built from each
/// component's definition. A component with no definition is not shown: it
/// cannot be saved either. The exception is
/// what the file named but nothing could read, which is shown — read-only —
/// because it *is* saved.
///
/// [history] and [world] are the scene's unless given: a workspace editing
/// a document of its own (a screen) passes its own, with the [sceneState]
/// it keeps for it, so its edits undo there and never mark the scene dirty.
/// Only the scene's entities can be keyed on a timeline.
///
/// [hidden] leaves out components of those types, for a workspace whose
/// own panels already show them — a screen's links, in its hierarchy.
List<Widget> buildComponentSections({
  required jge.Entity entity,
  required EditorSceneState sceneState,
  required EditorScope scope,
  EditorHistory? history,
  jge.World? world,
  Set<Type> hidden = const {},
}) {
  final ownDocument = history != null;
  final undo = history ?? scope.history;
  // In the entity's order — rearranged by dragging a card or from its ⋮
  // menu, and saved so — with Transform always first.
  final components = entity.components.toList();
  final ordered = [
    for (final c in components)
      if (isPinnedComponent(c.componentType)) c,
    for (final c in components)
      if (!isPinnedComponent(c.componentType)) c,
  ];
  String titleOf(jge.ComponentDefinition d) => d.hints.name ?? d.type;
  final titles = <Type, String>{
    for (final c in ordered)
      if (scope.definitionForInspector(c) case final d?)
        c.componentType: titleOf(d),
  };
  // The cards that move, in the order shown: what a move is measured by.
  final shown = [
    for (final c in ordered)
      if (!hidden.contains(c.runtimeType) &&
          c is! UnknownTypesComponent &&
          !isPinnedComponent(c.componentType) &&
          titles.containsKey(c.componentType))
        c.componentType,
  ];
  void move(Type type, {Type? before, Type? after}) {
    final now = reorderedTypes(entity, type, before: before, after: after);
    if (now == null) return;
    undo.push(
      ReorderComponentsCommand(
        entity: entity,
        before: entity.componentTypes,
        after: now,
        sceneState: sceneState,
        label: 'Move ${titles[type] ?? 'component'}',
      ),
    );
  }

  return [
    for (final component in ordered)
      if (hidden.contains(component.runtimeType))
        const SizedBox.shrink()
      else if (component is UnknownTypesComponent)
        UnknownTypesCard(component: component)
      else if (scope.definitionForInspector(component) case final definition?)
        // Keyed by type, so a card that moves keeps its own fields' state.
        ComponentDropZone(
          key: ValueKey(component.componentType),
          entity: entity,
          type: component.componentType,
          onDrop: (dragged, {required above}) => above
              ? move(dragged, before: component.componentType)
              : move(dragged, after: component.componentType),
          child: DefinitionSection(
            entity: entity,
            component: component,
            definition: definition,
            scope: scope,
            history: undo,
            sceneState: sceneState,
            world: world,
            showAccessories: !ownDocument,
            placement: isPinnedComponent(component.componentType)
                ? null
                : ComponentPlacement(
                    entity: entity,
                    type: component.componentType,
                    title: titleOf(definition),
                    shown: shown,
                    move: move,
                  ),
            // Through the history, so a removed component comes back on
            // undo with every value it had, in its place.
            onDelete: () => undo.push(
              RemoveComponentCommand(
                entity: entity,
                component: component,
                sceneState: sceneState,
              ),
            ),
            onChanged: () {
              sceneState.markDirty();
              // Before the refresh, so what is drawn is what was keyed.
              if (!ownDocument) {
                for (final accessory in scope.fieldAccessories) {
                  accessory.onEdited?.call(scope);
                }
              }
              sceneState.refresh();
            },
          ),
        ),
  ];
}

/// What a scene named that nothing registered can read: listed, not
/// editable, and saved back exactly as it came.
class UnknownTypesCard extends StatelessWidget {
  const UnknownTypesCard({super.key, required this.component});

  /// What the scene held that nothing could read; the card's title lists
  /// its [UnknownTypesComponent.types].
  final UnknownTypesComponent component;

  @override
  Widget build(BuildContext context) => EditorCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.help_outline,
              size: EditorMetrics.iconSm,
              color: EditorTheme.warning,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                component.types.join(', '),
                style: TextStyle(
                  color: EditorTheme.textPrimary,
                  fontSize: EditorMetrics.fontBody,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Nothing registered can read this. It is kept and saved as it '
          'was; register what defines it to edit it here.',
          style: TextStyle(
            color: EditorTheme.textMuted,
            fontSize: EditorMetrics.fontLabel,
          ),
        ),
      ],
    ),
  );
}

/// The inspector for one component: header from its hints, a control per
/// field from the scope's editors, and whatever extras the editor adds.
class DefinitionSection extends StatelessWidget {
  const DefinitionSection({
    super.key,
    required this.component,
    required this.definition,
    required this.scope,
    required this.onDelete,
    required this.onChanged,
    this.entity,
    this.others = const [],
    this.history,
    this.sceneState,
    this.world,
    this.showAccessories = true,
    this.placement,
  });

  /// Whose component this is; with it, fields get a timeline key button.
  final jge.Entity? entity;

  /// The same component of the other entities selected with [entity]: an
  /// edit is made on each of them too, and a field they have another value
  /// of is marked. What modules add to the card — its actions, sections of
  /// their own — works on one component, and is left out.
  final List<({jge.Entity entity, jge.Component component})> others;

  /// Its place among the entity's components: with it, the header has a
  /// grip to drag the card by and a ⋮ menu to move it. Null for a card
  /// that stays where it is — Transform, first.
  final ComponentPlacement? placement;

  /// Where edits are recorded, the scene's unless given.
  final EditorHistory? history;

  /// What an edit refreshes, the scene's unless given.
  final EditorSceneState? sceneState;

  /// Where names are offered from, the scene's world unless given.
  final jge.World? world;

  /// Whether the modules' [FieldAccessory]s show beside the fields — the
  /// timeline's key button among them: only the scene's entities can be
  /// keyed.
  final bool showAccessories;

  /// The component edited: its fields are read from it and written to it.
  final jge.Component component;

  /// How [component] is described: its type id, its fields, and the hints
  /// the card is drawn from.
  final jge.ComponentDefinition definition;

  /// The editor the card belongs to: field editors, extras, accessories,
  /// which cards and groups are folded, and the history and scene state
  /// used when none are given.
  final EditorScope scope;

  /// Removes the component: the header's × runs it, shown only when
  /// [hints] say the component is deletable.
  final VoidCallback onDelete;

  /// Called after a field edit has been recorded and after an
  /// [InspectorAction] has run: what marks the document unsaved and
  /// redraws it.
  final VoidCallback onChanged;

  /// The definition's inspector hints: name, icon, accent, description,
  /// field hints, groups and shared rows.
  jge.ComponentHints get hints => definition.hints;

  /// What the editor adds to this type's card — header actions, a section
  /// under the fields, field editors, a folded summary — or null for none.
  ComponentEditorExtras? get extras => scope.extras.forType(definition.type);

  @override
  Widget build(BuildContext context) => Listener(
    // A press anywhere in the card starts a new edit: two separate changes
    // of one field are two undo steps, while one drag stays one.
    onPointerDown: (_) => (history ?? scope.history).breakMerge(),
    child: SignalBuilder<Set<String>>(
      signal: scope.chrome.collapsedComponents,
      builder: (context, collapsed, _) => SignalBuilder<Set<String>>(
        // Which groups are open: a fold redraws the card.
        signal: scope.chrome.flippedGroups,
        builder: (context, _, _) =>
            _card(context, collapsed.contains(definition.type)),
      ),
    ),
  );

  Widget _card(BuildContext context, bool collapsed) {
    final accent = hints.accentColor;
    final alone = others.isEmpty;
    final actions = alone
        ? extras?.actions ?? const <InspectorAction>[]
        : const <InspectorAction>[];
    final section = alone ? extras?.section : null;
    final summary = collapsed && alone
        ? extras?.summary?.call(component)
        : null;
    final title = hints.name ?? definition.type;
    return Container(
      decoration: BoxDecoration(
        color: EditorTheme.dialogBg,
        borderRadius: BorderRadius.circular(EditorMetrics.radiusMd),
        border: Border.all(
          color: EditorTheme.borderStrong.withValues(alpha: 0.5),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            decoration: BoxDecoration(
              border: accent != null
                  ? Border(left: BorderSide(color: accent, width: 3))
                  : null,
            ),
            padding: const EdgeInsets.fromLTRB(2, 2, 4, 2),
            child: Row(
              children: [
                if (placement case final place?)
                  ComponentDragGrip(placement: place),
                // Folds the card to this line — on every entity, so a
                // component read once and left alone stays out of the way.
                EditorIconButton(
                  icon: collapsed
                      ? Icons.chevron_right_rounded
                      : Icons.expand_more_rounded,
                  tooltip: collapsed ? 'Show $title' : 'Fold $title',
                  onTap: () => scope.chrome.toggleCollapsed(definition.type),
                ),
                if (hints.icon != null) ...[
                  Icon(
                    hints.icon,
                    size: 13,
                    color: accent ?? EditorTheme.primaryMutedLight,
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: title,
                          style: TextStyle(
                            color: EditorTheme.primaryMutedLight,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.5,
                          ),
                        ),
                        // Folded, what matters about it, on the same line.
                        if (summary != null && summary.isNotEmpty)
                          TextSpan(
                            text: '   $summary',
                            style: TextStyle(
                              color: EditorTheme.textMuted,
                              fontSize: 10,
                            ),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                for (final action in actions)
                  EditorIconButton(
                    icon: action.icon ?? Icons.bolt,
                    tooltip: action.label,
                    onTap: () async {
                      await action.run(context, component);
                      onChanged();
                    },
                  ),
                if (placement case final place?)
                  ComponentPlaceMenu(placement: place),
                if (hints.deletable)
                  EditorIconButton(
                    icon: Icons.close,
                    tooltip: 'Remove $title (undo brings it back)',
                    onTap: onDelete,
                  ),
              ],
            ),
          ),
          if (!collapsed) ...[
            Divider(height: 1, color: EditorTheme.border),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (hints.description case final d? when d.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        d,
                        style: TextStyle(
                          color: EditorTheme.textMuted,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ..._fieldWidgets(context),
                  if (section != null) ...[
                    const SizedBox(height: 8),
                    section(context, component),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  bool _shown(jge.FieldDefinition f) {
    final hint = hints.fields[f.name];
    if (hint == null) return true;
    final mode = sceneState?.editingMode ?? jge.SceneMode.twoD;
    return hint.visible &&
        SceneModeFilters.fieldShown(hint, mode) &&
        (hint.visibleWhen?.call(component) ?? true);
  }

  /// Ungrouped fields first, then each hinted group under a header that
  /// folds it. Names a group lists that the definition lacks are ignored;
  /// a group none of whose fields is shown is left out, header and all.
  List<Widget> _fieldWidgets(BuildContext context) {
    final byName = {for (final f in definition.fields) f.name: f};
    final groups = hints.fieldGroups ?? const <String, List<String>>{};
    final grouped = {for (final names in groups.values) ...names};
    final loose = [
      for (final f in definition.fields)
        if (!grouped.contains(f.name) && _shown(f)) f,
    ];
    final out = <Widget>[..._rows(loose)];
    for (final entry in groups.entries) {
      final fields = [
        for (final n in entry.value)
          if (byName[n] case final f? when _shown(f)) f,
      ];
      if (fields.isEmpty) continue;
      if (out.isNotEmpty) out.add(const SizedBox(height: 6));
      final folded = scope.chrome.isGroupFolded(
        definition.type,
        entry.key,
        startsFolded: hints.foldedGroups.contains(entry.key),
      );
      out.add(_groupHeader(entry.key, folded, fields.length));
      if (folded) continue;
      if (extras?.groupLeading[entry.key] case final leading?
          when others.isEmpty) {
        out.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: leading(context, component),
          ),
        );
      }
      out.addAll(_rows(fields));
    }
    if (out.isEmpty) {
      out.add(
        Text(
          'No visible properties',
          style: TextStyle(color: EditorTheme.textMuted, fontSize: 11),
        ),
      );
    }
    return out;
  }

  /// A group's title, which folds and opens it; folded, it says how many
  /// settings are inside.
  Widget _groupHeader(String name, bool folded, int count) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: InkWell(
      onTap: () => scope.chrome.toggleGroup(definition.type, name),
      borderRadius: BorderRadius.circular(3),
      child: Row(
        children: [
          Icon(
            folded ? Icons.chevron_right_rounded : Icons.expand_more_rounded,
            size: 12,
            color: EditorTheme.primaryMuted,
          ),
          const SizedBox(width: 2),
          Text(
            name.toUpperCase(),
            style: TextStyle(
              color: EditorTheme.primaryMuted,
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          if (folded) ...[
            const SizedBox(width: 6),
            Text(
              '$count',
              style: TextStyle(color: EditorTheme.textMuted, fontSize: 9),
            ),
          ],
        ],
      ),
    ),
  );

  /// One row per field — except fields a [jge.FieldRowHint] gathers, which
  /// share the row where the first of them would be.
  List<Widget> _rows(List<jge.FieldDefinition> fields) {
    final out = <Widget>[];
    final done = <String>{};
    for (final field in fields) {
      if (done.contains(field.name)) continue;
      final together = _rowMates(field, fields);
      done.addAll([for (final f in together.$2) f.name]);
      final description = together.$1 == null
          ? hints.fields[field.name]?.description
          : null;
      Widget row = together.$1 == null
          ? _row(field)
          : _sharedRow(together.$1!, together.$2);
      // What the setting does, on a hover that lingers.
      if (description != null && description.isNotEmpty) {
        row = Tooltip(
          message: description,
          waitDuration: const Duration(milliseconds: 700),
          child: row,
        );
      }
      out.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: others.isEmpty
              ? _withAccessories(row, together.$2)
              : _withMark(row, together.$2),
        ),
      );
    }
    return out;
  }

  /// [row] with a mark after it when the entities edited together don't all
  /// have the same in [fields]. A press on it gives the first's to all.
  Widget _withMark(Widget row, List<jge.FieldDefinition> fields) {
    final differ = [
      for (final field in fields)
        if (field.write != null && _differs(field)) field,
    ];
    if (differ.isEmpty) return row;
    final whose = entity?.name ?? 'the first';
    return Row(
      children: [
        Expanded(child: row),
        EditorIconButton(
          icon: Icons.call_split_rounded,
          color: EditorTheme.warning,
          tooltip:
              'They differ here; this is $whose\'s. '
              'Press to give it to all ${others.length + 1}.',
          onTap: () {
            (history ?? scope.history).breakMerge();
            for (final field in differ) {
              final value = _savedValue(field, field.read(component));
              if (!value.ok) continue;
              _record(field, [
                for (final other in others)
                  _command(
                    field,
                    other.entity,
                    other.component,
                    _savedValue(field, field.read(other.component)).json,
                    value.json,
                  ),
              ]);
            }
            onChanged();
          },
        ),
      ],
    );
  }

  /// Whether any of [others] has another value of [field].
  bool _differs(jge.FieldDefinition field) {
    final mine = field.read(component);
    ({bool ok, Object? json})? saved;
    for (final other in others) {
      final theirs = field.read(other.component);
      // Told apart as saved, where they aren't plainly the same.
      if (identical(mine, theirs) || mine == theirs) continue;
      saved ??= _savedValue(field, mine);
      final its = _savedValue(field, theirs);
      if (saved.ok != its.ok || !sameSaved(saved.json, its.json)) return true;
    }
    return false;
  }

  /// Records an edit of [field] made of [parts], on one or on several.
  void _record(jge.FieldDefinition field, List<ComponentFieldCommand> parts) =>
      (history ?? scope.history).push(
        parts.length == 1 && others.isEmpty
            ? parts.single
            : SharedFieldCommand(label: parts.first.label, parts: parts),
      );

  /// The edit of [field] on [on]'s component [of], as saved.
  ComponentFieldCommand _command(
    jge.FieldDefinition field,
    jge.Entity? on,
    jge.Component of,
    Object? before,
    Object? after,
  ) => ComponentFieldCommand(
    label: _labelOf(field),
    component: of,
    // What keeps two fields with one label two undo steps.
    field: field.name,
    entity: on,
    write: (c, v) => field.decodeInto(c, v),
    before: before,
    after: after,
    // The state this section edits, not always the scene's: the refresh on
    // undo has to reach whoever shows it.
    sceneState: sceneState ?? scope.sceneState,
  );

  /// What an undo step of [field] is called.
  String _labelOf(jge.FieldDefinition field) {
    final name = _editedName(
      field,
      hints.fields[field.name] ?? const jge.FieldHint(),
    );
    return others.isEmpty
        ? 'Change $name'
        : 'Change $name of ${others.length + 1} entities';
  }

  /// What each of [others] has in [field] when the edit that takes it from
  /// [before] to [after] here is made on them too, all as saved.
  List<Object?> _carried(
    jge.FieldDefinition field,
    Object? before,
    Object? after,
  ) => [
    for (final other in others)
      carryEdit(
        before,
        after,
        _savedValue(field, field.read(other.component)).json,
        asTags: isTagList(field),
      ),
  ];

  /// [row] with what the modules' [FieldAccessory]s put after it for
  /// [fields] — the timeline's key button, while a timeline is open that
  /// could animate them on this entity.
  Widget _withAccessories(Widget row, List<jge.FieldDefinition> fields) {
    final owner = entity;
    if (owner == null || !showAccessories) return row;
    final context = FieldAccessoryContext(
      scope: scope,
      entity: owner,
      component: component,
      definition: definition,
      fields: fields,
    );
    final after = [
      for (final accessory in scope.fieldAccessories)
        ?accessory.build?.call(context),
    ];
    if (after.isEmpty) return row;
    return Row(
      children: [
        Expanded(child: row),
        ...after,
      ],
    );
  }

  bool _isNumber(jge.FieldDefinition f) =>
      f.kind.id == jge.FieldTypes.decimal.id ||
      f.kind.id == jge.FieldTypes.integer.id;

  /// The row hint [field] belongs to and the fields of it that are here,
  /// in the hint's order; `(null, [field])` when it stands alone. A field
  /// with an editor of its own is never gathered.
  (jge.FieldRowHint?, List<jge.FieldDefinition>) _rowMates(
    jge.FieldDefinition field,
    List<jge.FieldDefinition> among,
  ) {
    for (final row in hints.fieldRows) {
      if (!row.cells.containsKey(field.name)) continue;
      final mates = [
        for (final name in row.cells.keys)
          for (final f in among)
            if (f.name == name &&
                _isNumber(f) &&
                extras?.fieldEditors[name] == null)
              f,
      ];
      if (mates.length > 1 && mates.contains(field)) return (row, mates);
    }
    return (null, [field]);
  }

  Widget _sharedRow(jge.FieldRowHint row, List<jge.FieldDefinition> fields) {
    final contexts = [for (final f in fields) _context(f)];
    double shown(FieldEditorContext c) {
      final raw = (c.value as num?)?.toDouble() ?? 0.0;
      return c.hint.unit == jge.AngleUnit.degrees ? raw * 180 / math.pi : raw;
    }

    final values = [for (final c in contexts) shown(c)];
    return AxesFieldRow(
      label: row.label,
      axes: [for (final f in fields) row.cells[f.name]!],
      values: values,
      scrubConfig: const NumberScrubConfig(),
      scrubConfigs: [
        for (final c in contexts)
          c.scrub ??
              NumberScrubConfig(
                integer: c.field.kind.id == jge.FieldTypes.integer.id,
              ),
      ],
      readOnly: contexts.any((c) => c.readOnly),
      onChanged: (next) {
        for (var i = 0; i < next.length; i++) {
          if (next[i] == values[i]) continue;
          final c = contexts[i];
          final stored = c.hint.unit == jge.AngleUnit.degrees
              ? next[i] * math.pi / 180
              : next[i];
          c.onChanged(
            c.field.kind.id == jge.FieldTypes.integer.id
                ? stored.round()
                : stored,
          );
        }
      },
    );
  }

  Widget _row(jge.FieldDefinition field) {
    final ctx = _context(field);
    final custom = extras?.fieldEditors[field.name];
    return custom != null ? custom(ctx) : scope.fieldEditors.build(ctx);
  }

  /// What an undo step calls [field]: its label, and — where another field
  /// of the definition has the same one, a framing camera's two "Height"s
  /// — the row or group it is in before it: "Dead zone Height".
  String _editedName(jge.FieldDefinition field, jge.FieldHint hint) {
    String labelOf(String name) => hints.fields[name]?.label ?? name;
    final label = hint.label ?? field.name;
    final repeated = definition.fields.any(
      (f) => f.name != field.name && labelOf(f.name) == label,
    );
    if (!repeated) return label;
    final row = hints.fieldRows
        .where((r) => r.cells.containsKey(field.name))
        .firstOrNull;
    final group = (hints.fieldGroups ?? const <String, List<String>>{}).entries
        .where((g) => g.value.contains(field.name))
        .firstOrNull;
    final where = row?.label ?? group?.key;
    return where == null ? label : '$where $label';
  }

  FieldEditorContext _context(jge.FieldDefinition field) {
    final hint = hints.fields[field.name] ?? const jge.FieldHint();
    return FieldEditorContext(
      field: field,
      hint: hint,
      value: field.read(component),
      component: component,
      readOnly: !hint.editable || field.write == null,
      editors: scope.fieldEditors,
      world: world,
      sceneState: sceneState,
      scope: scope,
      entityNames: () => [
        for (final e in (world ?? scope.world).query([jge.TransformComponent]))
          if (e.isActive && e.name != null) e.name!,
      ],
      preview: field.write == null
          ? null
          : LivePreview(
              // A copy, not the live object: what is put back when the
              // preview ends must not be what the preview changed.
              read: () {
                final mine = _detached(field, field.read(component));
                if (others.isEmpty) return mine;
                return _Each(mine, [
                  for (final other in others)
                    _savedValue(field, field.read(other.component)).json,
                ]);
              },
              write: (v) {
                final all = switch (v) {
                  _Each(:final others) => others,
                  _ => _carried(
                    field,
                    _savedValue(field, field.read(component)).json,
                    _savedValue(field, v).json,
                  ),
                };
                field.write!(component, v is _Each ? v.mine : v);
                for (final (i, other) in others.indexed) {
                  field.decodeInto(other.component, all[i]);
                }
                (sceneState ?? scope.sceneState).refresh();
              },
              scope: scope,
              history: history ?? scope.history,
            ),
      onChanged: (next) {
        final write = field.write;
        if (write == null) return;
        // Kept as saved, not as read: a field may read the component's own
        // live object (a transform's scale vector), which the edit then
        // changes in place — and an undo would put back the new value.
        final before = _savedValue(field, field.read(component));
        final after = _savedValue(field, next);
        final asSaved = before.ok && after.ok;
        // Through the history, so an inspector edit is undoable like every
        // other edit. `ComponentFieldCommand` merges consecutive writes to
        // the same field, which is what makes a scrub one undo step
        // instead of one per pixel; a press in the card starts a new one.
        _record(field, [
          if (asSaved)
            _command(field, entity, component, before.json, after.json)
          else
            ComponentFieldCommand(
              label: _labelOf(field),
              component: component,
              field: field.name,
              entity: entity,
              write: write,
              before: field.read(component),
              after: next,
              sceneState: sceneState ?? scope.sceneState,
            ),
          if (asSaved)
            for (final (i, value) in _carried(
              field,
              before.json,
              after.json,
            ).indexed)
              _command(
                field,
                others[i].entity,
                others[i].component,
                _savedValue(field, field.read(others[i].component)).json,
                value,
              ),
        ]);
        onChanged();
      },
    );
  }
}

/// A field's value here and, as saved, on each of the others: what a
/// preview puts back.
final class _Each {
  const _Each(this.mine, this.others);

  final Object? mine;
  final List<Object?> others;
}

/// [value] as [field] saves it, deep-copied — nothing in it is shared with
/// the component it came from, or with whoever passed it — and whether
/// that worked. An undo step keeps values this way and writes them back
/// through the field's own decoding ([jge.FieldDefinition.decodeInto]), so it
/// puts back exactly what was there, however the field reads and writes.
({bool ok, Object? json}) _savedValue(
  jge.FieldDefinition field,
  Object? value,
) {
  try {
    return (ok: true, json: _deepCopy(field.kind.encodeAny(value)));
  } catch (_) {
    // A value of a shape the field cannot encode: kept as it is.
    return (ok: false, json: null);
  }
}

/// [value] as a fresh object of [field]'s kind, sharing nothing with
/// where it came from; [value] itself when the field cannot encode it.
Object? _detached(jge.FieldDefinition field, Object? value) {
  final saved = _savedValue(field, value);
  if (!saved.ok) return value;
  try {
    return field.kind.decodeAny(saved.json, field.constraints);
  } catch (_) {
    return value;
  }
}

Object? _deepCopy(Object? value) => switch (value) {
  final Map<dynamic, dynamic> map => {
    for (final e in map.entries) e.key: _deepCopy(e.value),
  },
  final List<dynamic> list => [for (final v in list) _deepCopy(v)],
  _ => value,
};
