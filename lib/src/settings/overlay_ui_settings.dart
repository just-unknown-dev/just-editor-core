import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:flutter/material.dart';

import 'gizmo_settings.dart';

/// How tightly the editor's chrome is packed: the three steps the settings
/// dialog offers for [OverlayUiSettings.compactness], what the dialog shows
/// for each, and the compactness it stands for.
enum OverlayDensity {
  /// Tighter: a compactness of 0.85.
  compact,

  /// The default: a compactness of 1.
  standard,

  /// Roomier: a compactness of 1.15.
  comfortable;

  /// The step's name in the settings dialog.
  String get label => switch (this) {
    OverlayDensity.compact => 'Compact',
    OverlayDensity.standard => 'Default',
    OverlayDensity.comfortable => 'Comfortable',
  };

  /// The [OverlayUiSettings.compactness] picking this step sets: a factor
  /// on the editor's gaps and control sizes.
  double get compactness => switch (this) {
    OverlayDensity.compact => 0.85,
    OverlayDensity.standard => 1.0,
    OverlayDensity.comfortable => 1.15,
  };
}

/// What the autosave does with a scene that has changed.
enum AutosaveMode {
  /// A copy beside the project, in `.editor_backups/`; the scene file is
  /// left alone until it is saved.
  backup,

  /// The scene itself is saved, as Ctrl+S would.
  save,
}

/// When closing a scene asks first.
enum ClosePrompt {
  /// Only when it has changes that are not saved.
  unsaved,

  /// Every time.
  always,
}

/// Which messages show over the editor.
enum MessageLevel {
  /// Everything.
  all,

  /// Warnings and errors, and anything that follows a task.
  important,

  /// Errors, and anything that follows a task.
  errors,
}

/// A setting's allowed range, for the dialog's slider and for clamping a
/// stored or imported value as it is read.
class SettingRange {
  const SettingRange(this.min, this.max);

  /// The smallest value allowed.
  final double min;

  /// The largest value allowed.
  final double max;

  /// [value] brought inside [min] to [max].
  double clamp(double value) => value.clamp(min, max).toDouble();
}

/// The editor's own preferences: how its chrome looks, how it can be made
/// easier to use, how the viewport draws and snaps, how scenes are kept
/// safe, and the keys that run its commands. Persisted by the settings
/// store; modules keep theirs as [SettingPref]s beside it.
@immutable
class OverlayUiSettings {
  /// Settings with the given values; each one left out is its default, as
  /// in [OverlayUiSettings.defaults].
  const OverlayUiSettings({
    required this.textScale,
    required this.cornerRadius,
    required this.themeId,
    required this.accent,
    required this.compactness,
    required this.animationSpeed,
    required this.metricRefreshMs,
    required this.showGrid,
    required this.gridSnappingEnabled,
    required this.gridSize,
    this.boldText = false,
    this.highContrast = false,
    this.colorBlindSafe = false,
    this.reduceMotion = false,
    this.longerTimings = false,
    this.alwaysShowFocus = false,
    this.largeTargets = false,
    this.autosaveMinutes = defaultAutosaveMinutes,
    this.autosaveMode = AutosaveMode.backup,
    this.backupsToKeep = defaultBackupsToKeep,
    this.reopenLastScene = true,
    this.reopenDesigner = true,
    this.shortcuts = const {},
    this.targetFps = defaultTargetFps,
    this.rotationStep = defaultRotationStep,
    this.scaleStep = defaultScaleStep,
    this.nudgeDistance = 0,
    this.moveStep = 0,
    this.moveStep3D = defaultMoveStep3D,
    this.smartSnap = true,
    this.gridColor = defaultGridColor,
    this.gridOpacity = 1,
    this.backdrop,
    this.gizmoScale = 1,
    this.selectionColor,
    this.gizmos = GizmoSettings.defaults,
    this.iconScale = 1,
    this.iconsBehind = IconsBehind.dimmed,
    this.hiddenIcons = const {},
    this.allColliders3D = false,
    this.pauseOnError = false,
    this.hideChromeWhilePlaying = false,
    this.evenFramePacing = true,
    this.undoLimit = defaultUndoLimit,
    this.confirmDelete = false,
    this.closePrompt = ClosePrompt.unsaved,
    this.consoleMaxEntries = defaultConsoleMaxEntries,
    this.consoleHiddenLevels = const [],
    this.consoleTimestamps = true,
    this.messageLevel = MessageLevel.all,
  });

