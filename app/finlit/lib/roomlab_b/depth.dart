/// Depth order for everything that stands on the floor (furniture, Finni).
///
/// Scheme from `room-iso-razbor.md` §6, all in continuous cell units:
/// - a base is a half-open box [x0,x1)×[y0,y1); Finni is a small box
///   ±0.25 around the feet;
/// - a pair is compared only when their screen intervals of (x − y)
///   overlap strictly (touching does not count);
/// - "a in front of b" when sx + sy > 0, where sx = +1 if a.x0 >= b.x1,
///   −1 if b.x0 >= a.x1, 0 otherwise (same for sy);
/// - the order is a topological sort of those edges (Kahn) with a fixed
///   tie-break (x0 + y0, then [DepthBox.tie]); never `List.sort` with a
///   non-transitive comparator.
library;

class DepthBox {
  const DepthBox({
    required this.x0,
    required this.y0,
    required this.x1,
    required this.y1,
    required this.tie,
  });

  /// Box of radius [r] around a point (Finni, pet).
  factory DepthBox.point(double x, double y,
          {required int tie, double r = 0.25}) =>
      DepthBox(x0: x - r, y0: y - r, x1: x + r, y1: y + r, tie: tie);

  final double x0;
  final double y0;
  final double x1;
  final double y1;

  /// Stable tie-break: unique per object.
  final int tie;

  double get screenLo => x0 - y1;
  double get screenHi => x1 - y0;

  @override
  String toString() => 'DepthBox(x[$x0,$x1) y[$y0,$y1) #$tie)';
}

int _sep(double aLo, double aHi, double bLo, double bHi) {
  if (aLo >= bHi) return 1;
  if (bLo >= aHi) return -1;
  return 0;
}

/// +1 if [a] must be drawn after (in front of) [b], −1 if before, 0 if the
/// pair has no edge (screen intervals do not overlap, or bases overlap).
int depthEdge(DepthBox a, DepthBox b) {
  final bool overlap = a.screenLo < b.screenHi && b.screenLo < a.screenHi;
  if (!overlap) return 0;
  final int s = _sep(a.x0, a.x1, b.x0, b.x1) + _sep(a.y0, a.y1, b.y0, b.y1);
  return s.sign;
}

/// Result of [depthOrder]: draw order (indices into the input) and whether
/// the cycle fallback had to append nodes.
class DepthResult {
  const DepthResult(this.order, {required this.cycleFallback});
  final List<int> order;
  final bool cycleFallback;
}

bool _tieLess(DepthBox a, DepthBox b) {
  final double ka = a.x0 + a.y0;
  final double kb = b.x0 + b.y0;
  if (ka != kb) return ka < kb;
  return a.tie < b.tie;
}

/// Back-to-front order of [boxes].
DepthResult depthOrder(List<DepthBox> boxes) {
  final int n = boxes.length;
  // after[b] = nodes that must be drawn after b.
  final List<List<int>> after = List<List<int>>.generate(n, (_) => <int>[]);
  final List<int> indeg = List<int>.filled(n, 0);
  for (int i = 0; i < n; i++) {
    for (int j = i + 1; j < n; j++) {
      final int e = depthEdge(boxes[i], boxes[j]);
      if (e > 0) {
        after[j].add(i);
        indeg[i]++;
      } else if (e < 0) {
        after[i].add(j);
        indeg[j]++;
      }
    }
  }
  final List<bool> done = List<bool>.filled(n, false);
  final List<int> order = <int>[];
  while (true) {
    int best = -1;
    for (int i = 0; i < n; i++) {
      if (done[i] || indeg[i] > 0) continue;
      if (best < 0 || _tieLess(boxes[i], boxes[best])) best = i;
    }
    if (best < 0) break;
    done[best] = true;
    order.add(best);
    for (final int k in after[best]) {
      indeg[k]--;
    }
  }
  bool fallback = false;
  if (order.length < n) {
    // A cycle: should not happen on one floor (§6 p.5). Draw the rest by
    // tie-break so nothing disappears.
    fallback = true;
    final List<int> rest = <int>[
      for (int i = 0; i < n; i++)
        if (!done[i]) i,
    ];
    for (int a = 0; a < rest.length; a++) {
      for (int b = a + 1; b < rest.length; b++) {
        if (_tieLess(boxes[rest[b]], boxes[rest[a]])) {
          final int t = rest[a];
          rest[a] = rest[b];
          rest[b] = t;
        }
      }
    }
    order.addAll(rest);
  }
  return DepthResult(order, cycleFallback: fallback);
}
