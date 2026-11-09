/// A canvas for node-graph editors — a state machine, a dialogue, a shader
/// — that knows nothing of what the graph means: [GraphCanvas] shows the
/// nodes a tool builds, draws the links and comments between them, pans
/// and zooms ([GraphViewController]), and says what the user did; with a
/// [GraphMinimap] and a [GraphBreadcrumb] for graphs inside graphs. Like
/// `kit.dart`, it needs only Flutter and the editor's look.
library;

export 'src/graph/graph.dart';
