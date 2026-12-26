import 'dart:math' as math;
import 'dart:typed_data';

import 'package:just_game_engine/just_game_engine.dart' as jge;
import 'package:meta/meta.dart' show internal;

/// A triangle list's triangles in boxes within boxes, so a ray looks at the
/// few it passes near and not at every one: what makes a click on a model
/// of a hundred thousand triangles cost what one of a hundred does.
///
/// Made for a list that does not change ([of] keeps it with the list), by
/// halving the triangles along the longest side of their box until a few
/// are left; each box is halved when a ray first gets to it, so the first
/// click on a big model waits for little.
@internal
final class TriangleTree {
  TriangleTree._(this._positions, this._indices) {
    _build();
  }

  /// Fewest triangles a tree is made for: below it, looking at every one is
  /// as quick.
  static const int worthwhile = 128;

  /// Most triangles left in one box.
  static const int _leaf = 6;

  static final Expando<TriangleTree> _kept = Expando('TriangleTree');

  /// The tree of [geometry], made the first time it is asked for; null for
  /// one too small to need it.
  static TriangleTree? of(jge.ModelGeometry geometry) {
    if (geometry.triangleCount < worthwhile) return null;
    final known = _kept[geometry.indices];
    if (known != null && identical(known._positions, geometry.positions)) {
      return known;
    }
    return _kept[geometry.indices] = TriangleTree._(
      geometry.positions,
      geometry.indices,
    );
  }

  final Float32List _positions;
  final Uint32List _indices;

  // The triangles, by number, in the order the boxes hold them; and the
  // middle of each.
  late final Int32List _order;
  late final Float64List _middle;

  // Each box: its corners (six numbers), where its triangles start in
  // [_order], how many there are, and the first of the two boxes in it (the
  // second comes right after): -1 until a ray first gets to it, and for
  // good when it has few triangles.
  late final Float64List _boxes;
  late final Int32List _start;
  late final Int32List _count;
  late final Int32List _inside;
  int _nodes = 0;

  /// How many boxes there are so far.
  int get length => _nodes;

  void _build() {
    final n = _indices.length ~/ 3;
    _order = Int32List(n);
    _middle = Float64List(n * 3);
    for (var i = 0; i < n; i++) {
      _order[i] = i;
      final a = _indices[i * 3] * 3,
          b = _indices[i * 3 + 1] * 3,
          c = _indices[i * 3 + 2] * 3;
      for (var k = 0; k < 3; k++) {
        _middle[i * 3 + k] =
            (_positions[a + k] + _positions[b + k] + _positions[c + k]) / 3;
      }
    }
    // Halves end with at least _leaf / 2 triangles each.
    final most = 4 * (n ~/ _leaf + 1) + 1;
    _boxes = Float64List(most * 6);
    _start = Int32List(most);
    _count = Int32List(most);
    _inside = Int32List(most);
    _box(0, n);
  }

  /// A box round the triangles from [from] up to [to].
  void _box(int from, int to) {
    final node = _nodes++, o = node * 6, p = _positions, box = _boxes;
    _start[node] = from;
    _count[node] = to - from;
    _inside[node] = -1;
    for (var k = 0; k < 3; k++) {
      var lo = double.infinity, hi = double.negativeInfinity;
      for (var i = from; i < to; i++) {
        final t = _order[i] * 3;
        final a = p[_indices[t] * 3 + k],
            b = p[_indices[t + 1] * 3 + k],
            c = p[_indices[t + 2] * 3 + k];
        if (a < lo) lo = a;
        if (b < lo) lo = b;
        if (c < lo) lo = c;
        if (a > hi) hi = a;
        if (b > hi) hi = b;
        if (c > hi) hi = c;
      }
      // A little wider than its triangles: a ray along a flat one's edge
      // must not slip by for rounding.
      final pad = (hi - lo) * 1e-6 + math.max(lo.abs(), hi.abs()) * 1e-7 + 1e-9;
      box[o + k] = lo - pad;
      box[o + 3 + k] = hi + pad;
    }
  }

