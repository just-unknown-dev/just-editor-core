// A ray against a triangle list: what picking by a model's or a shape's
// real shape measures with.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_editor_core/just_editor_core.dart';
import 'package:just_editor_core/src/view/triangle_tree.dart';

void main() {
  test('a ray meets the first triangle in its way, either side facing', () {
    final quad = ModelGeometry(
      Float32List.fromList([-1, -1, 4, 1, -1, 4, 1, 1, 4, -1, 1, 4]),
      Uint32List.fromList([0, 1, 2, 0, 2, 3]),
    );
    final t = RayTriangles.nearestHit(quad, Vector3.zero(), Vector3(0, 0, 2));
    expect(t, closeTo(2, 1e-9), reason: 'in units of the direction');
    expect(
      RayTriangles.nearestHit(quad, Vector3(3, 0, 0), Vector3(0, 0, 1)),
      isNull,
    );
    expect(
      RayTriangles.nearestHit(quad, Vector3(0, 0, 8), Vector3(0, 0, -1)),
      closeTo(4, 1e-9),
      reason: 'from behind too',
    );
    expect(
      RayTriangles.nearestHit(quad, Vector3(0, 0, 5), Vector3(0, 0, 1)),
      isNull,
      reason: 'not behind the origin',
    );
  });

  // A bumpy ground of [side] by [side] squares, a metre each, and a wall
  // standing on it (all its triangles in one plane).
  ModelGeometry ground(int side) {
    final random = math.Random(3);
    final positions = <double>[
      for (var z = 0; z <= side; z++)
        for (var x = 0; x <= side; x++) ...[
          x.toDouble(),
          random.nextDouble(),
          z.toDouble(),
        ],
    ];
    final indices = <int>[
      for (var z = 0; z < side; z++)
        for (var x = 0; x < side; x++) ...[
          z * (side + 1) + x,
          z * (side + 1) + x + 1,
          (z + 1) * (side + 1) + x,
          z * (side + 1) + x + 1,
          (z + 1) * (side + 1) + x + 1,
          (z + 1) * (side + 1) + x,
        ],
    ];
    final wall = positions.length ~/ 3;
    for (var x = 0; x <= side; x++) {
      positions.addAll([x.toDouble(), -2, 5, x.toDouble(), 2, 5]);
    }
    for (var x = 0; x < side; x++) {
      final a = wall + x * 2;
      indices.addAll([a, a + 1, a + 2, a + 1, a + 3, a + 2]);
    }
    return ModelGeometry(
      Float32List.fromList(positions),
      Uint32List.fromList(indices),
    );
  }

  // Looking at every triangle, a few at a time so none gets a tree.
  RayTriangleHit? everyOne(ModelGeometry g, Vector3 from, Vector3 along) {
    RayTriangleHit? best;
    const few = 100 * 3;
    for (var i = 0; i < g.indices.length; i += few) {
      final hit = RayTriangles.nearest(
        ModelGeometry(
          g.positions,
          g.indices.sublist(i, math.min(i + few, g.indices.length)),
        ),
        from,
        along,
      );
      if (hit != null && (best == null || hit.t < best.t)) best = hit;
    }
    return best;
  }

  test('a big list, through its tree, is met where every one says', () {
    final mesh = ground(30);
    expect(TriangleTree.of(mesh), isNotNull);
    expect(TriangleTree.of(mesh), same(TriangleTree.of(mesh)), reason: 'kept');
    final random = math.Random(5);
    var hits = 0;
    for (var i = 0; i < 600; i++) {
      final from = Vector3(
        random.nextDouble() * 40 - 5,
        random.nextDouble() * 12 - 10,
        random.nextDouble() * 40 - 5,
      );
      final along = switch (i % 4) {
        // Straight along an axis too, and on the grid's own lines.
        0 => Vector3(0, 1, 0),
        1 => Vector3(0, 0, 1),
        _ => Vector3(
          random.nextDouble() - 0.5,
          random.nextDouble() - 0.3,
          random.nextDouble() - 0.5,
        ),
      };
      if (i % 8 == 0) from.setValues(i % 30, -5, (i ~/ 3) % 30);
      final expected = everyOne(mesh, from, along);
      final found = RayTriangles.nearest(mesh, from, along);
      if (expected == null) {
        expect(found, isNull, reason: 'ray $i');
        continue;
      }
      hits++;
      expect(found!.t, expected.t, reason: 'ray $i');
      expect(found.normal, expected.normal, reason: 'ray $i');
    }
    expect(hits, greaterThan(200));
  });

  test('a big list costs a ray little', () {
    final mesh = ground(200);
    expect(mesh.triangleCount, greaterThan(80000));
    var tested = 0;
    TriangleTree.of(mesh)!.along(
      Vector3(100.3, -9, 60.2),
      Vector3(0.1, 1, 0.3),
      (_) {
        tested++;
        return double.infinity;
      },
    );
    expect(tested, lessThan(200));
  });
}
