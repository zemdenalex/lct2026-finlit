import 'depth.dart';

/// Where an item lives.
enum ItemLayer {
  /// Lies on the floor under everything; does not block walking or
  /// furniture; rugs may not overlap each other.
  rug,

  /// Stands on the floor, blocks walking, sorted by depth with Finni.
  floor,

  /// Hangs on one of the two back walls.
  wall,

  /// Hangs from the ceiling above a floor cell; blocks nothing on the floor.
  ceiling,
}

/// Which back wall: left = plane x = 0 (along y), right = plane y = 0.
enum WallSide { left, right }

class ItemDef {
  const ItemDef({
    required this.id,
    required this.name,
    required this.layer,
    this.w = 1,
    this.d = 1,
    this.height = 30,
    this.lift = 0,
    this.sprite,
    this.count = 1,
  });

  final String id;
  final String name;
  final ItemLayer layer;

  /// Footprint along x and y in cells (rotation 0). For wall items [w] is
  /// the length along the wall.
  final int w;
  final int d;

  /// Visual height in logical px (box items, hit-test silhouette).
  final double height;

  /// Height above the floor where a wall item starts (px).
  final double lift;

  /// Existing game art (asset path), drawn instead of procedural boxes.
  final String? sprite;

  /// How many of this item the shelf holds.
  final int count;

  bool get blocks => layer == ItemLayer.floor;
}

const String _items = 'assets/art/hires/gen/items';

/// 18 items: 3×2 sofa, 1×3 bookcase, 3×3 rug, wall picture / clock /
/// shelf, ceiling lamp, and the iso-readable game art (beds 2, desk 18).
const List<ItemDef> catalog = <ItemDef>[
  ItemDef(
      id: 'bed',
      name: 'Кровать',
      layer: ItemLayer.floor,
      w: 3,
      d: 2,
      height: 44,
      sprite: '$_items/skin_bed__2a@4x.webp'),
  ItemDef(
      id: 'desk',
      name: 'Стол с компьютером',
      layer: ItemLayer.floor,
      w: 2,
      d: 2,
      height: 44,
      sprite: '$_items/skin_desk__18a@4x.webp'),
  ItemDef(
      id: 'sofa',
      name: 'Диван',
      layer: ItemLayer.floor,
      w: 3,
      d: 2,
      height: 34),
  ItemDef(
      id: 'bookcase',
      name: 'Стеллаж',
      layer: ItemLayer.floor,
      w: 1,
      d: 3,
      height: 84),
  ItemDef(
      id: 'wardrobe',
      name: 'Шкаф',
      layer: ItemLayer.floor,
      w: 2,
      d: 1,
      height: 92),
  ItemDef(
      id: 'table',
      name: 'Столик',
      layer: ItemLayer.floor,
      w: 2,
      d: 2,
      height: 30),
  ItemDef(
      id: 'chair', name: 'Стул', layer: ItemLayer.floor, height: 40, count: 2),
  ItemDef(
      id: 'plant',
      name: 'Цветок',
      layer: ItemLayer.floor,
      height: 46,
      count: 2),
  ItemDef(id: 'floor_lamp', name: 'Торшер', layer: ItemLayer.floor, height: 70),
  ItemDef(
      id: 'bear',
      name: 'Мишка',
      layer: ItemLayer.floor,
      height: 30,
      sprite: '$_items/decor_bear__40a@4x.webp'),
  ItemDef(
      id: 'globe',
      name: 'Глобус',
      layer: ItemLayer.floor,
      height: 34,
      sprite: '$_items/decor_globe__34a@4x.webp'),
  ItemDef(
      id: 'rug_big',
      name: 'Ковёр 3×3',
      layer: ItemLayer.rug,
      w: 3,
      d: 3,
      height: 0),
  ItemDef(
      id: 'rug_round',
      name: 'Круглый коврик',
      layer: ItemLayer.rug,
      w: 2,
      d: 2,
      height: 0,
      sprite: '$_items/decor_rug__33a@4x.webp'),
  ItemDef(
      id: 'runner',
      name: 'Дорожка',
      layer: ItemLayer.rug,
      w: 1,
      d: 3,
      height: 0),
  ItemDef(
      id: 'picture',
      name: 'Картина',
      layer: ItemLayer.wall,
      w: 2,
      height: 30,
      lift: 44),
  ItemDef(
      id: 'clock', name: 'Часы', layer: ItemLayer.wall, height: 22, lift: 56),
  ItemDef(
      id: 'wall_shelf',
      name: 'Полка с книгами',
      layer: ItemLayer.wall,
      w: 2,
      height: 22,
      lift: 40),
  ItemDef(
      id: 'ceiling_lamp',
      name: 'Люстра',
      layer: ItemLayer.ceiling,
      height: 24,
      count: 2),
];