  /// Every setting at its default: what an editor with nothing saved
  /// starts with, and what a setting's reset goes back to.
  const OverlayUiSettings.defaults()
    : textScale = 1.0,
      cornerRadius = 4,
      themeId = defaultThemeId,
      accent = defaultAccent,
      compactness = 1.0,
      animationSpeed = 1.0,
      metricRefreshMs = 120,
      showGrid = true,
      gridSnappingEnabled = true,
      gridSize = 32,
      boldText = false,
      highContrast = false,
      colorBlindSafe = false,
      reduceMotion = false,
      longerTimings = false,
      alwaysShowFocus = false,
      largeTargets = false,
      autosaveMinutes = defaultAutosaveMinutes,
      autosaveMode = AutosaveMode.backup,
      backupsToKeep = defaultBackupsToKeep,
      reopenLastScene = true,
      reopenDesigner = true,
      shortcuts = const {},
      targetFps = defaultTargetFps,
      rotationStep = defaultRotationStep,
      scaleStep = defaultScaleStep,
      nudgeDistance = 0,
      moveStep = 0,
      moveStep3D = defaultMoveStep3D,
      smartSnap = true,
      gridColor = defaultGridColor,
      gridOpacity = 1,
      backdrop = null,
      gizmoScale = 1,
      selectionColor = null,
      gizmos = GizmoSettings.defaults,
      iconScale = 1,
      iconsBehind = IconsBehind.dimmed,
      hiddenIcons = const {},
      allColliders3D = false,
      pauseOnError = false,
      hideChromeWhilePlaying = false,
      evenFramePacing = true,
      undoLimit = defaultUndoLimit,
      confirmDelete = false,
      closePrompt = ClosePrompt.unsaved,
      consoleMaxEntries = defaultConsoleMaxEntries,
      consoleHiddenLevels = const [],
      consoleTimestamps = true,
      messageLevel = MessageLevel.all;

  /// The built-in Sunrise theme.
  static const String defaultThemeId = 'sunrise';

  /// The Sunrise theme's coral accent.
  static const Color defaultAccent = Color(0xFFF5746F);

  /// Minutes between autosaves out of the box.
  static const double defaultAutosaveMinutes = 2;

  /// Backups kept per scene out of the box.
  static const int defaultBackupsToKeep = 10;

  /// The frame rate a frame is measured against out of the box.
  static const double defaultTargetFps = 60;

  /// Degrees a snapped turn moves in, out of the box.
  static const double defaultRotationStep = 15;

  /// What a snapped scale moves in, out of the box: 10 %.
  static const double defaultScaleStep = 0.1;

  /// The grid's lines out of the box: white, made faint by the grid's own
  /// strength.
  static const Color defaultGridColor = Color(0xFFFFFFFF);

  /// Undo steps kept out of the box.
  static const int defaultUndoLimit = 200;

  /// Lines the Console keeps out of the box.
  static const int defaultConsoleMaxEntries = 1000;

  /// [textScale]: 85 % to 135 %.
  static const SettingRange textScaleRange = SettingRange(0.85, 1.35);

  /// [cornerRadius], in logical pixels.
  static const SettingRange cornerRadiusRange = SettingRange(0, 14);

  /// [compactness].
  static const SettingRange compactnessRange = SettingRange(0.8, 1.2);

  /// [animationSpeed]: half to twice as fast.
  static const SettingRange animationSpeedRange = SettingRange(0.5, 2);

  /// The status strip's ticker never runs faster than 100 ms.
  static const SettingRange metricRefreshRange = SettingRange(100, 2000);

  /// [gridSize], in world units.
  static const SettingRange gridSizeRange = SettingRange(4, 256);

  /// Minutes between autosaves; 0 is off.
  static const SettingRange autosaveRange = SettingRange(0, 60);

  /// [backupsToKeep].
  static const SettingRange backupsRange = SettingRange(1, 50);

  /// [targetFps], in frames per second.
  static const SettingRange targetFpsRange = SettingRange(24, 240);

  /// Degrees.
  static const SettingRange rotationStepRange = SettingRange(1, 90);

  /// [scaleStep]: 1 % to 100 %.
  static const SettingRange scaleStepRange = SettingRange(0.01, 1);

  /// World units; 0 is one grid cell.
  static const SettingRange nudgeRange = SettingRange(0, 256);

