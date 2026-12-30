import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:just_game_engine/just_game_engine.dart' as jge;

import '../scope/editor_scope.dart';
import '../settings/gizmo_settings.dart';
import '../view/editor_view.dart';
import '../view/kept_lines.dart';
import '../view/screen_lines.dart';
import '../view/screen_projector.dart';
import '../scene/scope_scene.dart';

/// Something a module draws over the editor's viewport, with the Level
/// Designer open or not, as one of its gizmos ([gizmoKind]): a light's reach, a camera's
/// frustum, a trigger volume in space.
///
/// Unlike a designer overlay it needs no designer, so it is how a 3-D
/// module shows what it knows. It draws in screen space; [ViewportOverlayContext.project]
/// puts a point of the world on the screen in either kind of scene.
abstract class ViewportOverlay {
  /// Names it, and keys its visibility (`ScopeModules.hiddenOverlays`).
  String get id;

  /// What a toggle for it says: `Light ranges`.
  String get label;

  /// Which scene modes it draws in.
  jge.Dimensions get dimensions => jge.Dimensions.both;

  /// Which kind of the editor's gizmos it is: drawn only while the Gizmos
  /// button shows that kind in the editor's mode.
  GizmoKind get gizmoKind => GizmoKind.aids;

  /// Paint order among overlays: lower first (further back).
  int get order => 0;

  /// Draws it.
  void paint(ViewportOverlayContext context);
}

/// What a [ViewportOverlay] draws with, for one frame.
final class ViewportOverlayContext {
  /// The frame's drawing context.
  ViewportOverlayContext({
    required this.canvas,
    required this.size,
    required this.view,
    required this.scope,
    required bool Function(jge.Entity entity) isShown,
  }) : _isShown = isShown;

  /// Where to draw, in screen pixels.
  final Canvas canvas;

  /// The viewport's size.
  final Size size;

  /// How the world is seen.
  final EditorView view;

  /// The editor.
  final EditorScope scope;

  final bool Function(jge.Entity entity) _isShown;

  /// The world being edited.
  jge.World get world => scope.world;

  /// Whether [entity]'s gizmos may be drawn: not hidden by its eye or its
  /// layer. In the Level Designer that takes in what is off the Level Map
  /// too, since its gizmos are drawn there only once asked for. An overlay
  /// about an entity draws nothing for one that is not.
  bool isShown(jge.Entity entity) => _isShown(entity);

  /// Whether [entity] is part of the selection.
  bool isSelected(jge.Entity entity) =>
      scope.sceneState.selectedEntity.value?.id == entity.id ||
      scope.sceneState.isInMultiSelection(entity.id);

  /// Where [point] of the world is on the screen, or null when it is
  /// behind the viewer. In a 2-D scene its z is ignored.
  Offset? project(jge.Vector3 point) => projector.project(point);

  /// Puts points on the screen for this frame, the view's camera read
  /// once: for an overlay projecting many.
  late final ScreenProjector projector = ScreenProjector(view);

  /// Draws [count] segments of the world with [paint], its stroke width at
  /// least a pixel: [points] holds x, y, z of one end and then the other,
  /// six numbers a segment. A segment with an end [project] would leave out
  /// is left out, and one off the screen.
  ///
  /// For an overlay drawing thousands of lines (colliders, a grid). They are
  /// drawn as triangles, up to 16,383 lines a draw call: Flutter's renderer
  /// makes a draw call of every line it is given, however they are given,
  /// and a city's outlines took it a quarter of a second a frame.
  ///
  /// Give it the same list each frame where the lines are the same: many
  /// are then worked out only when the view moves, and only those in it.
  void drawLines(Float32List points, int count, Paint paint) {
    if (count <= 0) return;
    if (KeptLines.draw(canvas, projector, size, points, count, paint)) return;
    final need = count * 4;
    if (_screen.length < need) _screen = Float32List(need * 2);
    final half = math.max(paint.strokeWidth, 1.0) / 2;
    final n = projector.putLines(points, 0, count, size, half, _screen, 0);
    if (n > 0) ScreenLines.draw(canvas, _screen, n ~/ 4, paint);
  }

  Float32List _screen = Float32List(0);
}