ItemDef defById(String id) => catalog.firstWhere((ItemDef d) => d.id == id);

class Placed {
  Placed({
    required this.uid,
    required this.def,
    required this.x,
    required this.y,
    this.rot = false,
    this.side = WallSide.left,
  });

  final int uid;
  final ItemDef def;

  /// Floor/rug/ceiling: cell with the smallest x and y.
  /// Wall: [x] is the position along the wall, [y] is unused.
  int x;
  int y;

  /// Rotated by 90° (w and d swapped, sprite mirrored).
  bool rot;

  WallSide side;

  int get fw => rot ? def.d : def.w;
  int get fd => rot ? def.w : def.d;
  int get x1 => x + fw;
  int get y1 => y + fd;

  Placed copy() => Placed(uid: uid, def: def, x: x, y: y, rot: rot, side: side);

  DepthBox get depthBox => DepthBox(
      x0: x.toDouble(),
      y0: y.toDouble(),
      x1: x1.toDouble(),
      y1: y1.toDouble(),
      tie: uid);

  Map<String, Object?> toJson() => <String, Object?>{
        'uid': uid,
        'id': def.id,
        'x': x,
        'y': y,
        'rot': rot,
        'side': side.name,
      };
}

/// The room: floor cols×rows, fixed door (left wall) and window (right
/// wall), and the placed items.
class RoomModel {
  RoomModel({this.cols = 12, this.rows = 10, List<Placed>? items})
      : items = items ?? <Placed>[];

  final int cols;
  final int rows;
  final List<Placed> items;

  /// Door on the left wall: interval along y.
  static const int doorU0 = 6;
  static const int doorU1 = 8;

  /// Window on the right wall: interval along x.
  static const int windowU0 = 4;
  static const int windowU1 = 8;

  /// Floor cells in front of the door stay free for furniture.
  bool isDoorway(int x, int y) => x == 0 && y >= doorU0 && y < doorU1;

  int wallLen(WallSide s) => s == WallSide.left ? rows : cols;

  int _nextUid = 1;

  int nextUid() {
    for (final Placed p in items) {
      if (p.uid >= _nextUid) _nextUid = p.uid + 1;
    }
    return _nextUid++;
  }

  int placedCount(ItemDef def) =>
      items.where((Placed p) => p.def.id == def.id).length;

  int left(ItemDef def) => def.count - placedCount(def);

  static bool _overlap(int a0, int a1, int b0, int b1) => a0 < b1 && b0 < a1;

  /// Whether [p] may stand where it is. [ignoreUid] — the item being moved.
  bool canPlace(Placed p, {int? ignoreUid}) {
    final ItemDef def = p.def;
    if (def.layer == ItemLayer.wall) {
      final int len = wallLen(p.side);
      if (p.x < 0 || p.x + def.w > len) return false;
      if (p.side == WallSide.left &&
          _overlap(p.x, p.x + def.w, doorU0, doorU1)) {
        return false;
      }
      if (p.side == WallSide.right &&
          _overlap(p.x, p.x + def.w, windowU0, windowU1)) {
        return false;
      }
      for (final Placed o in items) {
        if (o.uid == p.uid || o.uid == ignoreUid) continue;
        if (o.def.layer != ItemLayer.wall || o.side != p.side) continue;
        if (_overlap(p.x, p.x + def.w, o.x, o.x + o.def.w)) return false;
      }
      return true;
    }
    if (p.x < 0 || p.y < 0 || p.x1 > cols || p.y1 > rows) return false;
    if (def.layer == ItemLayer.floor) {
      for (int cx = p.x; cx < p.x1; cx++) {
        for (int cy = p.y; cy < p.y1; cy++) {
          if (isDoorway(cx, cy)) return false;
        }
      }
    }
    for (final Placed o in items) {
      if (o.uid == p.uid || o.uid == ignoreUid) continue;
      if (o.def.layer != def.layer) continue; // rug under sofa is fine
      if (_overlap(p.x, p.x1, o.x, o.x1) && _overlap(p.y, p.y1, o.y, o.y1)) {
        return false;
      }
    }
    return true;
  }