  /// World units; 0 is the grid's own.
  static const SettingRange moveStepRange = SettingRange(0, 256);

  /// Metres.
  static const SettingRange moveStep3DRange = SettingRange(0.01, 10);

  /// What moving snaps in, in a 3-D scene, out of the box: a quarter metre.
  static const double defaultMoveStep3D = 0.25;

  /// A multiple of the grid's own faint lines.
  static const SettingRange gridOpacityRange = SettingRange(0.25, 3);

  /// [gizmoScale].
  static const SettingRange gizmoScaleRange = SettingRange(0.75, 2);

  /// [iconScale].
  static const SettingRange iconScaleRange = SettingRange(0.5, 2);

  /// [undoLimit].
  static const SettingRange undoLimitRange = SettingRange(20, 2000);

  /// [consoleMaxEntries].
  static const SettingRange consoleEntriesRange = SettingRange(100, 10000);

  /// The editor's text size, on top of the system's own: 1 is 100 %.
  final double textScale;

  /// The radius of fields' and buttons' corners, in logical pixels; cards,
  /// menus and dialogs are rounder by a fixed amount.
  final double cornerRadius;

  /// The [ThemePreset] picked — a built-in accent or one a module added.
  final String themeId;

  /// That theme's accent, kept beside its id so the chrome can draw with it
  /// before the theme controller has heard from the modules.
  final Color accent;

  /// How tightly the chrome is packed: a factor on its gaps and control
  /// sizes, 1 by default. The settings dialog offers it as an
  /// [OverlayDensity] ([density]).
  final double compactness;

  /// How fast the chrome's animations run: 2 is twice as fast, 1 by
  /// default.
  final double animationSpeed;

  /// How often the status bar and the Profiler's history update, in
  /// milliseconds.
  final double metricRefreshMs;

  /// Whether the grid is drawn behind the level while editing.
  final bool showGrid;

  /// Whether moving, turning and scaling snap, in the viewport and the
  /// Level Designer. The primary modifier (Ctrl, Cmd on macOS) held while
  /// dragging moves freely.
  final bool gridSnappingEnabled;

  /// World units between the grid's lines.
  final double gridSize;

  // ── Accessibility ──────────────────────────────────────────────────────

  /// All of the chrome's text a weight heavier.
  final bool boldText;

  /// Brighter secondary text, lines that show, stronger outlines.
  final bool highContrast;

  /// Error, warning and success in colours told apart by everyone — no red
  /// against green.
  final bool colorBlindSafe;

  /// Nothing slides, fades or eases: every change is at once.
  final bool reduceMotion;

  /// Tooltips come sooner and stay longer; messages stay longer.
  final bool longerTimings;

  /// An outline on whatever has the keyboard, however it got it.
  final bool alwaysShowFocus;

  /// Every button and row at least 32 px, not 24.
  final bool largeTargets;

  // ── Saving ─────────────────────────────────────────────────────────────

  /// Minutes between autosaves of a scene with changes; 0 is off.
  final double autosaveMinutes;

  /// Whether an autosave makes a backup or saves the scene itself.
  final AutosaveMode autosaveMode;

  /// Backups kept per scene; older ones are deleted.
  final int backupsToKeep;

  /// Open the scene that was open last time, as the editor starts.
  final bool reopenLastScene;

  /// With [reopenLastScene], open the Level Designer too if it was open on
  /// that scene.
  final bool reopenDesigner;

  // ── Keyboard ───────────────────────────────────────────────────────────

  /// Commands whose keys have been changed: the command's id, and the keys
  /// that run it now as they read — `Ctrl+Shift+S` — none for no key.
  final Map<String, List<String>> shortcuts;

  // ── Performance ────────────────────────────────────────────────────────

  /// The frame rate the game aims for: the budget the status bar and the
  /// Profiler measure a frame against.
  final double targetFps;

  // ── Editing ────────────────────────────────────────────────────────────

  /// Degrees a snapped turn moves in.
  final double rotationStep;

  /// What a snapped scale moves in: 0.1 is 10 %.
  final double scaleStep;

  /// World units an arrow key moves the selection; 0 is the snap step.
  final double nudgeDistance;

  /// World units moving snaps in, whatever the grid drawn; 0 is the grid's
  /// own size. On a grid of hexagons moving snaps to the cells.
  final double moveStep;

