/// What the scene tree shows, worked out once instead of in `build`.
///
/// Everything a row needs — children, root order, depth, what a filter
/// keeps — is settled here, where it can be read and tested without a
/// widget in sight, and the panel is left to draw a flat list.
library;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:just_game_engine/just_game_engine.dart' as jge;

/// What the tree is narrowed to.
class TreeFilter {
  const TreeFilter({
    this.text = '',
    this.componentType = '',
    this.tag = '',
    this.tags = const {},
    this.layer = '',
    this.problems = false,
  });

  /// Matched, case-insensitively, against an entity's name *or* the name
  /// of a component it carries — typing "spawn" finds the spawn points
  /// whatever they happen to be called.
  final String text;

  /// A component's definition type — `SpriteComponent`.
  final String componentType;

  /// One tag to narrow to. See [tags].
  final String tag;

  /// Tags to narrow to: an entity carrying any of them is kept.
  final Set<String> tags;

  /// [tags] and [tag] together.
  Set<String> get wantedTags => {...tags, if (tag.isNotEmpty) tag};

  /// A render layer's id ([jge.LayerComponent.layerId]): only entities on
  /// it are kept. Empty for any layer.
  final String layer;

  /// Only entities something is wrong with.
  final bool problems;

  /// No filter: every entity is listed.
  static const TreeFilter none = TreeFilter();

  /// Whether the filter narrows nothing: no text, component type, tag,
  /// layer or problems.
  bool get isEmpty =>
      text.trim().isEmpty &&
      componentType.isEmpty &&
      tag.isEmpty &&
      tags.isEmpty &&
      layer.isEmpty &&
      !problems;

  /// A copy with the given fields replaced.
  TreeFilter copyWith({
    String? text,
    String? componentType,
    String? tag,
    Set<String>? tags,
    String? layer,
    bool? problems,
  }) => TreeFilter(
    text: text ?? this.text,
    componentType: componentType ?? this.componentType,
    tag: tag ?? this.tag,
    tags: tags ?? this.tags,
    layer: layer ?? this.layer,
    problems: problems ?? this.problems,
  );

  /// Whether [entity] is one of the things being looked for.
  bool matches(
    jge.Entity entity, {
    Set<jge.EntityId> withProblems = const {},
  }) => _matches(entity, withProblems, {}, {});

  /// [matches], with what each component type's name answered kept in
  /// [byText] and [byType]: a level has thousands of entities of a few
  /// types.
  bool _matches(
    jge.Entity entity,
    Set<jge.EntityId> withProblems,
    Map<Type, bool> byText,
    Map<Type, bool> byType,
  ) {
    final wanted = text.trim().toLowerCase();
    if (wanted.isNotEmpty) {
      final byComponent = entity.components.any(
        (c) => byText[c.runtimeType] ??= c.runtimeType
            .toString()
            .toLowerCase()
            .contains(wanted),
      );
      if (!byComponent && !(entity.name ?? '').toLowerCase().contains(wanted)) {
        return false;
      }
    }
    if (componentType.isNotEmpty) {
      final has = entity.components.any(
        (c) =>
            byType[c.runtimeType] ??= c.runtimeType.toString() == componentType,
      );
      if (!has) return false;
    }
    final tagged = wantedTags;
    if (tagged.isNotEmpty && !tagged.any(entity.hasTag)) return false;
    if (layer.isNotEmpty) {
      if (entity.getComponent<jge.LayerComponent>()?.layerId != layer) {
        return false;
      }
    }
    if (problems && !withProblems.contains(entity.id)) return false;
    return true;
  }
}

/// A row of the tree that is part of a level map rather than an entity:
/// one of its layers.
sealed class MapTreeItem {
  const MapTreeItem(this.layerId);

  /// The layer, by its id within the map.
  final int layerId;
}

/// A layer of a level map.
class MapLayerTreeItem extends MapTreeItem {
  const MapLayerTreeItem(super.layerId);

  @override
  bool operator ==(Object other) =>
      other is MapLayerTreeItem && other.layerId == layerId;

  @override
  int get hashCode => Object.hash('layer', layerId);
}

/// One line of the tree.
class TreeRow {
  const TreeRow({
    required this.entity,
    required this.depth,
    required this.hasChildren,
    required this.isExpanded,
    this.isMatch = true,
    this.isRuntime = false,
    this.item,
  });

  /// The entity — for a map's layer, the map's.
  final jge.Entity entity;

  /// The map layer this row is, or null for the entity itself.
  final MapTreeItem? item;

  /// Whether this row is a level map's layer ([item]) rather than an
  /// entity.
  bool get isMapItem => item != null;

  /// How far in it is drawn.
  final int depth;

  /// Whether anything is listed under it — children, or a level map's
  /// layers; under a filter, only what the filter keeps.
  final bool hasChildren;

  /// Whether what is under it is listed; always true under a filter.
  final bool isExpanded;

  /// Whether it is one of the things a filter was looking for. A row that
  /// is not is only there to hold up one that is, and is drawn faded.
  final bool isMatch;

  /// Whether the game made it while playing, rather than the scene.
  final bool isRuntime;

