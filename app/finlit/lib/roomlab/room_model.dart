import 'dart:collection';

import 'catalog.dart';
import 'depth.dart';
import 'iso.dart';

/// Where one item stands. Floor and rug items use [x], [y] (origin cell =
/// smallest x and y of the footprint) and [flip]; wall items use [side], [u].
class Placement {
  const Placement.floor(this.id, this.x, this.y, {this.flip = false})
      : side = null,
        u = 0;
  const Placement.wall(this.id, WallSide this.side, this.u)
      : x = 0,
        y = 0,
        flip = false;

  final String id;
  final int x;
  final int y;
  final bool flip;
  final WallSide? side;
  final int u;

  ItemDef get def => roomLabById[id]!;

  /// Footprint size after the flip: a flip mirrors the sprite and swaps the
  /// two sides of the footprint.
  int get fw => flip ? def.d : def.w;
  int get fd => flip ? def.w : def.d;

  int get x1 => x + fw;
  int get y1 => y + fd;

  bool covers(int cx, int cy) => cx >= x && cx < x1 && cy >= y && cy < y1;

  DepthBox get box => DepthBox(id, x.toDouble(), y.toDouble(), x1.toDouble(), y1.toDouble());

  Placement flipped() => Placement.floor(id, x, y, flip: !flip);
  Placement movedTo(int nx, int ny) => Placement.floor(id, nx, ny, flip: flip);

  Map<String, Object?> toJson() => side == null
      ? <String, Object?>{'id': id, 'x': x, 'y': y, 'flip': flip}
      : <String, Object?>{'id': id, 'side': side!.name, 'u': u};
}

/// Why a placement is refused (for the hint under the room).
enum PlaceBlock { ok, outside, overlap, hero, feature }

/// The editable room: what stands where, what was deleted.
class RoomLayout {
  RoomLayout({this.cols = RoomLabSpec.cols, this.rows = RoomLabSpec.rows});

  final int cols;
  final int rows;
  final Map<String, Placement> placed = <String, Placement>{};
  final Set<String> deleted = <String>{};

  /// Items on the shelf, in catalog order.
  List<ItemDef> get inventory => <ItemDef>[
        for (final ItemDef d in roomLabCatalog)
          if (!placed.containsKey(d.id) && !deleted.contains(d.id)) d,
      ];

  /// Default room: a bed, a rug and a plant already stand.
  static RoomLayout initial() => RoomLayout()
    ..placed['bed'] = const Placement.floor('bed', 0, 1)
    ..placed['rug'] = const Placement.floor('rug', 3, 3)
    ..placed['plant'] = const Placement.floor('plant', 7, 0)
    ..placed['clock'] = const Placement.wall('clock', WallSide.right, 1);

  /// Floor rule: inside the room, no overlap with an item of the same layer
  /// (rugs only clash with rugs), not on the hero's cells.
  PlaceBlock checkFloor(Placement p, {Set<(int, int)> hero = const <(int, int)>{}}) {
    if (p.x < 0 || p.y < 0 || p.x1 > cols || p.y1 > rows) return PlaceBlock.outside;
    final bool rug = p.def.layer == ItemLayer.rug;
    for (final Placement o in placed.values) {
      if (o.id == p.id || o.side != null) continue;
      if ((o.def.layer == ItemLayer.rug) != rug) continue;
      if (o.x < p.x1 && p.x < o.x1 && o.y < p.y1 && p.y < o.y1) return PlaceBlock.overlap;
    }
    if (!rug) {
      for (final (int, int) c in hero) {
        if (p.covers(c.$1, c.$2)) return PlaceBlock.hero;
      }
    }
    return PlaceBlock.ok;
  }

  /// Wall rule: inside the wall, not over the door, the window or another
  /// wall item on the same side.
  PlaceBlock checkWall(Placement p) {
    final WallSide side = p.side!;
    final int len = p.def.wallLen;
    if (p.u < 0 || p.u + len > RoomLabSpec.wallLen(side)) return PlaceBlock.outside;
    for (final WallFeature f in roomLabFeatures) {
      if (f.side == side && f.u0 < p.u + len && p.u < f.u0 + f.len) return PlaceBlock.feature;
    }
    for (final Placement o in placed.values) {
      if (o.id == p.id || o.side != side) continue;
      if (o.u < p.u + len && p.u < o.u + o.def.wallLen) return PlaceBlock.overlap;
    }
    return PlaceBlock.ok;
  }

  PlaceBlock check(Placement p, {Set<(int, int)> hero = const <(int, int)>{}}) =>
      p.side == null ? checkFloor(p, hero: hero) : checkWall(p);