  /// Metres moving snaps in, in a 3-D scene: the gizmo, the handles, where
  /// the 3-D Level Designer places things, and its grid.
  final double moveStep3D;

  /// What moving snaps in on a grid of [gridSize]: [moveStep], or the grid.
  double moveStepFor(double gridSize) => moveStep > 0 ? moveStep : gridSize;

  /// In the Level Designer, snap to other things' edges and centres, and
  /// to ruler guides, as well as to the grid.
  final bool smartSnap;

  /// Steps the undo history keeps.
  final int undoLimit;

  /// Ask before deleting what is selected.
  final bool confirmDelete;

  /// When closing a scene asks first.
  final ClosePrompt closePrompt;

  // ── Viewport look ──────────────────────────────────────────────────────

  /// The colour of the grid's lines, and of a tile map's cells; the grid
  /// draws it faint, as strong as [gridOpacity] makes it.
  final Color gridColor;

  /// A multiple of the grid's usual faintness: 1 is the default.
  final double gridOpacity;

  /// What the viewport clears to while editing; null keeps the game's own.
  final Color? backdrop;

  /// How big the move, scale and turn handles are drawn: 1 is the default
  /// size.
  final double gizmoScale;

  /// The outline round what is selected; null keeps each view's own.
  final Color? selectionColor;

  /// What the editor draws over the level (markers, camera frames, light
  /// and sound reach, collider and selection outlines, a kit's paths and
  /// bounds) in each of its modes: shown while editing, hidden in the Level
  /// Designer and a play-test, until the Gizmos button says otherwise there.
  /// The handles of what is selected, and what a tool in use draws, are not
  /// gizmos and stay.
  final GizmoSettings gizmos;

  /// How big the viewport's icons (cameras, lights, sounds) are drawn: 1 is
  /// the default size.
  final double iconScale;

  /// What an icon in a 3-D view does behind something.
  final IconsBehind iconsBehind;

  /// The kinds of icon turned off, by their marker's id
  /// (`EditorMarker.id`): the lights' in a city, say, while its cameras
  /// keep theirs.
  final Set<String> hiddenIcons;

  /// Whether a 3-D view outlines every collider, or only those of what is
  /// selected. The Collision view mode outlines them all either way.
  final bool allColliders3D;

  // ── Play-testing ───────────────────────────────────────────────────────

  /// Pause the play-test the moment an error is logged.
  final bool pauseOnError;

  /// While the play-test runs, the game fills the window and the editor
  /// steps aside to a small bar; pausing brings it back.
  final bool hideChromeWhilePlaying;

  /// While the play-test runs, the game is drawn evenly on every few
  /// refreshes of the display, as many as its frames need
  /// (`FramePacing.auto` in just_game_engine), rather than on whichever
  /// refresh each frame is ready for: a debug build's frames take one
  /// refresh or two by turns, and turning the view judders.
  final bool evenFramePacing;

  // ── Console and messages ───────────────────────────────────────────────

  /// Lines the Console keeps; the oldest go first.
  final int consoleMaxEntries;

  /// Levels a new Console hides until they are asked for, by name.
  final List<String> consoleHiddenLevels;

  /// Show each line's time.
  final bool consoleTimestamps;

  /// Which messages show over the editor.
  final MessageLevel messageLevel;

  /// [rotationStep], in radians.
  double get rotationStepRadians => rotationStep * math.pi / 180;

  /// How often an autosave runs, or null when it is off.
  Duration? get autosaveInterval => autosaveMinutes <= 0
      ? null
      : Duration(milliseconds: (autosaveMinutes * 60000).round());

  /// One frame's time at [targetFps], in milliseconds.
  double get frameBudgetMs => 1000 / targetFps;

  /// The density step nearest [compactness].
  OverlayDensity get density {
    var best = OverlayDensity.standard;
    for (final d in OverlayDensity.values) {
      if ((d.compactness - compactness).abs() <
          (best.compactness - compactness).abs()) {
        best = d;
      }
    }
    return best;
  }

