import 'dart:async';

import '../scope/editor_scope.dart';

/// What a game asks of the changes an AI assistant makes in the editor
/// (`EditorModule.assistantRules`): what a level of it must be, the guide the
/// assistant reads first, and tools of the game's own.
///
/// The editor's assistant bridge holds every change against [check]: one
/// that breaks a rule is taken back before anyone sees it, and the assistant
/// is told which. What the author does by hand is never refused.
final class AssistantRules {
  /// The rules of the game, or the part of it, called [name].
  const AssistantRules({
    required this.name,
    this.guide,
    this.check,
    this.size,
    this.tools = const [],
  });

  /// Whose rules these are: the game's name.
  final String name;

  /// What an assistant reads before it changes a level: the game's rules and
  /// style, in Markdown. Made when asked for.
  final String Function()? guide;

  /// What is wrong with [scene] by this game's rules, in words an assistant
  /// can act on; empty when nothing is. [scene] is the open level as it
  /// would be saved — its `version`, `mode` and `entities` — and is not to
  /// be changed.
  ///
  /// Asked before and after each change, so what was wrong already does not
  /// stop an edit elsewhere: only a problem the change brings does. The
  /// same problem must therefore read the same each time. Keep it quick: it
  /// runs on the UI thread.
  final List<String> Function(EditorScope scope, Map<String, Object?> scene)?
  check;

  /// How heavy a level of this game may be made; null for no limit.
  final AssistantSizeLimits? size;

  /// The game's own tools: a picture drawn in its style, say.
  final List<AssistantTool> tools;
}

/// How heavy an assistant may make a level ([AssistantRules.size]). A change
/// that takes one past a limit is refused; in a level past it already, so is
/// one that adds to it. The author is never stopped.
final class AssistantSizeLimits {
  /// At most [things] entities, [sceneBytes] of scene file and [artBytes]
  /// of files it names; null for no limit.
  const AssistantSizeLimits({this.things, this.sceneBytes, this.artBytes});

  /// The most entities.
  final int? things;

  /// The most bytes of the level's own file, written without spaces.
  final int? sceneBytes;

  /// The most bytes of the files the level names — pictures, sounds,
  /// models — each counted once.
  final int? artBytes;
}

/// A tool of a game's own that an AI assistant can use in the editor
/// ([AssistantRules.tools]).
final class AssistantTool {
  /// The tool [name], described by [description] and [inputs]; [run] does
  /// it.
  const AssistantTool({
    required this.name,
    required this.description,
    required this.run,
    this.inputs = const {},
    this.readOnly = false,
  });

  /// What it is called by: `draw_art`.
  final String name;

  /// What it does and when to use it, for the assistant.
  final String description;

  /// What it takes: each argument's name, and what it is.
  final Map<String, String> inputs;

  /// Whether it changes nothing: such a tool may run while a play-test does.
  final bool readOnly;

  /// Does it with [arguments] and gives what came of it, as plain JSON
  /// values. Throws an [AssistantRefusal] to say why not.
  ///
  /// What it changes in the open scene goes through the scope's history like
  /// any edit.
  ///
  /// Two names in a map it gives back mean something to the editor. `files`
  /// is a list of the project files it wrote (`assets/pixel/pots.json`),
  /// which are read again wherever the level shows them. `png` is a picture
  /// in base64, which the assistant sees beside the rest.
  final FutureOr<Object?> Function(
    EditorScope scope,
    Map<String, Object?> arguments,
  )
  run;
}

/// Something an assistant asked for that is not done, and why, in words it
/// can act on.
final class AssistantRefusal implements Exception {
  /// Not done, because of [why].
  const AssistantRefusal(this.why);

  /// The reason, as the assistant reads it.
  final String why;

  @override
  String toString() => why;
}
