import 'package:flutter/material.dart';

import '../look/look.dart';
import 'graph_view_controller.dart';

/// A small bar to float over a [GraphCanvas]: zoom out, the zoom (press it
/// for 100%), zoom in, and — with [onFrame] — frame everything. For those
/// who don't know the wheel and the keys, and to say how far in it is.
class GraphViewControls extends StatelessWidget {
  /// The controls of [controller]'s view; [onFrame] frames the graph
  /// (`GraphCanvasState.frame`), its button hidden when null.
  const GraphViewControls({super.key, required this.controller, this.onFrame});

  /// The view they zoom.
  final GraphViewController controller;

  /// Frames every node; no button when null.
  final VoidCallback? onFrame;

  /// How much a press of − or + zooms.
  static const double step = 1.25;

  void _zoomBy(double factor) =>
      controller.zoomAt(controller.viewport.center(Offset.zero), factor);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: EditorTheme.panelRaised.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: EditorTheme.textPrimary.withValues(alpha: 0.10),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x55000000),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      // Its own sheet for the press splashes, wherever it floats.
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            EditorIconButton(
              icon: Icons.remove_rounded,
              tooltip: 'Zoom out',
              iconSize: 15,
              onTap: controller.zoom <= GraphViewController.minZoom
                  ? null
                  : () => _zoomBy(1 / step),
            ),
            Tooltip(
              message: 'Back to 100%',
              waitDuration: EditorMetrics.tooltipWait,
              child: InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: () => _zoomBy(1 / controller.zoom),
                child: SizedBox(
                  width: 42,
                  child: Text(
                    '${(controller.zoom * 100).round()}%',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: EditorTheme.textSecondary,
                      fontSize: EditorMetrics.fontLabel,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
            EditorIconButton(
              icon: Icons.add_rounded,
              tooltip: 'Zoom in',
              iconSize: 15,
              onTap: controller.zoom >= GraphViewController.maxZoom
                  ? null
                  : () => _zoomBy(step),
            ),
            if (onFrame != null) ...[
              Container(
                width: 1,
                height: 16,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                color: EditorTheme.textPrimary.withValues(alpha: 0.10),
              ),
              EditorIconButton(
                icon: Icons.fit_screen_outlined,
                tooltip: 'Frame everything (A)',
                iconSize: 15,
                onTap: onFrame,
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