  /// A copy with the given settings changed. [backdrop] and
  /// [selectionColor] can be put back to "as built" with [clearBackdrop]
  /// and [clearSelectionColor].
  OverlayUiSettings copyWith({
    double? textScale,
    double? cornerRadius,
    String? themeId,
    Color? accent,
    double? compactness,
    double? animationSpeed,
    double? metricRefreshMs,
    bool? showGrid,
    bool? gridSnappingEnabled,
    double? gridSize,
    bool? boldText,
    bool? highContrast,
    bool? colorBlindSafe,
    bool? reduceMotion,
    bool? longerTimings,
    bool? alwaysShowFocus,
    bool? largeTargets,
    double? autosaveMinutes,
    AutosaveMode? autosaveMode,
    int? backupsToKeep,
    bool? reopenLastScene,
    bool? reopenDesigner,
    Map<String, List<String>>? shortcuts,
    double? targetFps,
    double? rotationStep,
    double? scaleStep,
    double? nudgeDistance,
    double? moveStep,
    double? moveStep3D,
    bool? smartSnap,
    Color? gridColor,
    double? gridOpacity,
    Color? backdrop,
    bool clearBackdrop = false,
    double? gizmoScale,
    Color? selectionColor,
    bool clearSelectionColor = false,
    GizmoSettings? gizmos,
    double? iconScale,
    IconsBehind? iconsBehind,
    Set<String>? hiddenIcons,
    bool? allColliders3D,
    bool? pauseOnError,
    bool? hideChromeWhilePlaying,
    bool? evenFramePacing,
    int? undoLimit,
    bool? confirmDelete,
    ClosePrompt? closePrompt,
    int? consoleMaxEntries,
    List<String>? consoleHiddenLevels,
    bool? consoleTimestamps,
    MessageLevel? messageLevel,
  }) {
    return OverlayUiSettings(
      textScale: textScale ?? this.textScale,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      themeId: themeId ?? this.themeId,
      accent: accent ?? this.accent,
      compactness: compactness ?? this.compactness,
      animationSpeed: animationSpeed ?? this.animationSpeed,
      metricRefreshMs: metricRefreshMs ?? this.metricRefreshMs,
      showGrid: showGrid ?? this.showGrid,
      gridSnappingEnabled: gridSnappingEnabled ?? this.gridSnappingEnabled,
      gridSize: gridSize ?? this.gridSize,
      boldText: boldText ?? this.boldText,
      highContrast: highContrast ?? this.highContrast,
      colorBlindSafe: colorBlindSafe ?? this.colorBlindSafe,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      longerTimings: longerTimings ?? this.longerTimings,
      alwaysShowFocus: alwaysShowFocus ?? this.alwaysShowFocus,
      largeTargets: largeTargets ?? this.largeTargets,
      autosaveMinutes: autosaveMinutes ?? this.autosaveMinutes,
      autosaveMode: autosaveMode ?? this.autosaveMode,
      backupsToKeep: backupsToKeep ?? this.backupsToKeep,
      reopenLastScene: reopenLastScene ?? this.reopenLastScene,
      reopenDesigner: reopenDesigner ?? this.reopenDesigner,
      shortcuts: shortcuts ?? this.shortcuts,
      targetFps: targetFps ?? this.targetFps,
      rotationStep: rotationStep ?? this.rotationStep,
      scaleStep: scaleStep ?? this.scaleStep,
      nudgeDistance: nudgeDistance ?? this.nudgeDistance,
      moveStep: moveStep ?? this.moveStep,
      moveStep3D: moveStep3D ?? this.moveStep3D,
      smartSnap: smartSnap ?? this.smartSnap,
      gridColor: gridColor ?? this.gridColor,
      gridOpacity: gridOpacity ?? this.gridOpacity,
      backdrop: clearBackdrop ? null : backdrop ?? this.backdrop,
      gizmoScale: gizmoScale ?? this.gizmoScale,
      selectionColor: clearSelectionColor
          ? null
          : selectionColor ?? this.selectionColor,
      gizmos: gizmos ?? this.gizmos,
      iconScale: iconScale ?? this.iconScale,
      iconsBehind: iconsBehind ?? this.iconsBehind,
      hiddenIcons: hiddenIcons ?? this.hiddenIcons,
      allColliders3D: allColliders3D ?? this.allColliders3D,
      pauseOnError: pauseOnError ?? this.pauseOnError,
      hideChromeWhilePlaying:
          hideChromeWhilePlaying ?? this.hideChromeWhilePlaying,
      evenFramePacing: evenFramePacing ?? this.evenFramePacing,
      undoLimit: undoLimit ?? this.undoLimit,
      confirmDelete: confirmDelete ?? this.confirmDelete,
      closePrompt: closePrompt ?? this.closePrompt,
      consoleMaxEntries: consoleMaxEntries ?? this.consoleMaxEntries,
      consoleHiddenLevels: consoleHiddenLevels ?? this.consoleHiddenLevels,
      consoleTimestamps: consoleTimestamps ?? this.consoleTimestamps,
      messageLevel: messageLevel ?? this.messageLevel,
    );
  }

