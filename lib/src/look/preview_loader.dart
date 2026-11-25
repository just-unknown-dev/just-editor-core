import 'package:flutter/material.dart';

import 'editor_theme.dart';

/// What a preview window shows while its model (a 3-D model, a skeleton,
/// an atlas) is read: a spinner in the accent and, under it, [label].
class PreviewLoader extends StatelessWidget {
  /// A spinner over [label].
  const PreviewLoader({super.key, this.label = 'Loading…'});

  /// What is being read, in a few words.
  final String label;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: EditorTheme.accent,
            semanticsLabel: label,
          ),
        ),
        if (label.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: EditorTheme.textMuted),
          ),
        ],
      ],
    ),
  );
}