  /// The id of [entity]: for a map layer's row, the map's.
  jge.EntityId get id => entity.id;

  @override
  String toString() =>
      'TreeRow(${entity.name ?? entity.id}${item == null ? '' : ' $item'}, '
      'depth: $depth${isMatch ? '' : ', context'}'
      '${isRuntime ? ', runtime' : ''})';
}

/// The rows to draw, and where the runtime section begins.
class SceneTree {
  const SceneTree({required this.rows, this.runtimeAt});

  /// Every row to draw, top to bottom: the scene's, then from [runtimeAt]
  /// the ones the running game made.
  final List<TreeRow> rows;

  /// The index the runtime rows start at, or null when there are none.
  final int? runtimeAt;

  /// Whether there are no rows.
  bool get isEmpty => rows.isEmpty;

  /// How many rows there are.
  int get length => rows.length;

  /// Where [id]'s own row is in [rows], or -1.
  int indexOf(jge.EntityId id) =>
      rows.indexWhere((r) => r.id == id && r.item == null);

  /// Where the row of [item] of the map on [id] is, or -1.
  int indexOfItem(jge.EntityId id, MapTreeItem item) =>
      rows.indexWhere((r) => r.id == id && r.item == item);

  /// A tree with no rows.
  static const SceneTree empty = SceneTree(rows: []);
}

/// What hangs under what in a level, kept from one look to the next: opening
/// a row or typing in the search doesn't walk every entity again. Worked
/// out anew when the world's structure ([jge.World.structureVersion]) or
/// the order of its top level has changed.
final class SceneTreeIndex {
  jge.World? _world;
  int _version = -1;
  List<jge.EntityId> _order = const [];
  _Hung? _hung;

  _Hung _of(jge.World world, List<jge.EntityId> rootOrder) {
    final known = _hung;
    if (known != null &&
        identical(world, _world) &&
        world.structureVersion == _version &&
        listEquals(rootOrder, _order)) {
      return known;
    }
    _world = world;
    _version = world.structureVersion;
    _order = List.of(rootOrder);
    return _hung = _workOut(world, rootOrder);
  }

  static _Hung _workOut(jge.World world, List<jge.EntityId> rootOrder) {
    final live = {
      for (final entity in world.entities)
        // Alive, not enabled: an entity switched off is still part of
        // the scene, and is listed struck through. What a system built
        // from other data (a tile map's collision) is not listed at all:
        // there can be hundreds, and none is anything to edit.
        if (entity.isAlive &&
            !entity.hasComponent<jge.GeneratedEntityComponent>())
          entity.id: entity,
    };

    // Children by parent, in the order each parent lists them; anything a
    // parent forgot to list goes after, so nothing is invisible.
    final childrenOf = <jge.EntityId, List<jge.Entity>>{};
    final claimed = <jge.EntityId>{};
    for (final entity in live.values) {
      final ids = entity.getComponent<jge.ChildrenComponent>()?.childIds;
      if (ids == null) continue;
      final kids = <jge.Entity>[];
      for (final id in ids) {
        final child = live[id];
        if (child == null) continue;
        if (child.getComponent<jge.ParentComponent>()?.parentId != entity.id) {
          continue;
        }
        kids.add(child);
        claimed.add(id);
      }
      if (kids.isNotEmpty) childrenOf[entity.id] = kids;
    }
    for (final entity in live.values) {
      final parentId = entity.getComponent<jge.ParentComponent>()?.parentId;
      if (parentId == null || claimed.contains(entity.id)) continue;
      // Named a parent that never listed it — or one that is not here.
      if (!live.containsKey(parentId)) continue;
      (childrenOf[parentId] ??= []).add(entity);
      claimed.add(entity.id);
    }

    // The roots: what the editor's order says first, then anything else.
    final roots = <jge.Entity>[];
    // Beside the list, so asking whether one is in already costs nothing:
    // a tree with thousands of roots is built on every redraw.
    final rooted = <jge.EntityId>{};
    for (final id in rootOrder) {
      final entity = live[id];
      if (entity == null || claimed.contains(id)) continue;
      if (rooted.add(id)) roots.add(entity);
    }
    for (final entity in live.values) {
      if (claimed.contains(entity.id)) continue;
      if (rooted.add(entity.id)) roots.add(entity);
    }
    return (live: live, childrenOf: childrenOf, roots: roots);
  }
}

/// The entities a tree lists, by id; what is under each, in order; and its
/// top level.
typedef _Hung = ({
  Map<jge.EntityId, jge.Entity> live,
  Map<jge.EntityId, List<jge.Entity>> childrenOf,
  List<jge.Entity> roots,
});