  static bool _sameShortcuts(
    Map<String, List<String>> a,
    Map<String, List<String>> b,
  ) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      final other = b[e.key];
      if (other == null || !listEquals(other, e.value)) return false;
    }
    return true;
  }

  @override
  bool operator ==(Object other) =>
      other is OverlayUiSettings &&
      other.textScale == textScale &&
      other.cornerRadius == cornerRadius &&
      other.themeId == themeId &&
      other.accent == accent &&
      other.compactness == compactness &&
      other.animationSpeed == animationSpeed &&
      other.metricRefreshMs == metricRefreshMs &&
      other.showGrid == showGrid &&
      other.gridSnappingEnabled == gridSnappingEnabled &&
      other.gridSize == gridSize &&
      other.boldText == boldText &&
      other.highContrast == highContrast &&
      other.colorBlindSafe == colorBlindSafe &&
      other.reduceMotion == reduceMotion &&
      other.longerTimings == longerTimings &&
      other.alwaysShowFocus == alwaysShowFocus &&
      other.largeTargets == largeTargets &&
      other.autosaveMinutes == autosaveMinutes &&
      other.autosaveMode == autosaveMode &&
      other.backupsToKeep == backupsToKeep &&
      other.reopenLastScene == reopenLastScene &&
      other.reopenDesigner == reopenDesigner &&
      _sameShortcuts(other.shortcuts, shortcuts) &&
      other.targetFps == targetFps &&
      other.rotationStep == rotationStep &&
      other.scaleStep == scaleStep &&
      other.nudgeDistance == nudgeDistance &&
      other.moveStep == moveStep &&
      other.moveStep3D == moveStep3D &&
      other.smartSnap == smartSnap &&
      other.gridColor == gridColor &&
      other.gridOpacity == gridOpacity &&
      other.backdrop == backdrop &&
      other.gizmoScale == gizmoScale &&
      other.selectionColor == selectionColor &&
      other.gizmos == gizmos &&
      other.iconScale == iconScale &&
      other.iconsBehind == iconsBehind &&
      setEquals(other.hiddenIcons, hiddenIcons) &&
      other.allColliders3D == allColliders3D &&
      other.pauseOnError == pauseOnError &&
      other.hideChromeWhilePlaying == hideChromeWhilePlaying &&
      other.evenFramePacing == evenFramePacing &&
      other.undoLimit == undoLimit &&
      other.confirmDelete == confirmDelete &&
      other.closePrompt == closePrompt &&
      other.consoleMaxEntries == consoleMaxEntries &&
      listEquals(other.consoleHiddenLevels, consoleHiddenLevels) &&
      other.consoleTimestamps == consoleTimestamps &&
      other.messageLevel == messageLevel;

  @override
  int get hashCode => Object.hash(
    textScale,
    cornerRadius,
    themeId,
    accent,
    compactness,
    animationSpeed,
    metricRefreshMs,
    showGrid,
    gridSnappingEnabled,
    gridSize,
    Object.hash(
      boldText,
      highContrast,
      colorBlindSafe,
      reduceMotion,
      longerTimings,
      alwaysShowFocus,
      largeTargets,
    ),
    Object.hash(
      autosaveMinutes,
      autosaveMode,
      backupsToKeep,
      reopenLastScene,
      reopenDesigner,
      Object.hashAllUnordered(shortcuts.keys),
      targetFps,
    ),
    Object.hash(
      rotationStep,
      scaleStep,
      nudgeDistance,
      Object.hash(moveStep, moveStep3D),
      smartSnap,
      undoLimit,
      confirmDelete,
      closePrompt,
    ),
    Object.hash(
      gridColor,
      gridOpacity,
      backdrop,
      gizmoScale,
      selectionColor,
      gizmos,
      iconScale,
      iconsBehind,
      Object.hashAllUnordered(hiddenIcons),
      allColliders3D,
    ),
    Object.hash(
      pauseOnError,
      hideChromeWhilePlaying,
      evenFramePacing,
      consoleMaxEntries,
      Object.hashAll(consoleHiddenLevels),
      consoleTimestamps,
      messageLevel,
    ),
  );
}