  /// The first of the two boxes in [node], made now if they are not yet;
  /// -1 for one with few triangles.
  int _halvesOf(int node) {
    if (_inside[node] >= 0 || _count[node] <= _leaf) return _inside[node];
    final o = node * 6;
    var axis = 0;
    var widest = 0.0;
    for (var k = 0; k < 3; k++) {
      final w = _boxes[o + 3 + k] - _boxes[o + k];
      if (w > widest) {
        widest = w;
        axis = k;
      }
    }
    final from = _start[node], to = from + _count[node];
    final half = (from + to) >> 1;
    _halve(from, to - 1, half, axis, _middle);
    final first = _nodes;
    _box(from, half);
    _box(half, to);
    return _inside[node] = first;
  }

  /// Puts the triangles whose middles come first along [axis] before [half]
  /// and the others after it (quickselect).
  void _halve(int lo, int hi, int half, int axis, Float64List middle) {
    double at(int i) => middle[_order[i] * 3 + axis];
    while (lo < hi) {
      final pivot = at((lo + hi) >> 1);
      var i = lo, j = hi;
      while (i <= j) {
        while (at(i) < pivot) {
          i++;
        }
        while (at(j) > pivot) {
          j--;
        }
        if (i <= j) {
          final t = _order[i];
          _order[i++] = _order[j];
          _order[j--] = t;
        }
      }
      if (half <= j) {
        hi = j;
      } else if (half >= i) {
        lo = i;
      } else {
        return;
      }
    }
  }

  // Boxes still to look in, and where the ray enters them.
  final Int32List _open = Int32List(64);
  final Float64List _enter = Float64List(64);

  /// Offers [test] the triangles the ray from [origin] along [direction]
  /// may meet, by number, nearer boxes first; [test] says how far along the
  /// first one met so far is, and boxes beyond that are left out.
  void along(
    jge.Vector3 origin,
    jge.Vector3 direction,
    double Function(int triangle) test,
  ) {
    final ox = origin.x, oy = origin.y, oz = origin.z;
    final ix = 1 / direction.x, iy = 1 / direction.y, iz = 1 / direction.z;
    final b = _boxes;
    var best = double.infinity;

    // Where the ray enters box [node]: infinity when it misses it.
    double enter(int node) {
      final o = node * 6;
      var t0 = 0.0, t1 = best;
      for (var k = 0; k < 3; k++) {
        final from = k == 0 ? ox : (k == 1 ? oy : oz);
        final inverse = k == 0 ? ix : (k == 1 ? iy : iz);
        if (inverse.isInfinite) {
          // Along the box's sides: in between them or not at all.
          if (from < b[o + k] || from > b[o + 3 + k]) return double.infinity;
          continue;
        }
        var lo = (b[o + k] - from) * inverse;
        var hi = (b[o + 3 + k] - from) * inverse;
        if (lo > hi) (lo, hi) = (hi, lo);
        if (lo > t0) t0 = lo;
        if (hi < t1) t1 = hi;
        if (t0 > t1) return double.infinity;
      }
      return t0;
    }

    var top = 0;
    final first = enter(0);
    if (first == double.infinity) return;
    _open[top] = 0;
    _enter[top++] = first;
    while (top > 0) {
      final node = _open[--top];
      if (_enter[top] > best) continue;
      final left = _halvesOf(node), right = left + 1;
      if (left < 0) {
        final start = _start[node], end = start + _count[node];
        for (var i = start; i < end; i++) {
          best = test(_order[i]);
        }
        continue;
      }
      final tl = enter(left), tr = enter(right);
      // The nearer one last, so it is looked in first.
      final leftFirst = tl <= tr;
      final far = leftFirst ? right : left, tf = leftFirst ? tr : tl;
      final near = leftFirst ? left : right, tn = leftFirst ? tl : tr;
      if (tf != double.infinity) {
        _open[top] = far;
        _enter[top++] = tf;
      }
      if (tn != double.infinity) {
        _open[top] = near;
        _enter[top++] = tn;
      }
    }
  }
}
