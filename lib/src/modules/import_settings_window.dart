import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../input/editor_keys.dart';
import '../look/look.dart';
import 'editor_contributions.dart';

/// A window for how one file is imported: its settings on the left, what
/// comes of them on the right, with undo, redo and Save.
///
/// [T] is the settings, one value that never changes itself and equals
/// another that says the same. Nothing is written until Save.
class ImportSettingsWindow<T extends Object> extends StatefulWidget {
  /// The window for the file at [path], whose settings are [saved].
  const ImportSettingsWindow({
    super.key,
    required this.workspace,
    required this.icon,
    required this.title,
    required this.path,
    required this.saved,
    required this.onSave,
    required this.panel,
    required this.preview,
    this.onChanged,
    this.isWritable = true,
    this.panelWidth = 400,
  });

  /// The editor's handle on the window.
  final WorkspaceContext workspace;

  /// Its icon and what it is, in the bar along the top.
  final IconData icon;

  /// See [icon].
  final String title;

  /// The file, a project path.
  final String path;

  /// The settings as they are on disk.
  final T saved;

  /// Writes the settings. What it throws is shown, and they stay unsaved.
  final Future<void> Function(T settings) onSave;

  /// The rows on the left: [T] as it is now, and what to call with it
  /// changed, each call an undo step.
  final List<Widget> Function(
    BuildContext context,
    T settings,
    void Function(T next) edit,
  )
  panel;

  /// The right side, for the settings as they are now.
  final Widget Function(BuildContext context, T settings) preview;

  /// Told the settings after an edit, an undo and a redo.
  final void Function(T settings)? onChanged;

  /// False for a file that is not the project's to change: its settings are
  /// shown and never saved.
  final bool isWritable;

  /// How wide the left side is.
  final double panelWidth;

  /// A row of the left side: what it is and the control for it.
  static Widget row(String label, Widget field) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: Row(
      children: [
        SizedBox(width: 92, child: Text(label, style: _small)),
        Expanded(
          child: Align(alignment: Alignment.centerLeft, child: field),
        ),
      ],
    ),
  );

  /// A few words on the left side, under a row.
  static Widget note(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
    child: Text(text, style: _small),
  );

  static TextStyle get _small =>
      TextStyle(color: EditorTheme.textMuted, fontSize: 11);

  @override
  State<ImportSettingsWindow<T>> createState() =>
      ImportSettingsWindowState<T>();
}

/// The state of an [ImportSettingsWindow]; public for tests.
class ImportSettingsWindowState<T extends Object>
    extends State<ImportSettingsWindow<T>> {
  late T _saved = widget.saved;
  late final List<T> _history = [widget.saved];
  int _at = 0;
  String? _problem;

  /// The settings as they are now.
  T get settings => _history[_at];

  /// Whether they differ from what is on disk.
  bool get dirty => widget.isWritable && settings != _saved;

  @override
  void initState() {
    super.initState();
    widget.workspace.setCloseGuard?.call(
      () async => mayLeaveUnsaved(context, dirty: dirty, save: save),
    );
  }

  /// Changes the settings, as one undo step.
  void edit(T next) {
    if (next == settings) return;
    _history
      ..removeRange(_at + 1, _history.length)
      ..add(next);
    _go(_history.length - 1);
  }

  /// Steps back through the edits.
  void undo() {
    if (_at > 0) _go(_at - 1);
  }

  /// Steps forward again.
  void redo() {
    if (_at < _history.length - 1) _go(_at + 1);
  }

  void _go(int at) {
    setState(() => _at = at);
    widget.onChanged?.call(settings);
  }

  /// Writes the settings; whether it went through.
  Future<bool> save() async {
    if (!widget.isWritable) return false;
    final current = settings;
    try {
      await widget.onSave(current);
      _saved = current;
      if (mounted) setState(() => _problem = null);
      return true;
    } on Object catch (error) {
      if (mounted) setState(() => _problem = 'Not saved: $error');
      return false;
    }
  }

  Future<void> _close() async {
    if (await mayLeaveUnsaved(context, dirty: dirty, save: save)) {
      widget.workspace.onClose();
    }
  }

  KeyEventResult _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || !EditorKeys.primaryPressed) {
      return KeyEventResult.ignored;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.keyZ
          when HardwareKeyboard.instance.isShiftPressed:
      case LogicalKeyboardKey.keyY:
        redo();
      case LogicalKeyboardKey.keyZ:
        undo();
      case LogicalKeyboardKey.keyS:
        unawaited(save());
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => WorkspaceKeyScope(
    onKey: _onKey,
    child: ColoredBox(
      color: EditorTheme.panelBg,
      child: Column(
        children: [
          WorkspaceHeader(
            icon: widget.icon,
            title: widget.title,
            file: widget.path.substring(widget.path.lastIndexOf('/') + 1),
            dirty: dirty,
            onSave: widget.isWritable ? save : null,
            onUndo: _at > 0 ? undo : null,
            onRedo: _at < _history.length - 1 ? redo : null,
            fullScreen: widget.workspace.fullScreen,
            onToggleFullScreen: widget.workspace.onToggleFullScreen,
            onClose: _close,
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: widget.panelWidth,
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 12),
                    children: [
                      if (!widget.isWritable)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: ImportSettingsWindow.note(
                            "A package's file: its settings are the "
                            "package's, shown here and not saved.",
                          ),
                        ),
                      ...widget.panel(context, settings, edit),
                      if (_problem case final problem?)
                        ImportSettingsWindow.note(problem),
                    ],
                  ),
                ),
                VerticalDivider(width: 1, color: EditorTheme.border),
                Expanded(child: widget.preview(context, settings)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
