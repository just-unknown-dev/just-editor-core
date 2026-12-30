import 'editor_history.dart';

/// An edit an AI assistant made in the open scene, through the editor's
/// assistant bridge: [command], with who made it.
///
/// A step of its own like any other — Ctrl+Z takes it back — but never
/// folded into the author's steps, nor theirs into it. What the assistant
/// itself may undo is only these.
final class AssistantCommand extends EditorCommand {
  /// [command], made by the assistant called [by].
  AssistantCommand({required this.by, required this.command});

  /// The assistant's name, as it gave it: "Claude Code".
  final String by;

  /// What it did.
  final EditorCommand command;

  /// What was done, and by whom.
  @override
  String get label => '${command.label} ($by)';

  @override
  void redo() => command.redo();

  @override
  void undo() => command.undo();
}
