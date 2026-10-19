import 'dart:math' as math;

typedef Cell = (int, int);

const List<Cell> _dirs = <Cell>[
  (1, 0), (-1, 0), (0, 1), (0, -1), //
  (1, 1), (1, -1), (-1, 1), (-1, -1),
];

bool _free(List<List<bool>> blocked, int x, int y) =>
    x >= 0 &&
    y >= 0 &&
    x < blocked.length &&
    y < blocked[0].length &&
    !blocked[x][y];

/// Neighbours of [c]: 8 directions, but a diagonal step only when both
/// orthogonal cells are free (no corner cutting — Finni's ±0.25 box never
/// clips a furniture corner, so the depth order cannot flicker mid-step).
Iterable<(Cell, double)> _next(List<List<bool>> blocked, Cell c) sync* {
  for (final Cell d in _dirs) {
    final int nx = c.$1 + d.$1;
    final int ny = c.$2 + d.$2;
    if (!_free(blocked, nx, ny)) continue;
    final bool diag = d.$1 != 0 && d.$2 != 0;
    if (diag &&
        (!_free(blocked, c.$1 + d.$1, c.$2) ||
            !_free(blocked, c.$1, c.$2 + d.$2))) {
      continue;
    }
    yield ((nx, ny), diag ? math.sqrt2 : 1.0);
  }
}

/// Dijkstra distances from [start] over free cells (120 cells: no heap
/// needed).
Map<Cell, double> distancesFrom(List<List<bool>> blocked, Cell start) {
  final Map<Cell, double> dist = <Cell, double>{start: 0};
  final Set<Cell> done = <Cell>{};
  while (true) {
    Cell? best;
    double bd = double.infinity;
    dist.forEach((Cell c, double d) {
      if (!done.contains(c) && d < bd) {
        best = c;
        bd = d;
      }
    });
    final Cell? cur = best;
    if (cur == null) break;
    done.add(cur);
    for (final (Cell n, double w) in _next(blocked, cur)) {
      final double nd = bd + w;
      if (nd < (dist[n] ?? double.infinity)) dist[n] = nd;
    }
  }
  return dist;
}

/// Shortest path from [start] to [goal] (both included), or null if [goal]
/// is blocked or unreachable.
List<Cell>? findPath(List<List<bool>> blocked, Cell start, Cell goal) {
  if (!_free(blocked, goal.$1, goal.$2)) return null;
  blocked = _freeStart(blocked, start);
  final Map<Cell, double> dist = distancesFrom(blocked, goal);
  if (!dist.containsKey(start)) return null;
  // Walk downhill from start towards goal on the distance field.
  final List<Cell> path = <Cell>[start];
  Cell cur = start;
  while (cur != goal) {
    Cell? best;
    double bd = dist[cur]!;
    for (final (Cell n, double w) in _next(blocked, cur)) {
      final double? dn = dist[n];
      if (dn == null) continue;
      if (dn + w <= bd + 1e-9 && (best == null || dn < dist[best]!)) {
        best = n;
      }
    }
    if (best == null) return null;
    cur = best;
    bd = dist[cur]!;
    path.add(cur);
  }
  return path;
}

/// Where to walk when the child taps [target]: the target itself if
/// reachable, otherwise the reachable free cell closest to it (tap on a
/// sofa → walk up to the sofa). Null if Finni cannot move at all.
Cell? walkTarget(List<List<bool>> blocked, Cell start, Cell target) {
  blocked = _freeStart(blocked, start);
  final Map<Cell, double> dist = distancesFrom(blocked, start);
  if (dist.containsKey(target)) return target;
  Cell? best;
  double bd = double.infinity;
  for (final Cell c in dist.keys) {
    final double dx = (c.$1 - target.$1).toDouble();
    final double dy = (c.$2 - target.$2).toDouble();
    final double d = dx * dx + dy * dy;
    if (d < bd) {
      bd = d;
      best = c;
    }
  }
  return best;
}

/// Finni may stand on a cell that furniture was just dropped on: let him
/// step off it.
List<List<bool>> _freeStart(List<List<bool>> blocked, Cell start) {
  if (_free(blocked, start.$1, start.$2)) return blocked;
  if (start.$1 < 0 || start.$2 < 0) return blocked;
  if (start.$1 >= blocked.length || start.$2 >= blocked[0].length) {
    return blocked;
  }
  final List<List<bool>> copy = <List<bool>>[
    for (final List<bool> col in blocked) List<bool>.of(col),
  ];
  copy[start.$1][start.$2] = false;
  return copy;
}
