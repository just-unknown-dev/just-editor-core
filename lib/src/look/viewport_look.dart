import 'package:flutter/painting.dart';

import '../settings/gizmo_settings.dart';
import '../settings/overlay_ui_settings.dart';
import 'editor_metrics.dart';

/// How the viewport draws what the editor adds to the game — the grid, the
/// handles, the selection — as the settings make it.
///
/// Read by painters, which run on the engine's canvas outside any widget,
/// so like [EditorMetrics] these are statics, and they read the settings
/// [EditorMetrics.apply] was last given: the host applies them once, and
/// the next frame paints with them.
abstract final class ViewportLook {
  static OverlayUiSettings get _s => EditorMetrics.settings;

  /// A grid line at [alpha] of full strength, as the settings colour and
  /// strengthen it: `gridLine(0.14)` for a major line, drawn as before at
  /// the defaults.
  static Color gridLine(double alpha) => _s.gridColor.withValues(
    alpha: (alpha * _s.gridOpacity).clamp(0.0, 1.0).toDouble(),
  );

  /// How big the move, scale and turn handles are drawn, and how far off a
  /// pointer still takes hold of one: 1 is as built.
  static double get gizmoScale => _s.gizmoScale;

  /// How big the icons are drawn: 1 is as built.
  static double get iconScale => _s.iconScale;

  /// What an icon in a 3-D view does behind something.
  static IconsBehind get iconsBehind => _s.iconsBehind;

  /// The kinds of icon turned off, by their marker's id.
  static Set<String> get hiddenIcons => _s.hiddenIcons;

  /// Whether a 3-D view outlines every collider, not only the selection's.
  static bool get allColliders3D => _s.allColliders3D;

  /// The outline round what is selected in the editor's view.
  static Color get selection => _s.selectionColor ?? const Color(0xFF40E0D0);

  /// The outline round what is selected in the Level Designer.
  static Color get designerSelection =>
      _s.selectionColor ?? const Color(0xFF5AC8FA);
}
