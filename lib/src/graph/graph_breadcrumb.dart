import 'package:flutter/material.dart';

import '../look/look.dart';

/// Where a graph editor is in nested graphs — `Base Layer › Locomotion ›
/// Air` — each name but the last a way back up.
class GraphBreadcrumb extends StatelessWidget {
  /// The [crumbs], outermost first; [onTap] goes to the one at an index.
  const GraphBreadcrumb({super.key, required this.crumbs, this.onTap});

  /// The names, outermost first.
  final List<String> crumbs;

  /// Goes to the crumb at an index (never the last: that is where it is).
  final void Function(int index)? onTap;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var i = 0; i < crumbs.length; i++) {
      final last = i == crumbs.length - 1;
      if (i > 0) {
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Icon(
              Icons.chevron_right_rounded,
              size: 14,
              color: EditorTheme.textMuted,
            ),
          ),
        );
      }
      final label = Text(
        crumbs[i],
        style: TextStyle(
          fontSize: 12,
          fontWeight: last ? FontWeight.w700 : FontWeight.w500,
          color: last ? EditorTheme.textPrimary : EditorTheme.textSecondary,
        ),
      );
      children.add(
        last || onTap == null
            ? label
            : MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(onTap: () => onTap!(i), child: label),
              ),
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}
