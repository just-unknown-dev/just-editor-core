import 'package:flutter/material.dart' show IconData, Icons;
import 'package:flutter/painting.dart';
import 'package:just_game_engine/just_game_engine.dart' as jge;

/// A small icon the viewport draws at every entity of a kind, selected or
/// not, so things with nothing to draw can be found at a glance: a camera,
/// a spawn point, a light.
///
/// The editor brings [cameras] and [spawnPoints]; a module adds its own
/// (`EditorModule.markers`).
final class EditorMarker {
  /// A marker for entities with a transform and every one of [components]
  /// (and that [where] accepts, when given).
  const EditorMarker({
    required this.id,
    required this.components,
    required this.icon,
    required this.color,
    this.label,
    this.where,
    String? name,
  }) : _name = name;

  /// Names it.
  final String id;

  final String? _name;

  /// What the Gizmos menu calls its kind, `Traffic junction`: as given, or
  /// made from the [id].
  String get name =>
      _name ??
      [
        for (final (i, word)
            in id
                .replaceAllMapped(RegExp('[A-Z]+'), (m) => ' ${m[0]}')
                .split(RegExp(r'[\s._\-]+'))
                .where((w) => w.isNotEmpty)
                .indexed)
          i == 0
              ? '${word[0].toUpperCase()}${word.substring(1)}'
              : word.toLowerCase(),
      ].join(' ');

  /// What an entity must have, besides a transform.
  final List<Type> components;

  /// Drawn at the entity.
  final IconData icon;

  /// Its colour.
  final Color color;

  /// Text under the icon, or null for none.
  final String? Function(jge.Entity entity)? label;

  /// A further test, or null to take every entity with [components].
  final bool Function(jge.Entity entity)? where;

  /// Virtual cameras.
  static const EditorMarker cameras = EditorMarker(
    id: 'camera',
    name: 'Cameras',
    components: [jge.VirtualCameraComponent],
    icon: Icons.videocam_rounded,
    color: Color(0xFF40E0D0),
  );

  /// Spawn points, labelled with their spawner.
  static const EditorMarker spawnPoints = EditorMarker(
    id: 'spawn',
    name: 'Spawn points',
    components: [jge.SpawnComponent],
    icon: Icons.person_pin_circle_rounded,
    color: Color(0xFFFFB74D),
    label: _spawner,
  );

  static String? _spawner(jge.Entity e) =>
      e.getComponent<jge.SpawnComponent>()?.spawner;

  /// The editor's own.
  static List<EditorMarker> get builtIn => [cameras, spawnPoints];
}