  /// Cells blocked for walking: everything standing except rugs.
  Set<(int, int)> blockedCells({String? except}) {
    final Set<(int, int)> out = <(int, int)>{};
    for (final Placement p in placed.values) {
      if (p.side != null || p.def.layer == ItemLayer.rug || p.id == except) continue;
      for (int cx = p.x; cx < p.x1; cx++) {
        for (int cy = p.y; cy < p.y1; cy++) {
          out.add((cx, cy));
        }
      }
    }
    return out;
  }

  /// Floor item standing on a cell (rugs last), or null.
  Placement? itemAtCell(int cx, int cy) {
    Placement? rug;
    for (final Placement p in placed.values) {
      if (p.side != null || !p.covers(cx, cy)) continue;
      if (p.def.layer == ItemLayer.rug) {
        rug = p;
      } else {
        return p;
      }
    }
    return rug;
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'v': 1,
        'placed': <Map<String, Object?>>[for (final Placement p in placed.values) p.toJson()],
        'deleted': deleted.toList(),
      };

  /// Restores a saved layout. Unknown ids are dropped; placements that break
  /// the rules (other room size, overlap) go back to the shelf.
  static RoomLayout fromJson(Map<String, Object?> json) {
    final RoomLayout r = RoomLayout();
    final Object? del = json['deleted'];
    if (del is List<Object?>) {
      for (final Object? id in del) {
        if (id is String && roomLabById.containsKey(id)) r.deleted.add(id);
      }
    }
    final Object? list = json['placed'];
    if (list is! List<Object?>) return r;
    for (final Object? raw in list) {
      if (raw is! Map<Object?, Object?>) continue;
      final Object? id = raw['id'];
      if (id is! String || !roomLabById.containsKey(id) || r.deleted.contains(id)) continue;
      final ItemDef def = roomLabById[id]!;
      Placement? p;
      if (def.isWall) {
        final Object? side = raw['side'];
        final Object? u = raw['u'];
        final WallSide? s = WallSide.values.where((WallSide w) => w.name == side).firstOrNull;
        if (s != null && u is int) p = Placement.wall(id, s, u);
      } else {
        final Object? x = raw['x'];
        final Object? y = raw['y'];
        final Object? flip = raw['flip'];
        if (x is int && y is int) p = Placement.floor(id, x, y, flip: flip == true);
      }
      if (p != null && r.check(p) == PlaceBlock.ok) r.placed[id] = p;
    }
    return r;
  }
}

/// Shortest 4-connected path over free cells, excluding [from], including
/// [to]. Null when [to] is blocked, outside or unreachable. Diagonal steps are
/// not allowed: the hero's ±0.25 box would clip furniture corners and the
/// depth order would lose its axis separation.
List<(int, int)>? findPath(
  (int, int) from,
  (int, int) to,
  Set<(int, int)> blocked, {
  int cols = RoomLabSpec.cols,
  int rows = RoomLabSpec.rows,
}) {
  bool inside((int, int) c) => c.$1 >= 0 && c.$2 >= 0 && c.$1 < cols && c.$2 < rows;
  if (!inside(to) || blocked.contains(to)) return null;
  if (from == to) return <(int, int)>[];
  final Map<(int, int), (int, int)> prev = <(int, int), (int, int)>{};
  final Queue<(int, int)> q = Queue<(int, int)>()..add(from);
  final Set<(int, int)> seen = <(int, int)>{from};
  const List<(int, int)> steps = <(int, int)>[(1, 0), (-1, 0), (0, 1), (0, -1)];
  while (q.isNotEmpty) {
    final (int, int) c = q.removeFirst();
    if (c == to) break;
    for (final (int, int) s in steps) {
      final (int, int) n = (c.$1 + s.$1, c.$2 + s.$2);
      if (!inside(n) || blocked.contains(n) || !seen.add(n)) continue;
      prev[n] = c;
      q.add(n);
    }
  }
  if (!prev.containsKey(to)) return null;
  final List<(int, int)> path = <(int, int)>[];
  for ((int, int)? c = to; c != null && c != from; c = prev[c]) {
    path.add(c);
  }
  return path.reversed.toList();
}

/// Origin cell for a floor item dropped at grid point (gx, gy): the footprint
/// is centred on the finger.
(int, int) dropOrigin(double gx, double gy, int fw, int fd) =>
    ((gx - fw / 2).round(), (gy - fd / 2).round());

/// «Targets» mode: among [targets] the nearest valid origin to [want].
Placement? snapToTarget(RoomLayout room, Placement want, List<(int, int)> targets,
    {Set<(int, int)> hero = const <(int, int)>{}}) {
  Placement? best;
  int bestD = 1 << 30;
  for (final (int, int) t in targets) {
    final Placement p = want.movedTo(t.$1, t.$2);
    if (room.checkFloor(p, hero: hero) != PlaceBlock.ok) continue;
    final int dx = t.$1 - want.x;
    final int dy = t.$2 - want.y;
    final int d = dx * dx + dy * dy;
    if (d < bestD) {
      bestD = d;
      best = p;
    }
  }
  return best;
}