/// Works out the scene tree's rows from a world: [build].
abstract final class SceneTreeModel {
  /// The rows for [world].
  ///
  /// [rootOrder] is the order the scene's top level is in — the world
  /// keeps none. [expanded] is which rows are open; under a filter
  /// everything is open, because hiding a match inside a shut parent is
  /// the one thing a search must not do. [authored] is what existed when
  /// play began: anything else is the running game's and is shown apart.
  /// [index] keeps what hangs under what for the next time: hand the same
  /// one in each time.
  static SceneTree build({
    required jge.World world,
    required List<jge.EntityId> rootOrder,
    required Set<jge.EntityId> expanded,
    TreeFilter filter = TreeFilter.none,
    Set<jge.EntityId>? authored,
    Set<jge.EntityId> withProblems = const {},
    jge.LevelMapData? Function(jge.Entity entity)? mapOf,
    Set<(jge.EntityId, int)> expandedLayers = const {},
    SceneTreeIndex? index,
  }) {
    final (:live, :childrenOf, :roots) = (index ?? SceneTreeIndex())._of(
      world,
      rootOrder,
    );

    final filtering = !filter.isEmpty;
    // A map's layers answer only to the words searched for.
    final itemsFiltered =
        filtering &&
        filter.componentType.isEmpty &&
        filter.wantedTags.isEmpty &&
        filter.layer.isEmpty &&
        !filter.problems;
    final words = filter.text.trim().toLowerCase();
    bool layerNamed(jge.MapLayerData l) =>
        itemsFiltered &&
        words.isNotEmpty &&
        l.name.toLowerCase().contains(words);
    // What was looked for, and that with what holds it up.
    final found = <jge.EntityId>{}, matches = <jge.EntityId>{};
    if (filtering) {
      final byText = <Type, bool>{}, byType = <Type, bool>{};
      for (final entity in live.values) {
        if (filter._matches(entity, withProblems, byText, byType)) {
          found.add(entity.id);
          matches.add(entity.id);
        } else if (mapOf?.call(entity)?.layers.any(layerNamed) ?? false) {
          matches.add(entity.id);
        }
      }
      // A match is no use without the parents that show where it lives.
      for (final id in Set.of(matches)) {
        var entity = live[id];
        while (entity != null) {
          final parentId = entity.getComponent<jge.ParentComponent>()?.parentId;
          if (parentId == null) break;
          if (!matches.add(parentId)) break;
          entity = live[parentId];
        }
      }
    }

    final rows = <TreeRow>[];
    void walk(jge.Entity entity, int depth, bool runtime) {
      if (filtering && !matches.contains(entity.id)) return;
      final kids = childrenOf[entity.id] ?? const <jge.Entity>[];
      final shown = filtering
          ? [
              for (final child in kids)
                if (matches.contains(child.id)) child,
            ]
          : kids;
      // A map's layers, front first, as the Layers panel lists them, each
      // with what is on it — and under a search, only those holding what
      // was searched for, or named by it.
      final map = mapOf?.call(entity);
      final layerIds = {
        for (final l in map?.layers ?? const <jge.MapLayerData>[]) l.id,
      };
      int? layerOf(jge.Entity child) =>
          child.getComponent<jge.LayerComponent>()?.mapLayer;
      List<jge.Entity> onLayer(int id) => [
        for (final child in shown)
          if (layerOf(child) == id) child,
      ];
      final loose = map == null
          ? shown
          : [
              for (final child in shown)
                if (!layerIds.contains(layerOf(child))) child,
            ];
      final layers = [
        for (final layer
            in (map?.layers ?? const <jge.MapLayerData>[]).reversed)
          if (!filtering || onLayer(layer.id).isNotEmpty || layerNamed(layer))
            layer,
      ];
      // Under a filter everything is open: a match hidden inside a shut
      // parent is a search that found nothing as far as anyone can see.
      final isExpanded = filtering || expanded.contains(entity.id);
      rows.add(
        TreeRow(
          entity: entity,
          depth: depth,
          hasChildren: shown.isNotEmpty || layers.isNotEmpty,
          isExpanded: isExpanded,
          isMatch: !filtering || found.contains(entity.id),
          isRuntime: runtime,
        ),
      );
      if (!isExpanded) return;
      for (final layer in layers) {
        final members = onLayer(layer.id);
        final open =
            filtering || expandedLayers.contains((entity.id, layer.id));
        rows.add(
          TreeRow(
            entity: entity,
            depth: depth + 1,
            hasChildren: members.isNotEmpty,
            isExpanded: open,
            isMatch: !filtering || layerNamed(layer),
            isRuntime: runtime,
            item: MapLayerTreeItem(layer.id),
          ),
        );
        if (!open) continue;
        for (final member in members) {
          walk(member, depth + 2, runtime);
        }
      }
      // The map's children on none of its layers, after them.
      for (final child in loose) {
        walk(child, depth + 1, runtime);
      }
    }

    final authoredIds = authored;
    bool isRuntime(jge.Entity entity) =>
        authoredIds != null && !authoredIds.contains(entity.id);

    for (final root in roots) {
      if (isRuntime(root)) continue;
      walk(root, 0, false);
    }

    int? runtimeAt;
    final spawned = [
      for (final root in roots)
        if (isRuntime(root)) root,
    ];
    if (spawned.isNotEmpty) {
      runtimeAt = rows.length;
      for (final root in spawned) {
        walk(root, 0, true);
      }
    }

    return SceneTree(rows: rows, runtimeAt: runtimeAt);
  }
}