  /// Cells Finni cannot step on.
  List<List<bool>> blockedGrid({int? ignoreUid}) {
    final List<List<bool>> g =
        List<List<bool>>.generate(cols, (_) => List<bool>.filled(rows, false));
    for (final Placed p in items) {
      if (!p.def.blocks || p.uid == ignoreUid) continue;
      for (int cx = p.x; cx < p.x1; cx++) {
        for (int cy = p.y; cy < p.y1; cy++) {
          if (cx >= 0 && cx < cols && cy >= 0 && cy < rows) g[cx][cy] = true;
        }
      }
    }
    return g;
  }

  /// First valid spot for a new [def], searched outward from (cx, cy).
  Placed? findSpot(ItemDef def, {int cx = 6, int cy = 5}) {
    final int uid = nextUid();
    final List<Placed> candidates = <Placed>[];
    if (def.layer == ItemLayer.wall) {
      for (final WallSide s in WallSide.values) {
        for (int u = 0; u < wallLen(s); u++) {
          candidates.add(Placed(uid: uid, def: def, x: u, y: 0, side: s));
        }
      }
      candidates.sort((Placed a, Placed b) {
        final int da = (a.x - (a.side == WallSide.left ? cy : cx)).abs();
        final int db = (b.x - (b.side == WallSide.left ? cy : cx)).abs();
        return da.compareTo(db);
      });
    } else {
      for (int x = 0; x < cols; x++) {
        for (int y = 0; y < rows; y++) {
          candidates.add(Placed(uid: uid, def: def, x: x, y: y));
        }
      }
      candidates.sort((Placed a, Placed b) {
        final int da = (a.x - cx).abs() + (a.y - cy).abs();
        final int db = (b.x - cx).abs() + (b.y - cy).abs();
        return da != db ? da.compareTo(db) : a.x.compareTo(b.x);
      });
    }
    for (final Placed c in candidates) {
      if (canPlace(c)) return c;
    }
    return null;
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'v': 1,
        'items': <Object?>[for (final Placed p in items) p.toJson()],
      };

  /// Reads a saved layout; items that no longer fit (unknown id, out of
  /// bounds, collision, over the count) go back to the shelf.
  static RoomModel fromJson(Map<String, Object?> json) {
    final RoomModel m = RoomModel();
    final Object? raw = json['items'];
    if (raw is! List<Object?>) return m;
    for (final Object? e in raw) {
      if (e is! Map<String, Object?>) continue;
      final Object? id = e['id'];
      final Object? uid = e['uid'];
      final Object? x = e['x'];
      final Object? y = e['y'];
      if (id is! String || uid is! int || x is! int || y is! int) continue;
      final ItemDef? def = catalog.where((ItemDef d) => d.id == id).firstOrNull;
      if (def == null || m.left(def) <= 0) continue;
      if (m.items.any((Placed p) => p.uid == uid)) continue;
      final Placed p = Placed(
        uid: uid,
        def: def,
        x: x,
        y: y,
        rot: e['rot'] == true,
        side: e['side'] == 'right' ? WallSide.right : WallSide.left,
      );
      if (m.canPlace(p)) m.items.add(p);
    }
    return m;
  }

  /// The starting layout and the target of «Сбросить».
  static RoomModel initial() {
    final RoomModel m = RoomModel();
    int uid = 1;
    void put(String id, int x, int y,
        {bool rot = false, WallSide side = WallSide.left}) {
      final Placed p = Placed(
          uid: uid++, def: defById(id), x: x, y: y, rot: rot, side: side);
      assert(m.canPlace(p), 'initial layout: $id at $x,$y');
      m.items.add(p);
    }

    put('rug_big', 4, 4);
    put('bed', 0, 0, rot: true); // headboard against the right wall
    put('bookcase', 0, 3);
    put('desk', 9, 0);
    put('sofa', 4, 7);
    put('table', 5, 4);
    put('plant', 8, 0);
    put('floor_lamp', 11, 5);
    put('picture', 4, 0, side: WallSide.left);
    put('clock', 9, 0, side: WallSide.right);
    put('ceiling_lamp', 5, 5);
    return m;
  }
}
