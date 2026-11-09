import 'package:flutter/widgets.dart';

/// One node of a [GraphCanvas]: a widget the caller builds, at a rectangle
/// of the graph. The canvas places it, scales it with the view, and turns
/// presses on it into selections and moves; what it shows (selected or not,
/// lit while live) is the caller's.
class GraphNode {
  /// A node called [id] showing [child] at [rect], in graph coordinates.
  const GraphNode({
    required this.id,
    required this.rect,
    required this.child,
    this.movable = true,
    this.inPin,
    this.outPin,
  });

  /// What it is to the caller: a state's name, a key. Unique on the canvas.
  final Object id;

  /// Where it is, in graph coordinates.
  final Rect rect;

  /// What it shows.
  final Widget child;

  /// Whether dragging it moves it.
  final bool movable;

  /// Where a [GraphLinkStyle.curved] link comes into it — its in pin —
  /// from its top left, in graph units; the middle of its left side when
  /// null.
  final Offset? inPin;

  /// Where a [GraphLinkStyle.curved] link leaves it — its out pin — from
  /// its top left, in graph units; the middle of its right side when null.
  final Offset? outPin;
}

/// How a [GraphLink] is drawn.
enum GraphLinkStyle {
  /// A straight line between the nodes' edges, with its arrow halfway
  /// (Unity's state machines).
  straight,

  /// A wire, Unreal's Blueprint way: out of one node's out pin
  /// rightwards, into the next's in pin from the left
  /// ([GraphNode.outPin], [GraphNode.inPin]). Going back left — or round
  /// to its own node — it is drawn square with round corners and kept out
  /// of every node: out to the right, along a lane over the nodes, under
  /// them or through a gap between them, and in from the left. Its arrow
  /// is at its end, and left out when the end is a pin, which says the way
  /// itself.
  curved,
}

/// An arrow from one node to another.
class GraphLink {
  /// A link called [id] from node [from] to node [to].
  const GraphLink({
    required this.id,
    required this.from,
    required this.to,
    this.color,
    this.width = 2,
    this.dashed = false,
    this.count = 1,
    this.progress,
    this.style = GraphLinkStyle.straight,
  });

  /// What it is to the caller. Unique on the canvas.
  final Object id;

  /// The node it leaves.
  final Object from;

  /// The node it enters. The same as [from] draws a loop.
  final Object to;

  /// Its colour; the theme's when null.
  final Color? color;

  /// Its width in graph units.
  final double width;

  /// Whether it is drawn dashed (a muted transition, say).
  final bool dashed;

  /// How many links it stands for: more than one draws a ×N badge.
  final int count;

  /// How far along it something is travelling, 0–1 (a crossfade), drawn
  /// bright to there; null for nothing.
  final double? progress;

  /// How it is drawn.
  final GraphLinkStyle style;
}

/// A box drawn behind nodes, grouping them: a comment.
class GraphComment {
  /// A comment called [id] saying [text] at [rect], in graph coordinates.
  const GraphComment({
    required this.id,
    required this.rect,
    this.text = '',
    this.color,
  });

  /// What it is to the caller. Unique on the canvas.
  final Object id;

  /// Where it is, in graph coordinates.
  final Rect rect;

  /// What it says, along its top.
  final String text;

  /// Its colour; the theme's when null.
  final Color? color;
}
