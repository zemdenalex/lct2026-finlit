import 'dart:ui';

import 'iso.dart';

/// Where an item lives. Rugs are a decal layer under everything standing:
/// they do not block walking and furniture may stand on them.
enum ItemLayer { floor, rug, wall }

/// How the procedural stand-in is drawn when no picture is available.
enum ProcShape { box, bed, table, chair, wardrobe, shelf, lamp, plant, rug, frame, clock, wallShelf }

class ItemDef {
  const ItemDef({
    required this.id,
    required this.title,
    required this.layer,
    required this.shape,
    required this.color,
    this.w = 1,
    this.d = 1,
    this.wallLen = 1,
    this.boxH = 30,
    this.asset,
    this.fit = 1.0,
    this.lift = 0,
  });

  final String id;
  final String title;
  final ItemLayer layer;
  final ProcShape shape;
  final Color color;

  /// Footprint in cells along x and y before a flip (floor and rug).
  final int w;
  final int d;

  /// Wall items: slots along the wall.
  final int wallLen;

  /// Height of the procedural box, logical px.
  final double boxH;

  /// Existing game picture (path under assets/). Pictures from Denis come
  /// first: `assets/art/roomlab/<id>@3x.png` (see [RoomLabArt]).
  final String? asset;

  /// Sprite width as a share of the footprint's screen width.
  final double fit;

  /// Sprite bottom shift, logical px (positive = lower).
  final double lift;

  bool get isWall => layer == ItemLayer.wall;
}

/// 13 items: 10 for the floor (one rug), 3 for the walls.
const List<ItemDef> roomLabCatalog = <ItemDef>[
  ItemDef(
      id: 'bed',
      title: 'Кровать',
      layer: ItemLayer.floor,
      shape: ProcShape.bed,
      color: Color(0xFF8E5F3D),
      w: 2,
      boxH: 26,
      asset: 'assets/art/hires/gen/items/skin_bed__3a@4x.webp',
      fit: 1.12,
      lift: 6),
  ItemDef(
      id: 'desk',
      title: 'Стол',
      layer: ItemLayer.floor,
      shape: ProcShape.table,
      color: Color(0xFFA0683F),
      d: 2,
      boxH: 34,
      asset: 'assets/art/hires/gen/items/skin_desk__18a@4x.webp',
      fit: 1.1,
      lift: 4),
  ItemDef(
      id: 'chair',
      title: 'Стул',
      layer: ItemLayer.floor,
      shape: ProcShape.chair,
      color: Color(0xFF4F7F5C),
      boxH: 22),
  ItemDef(
      id: 'wardrobe',
      title: 'Шкаф',
      layer: ItemLayer.floor,
      shape: ProcShape.wardrobe,
      color: Color(0xFFB07A4B),
      w: 2,
      boxH: 96),
  ItemDef(
      id: 'shelf',
      title: 'Полка',
      layer: ItemLayer.floor,
      shape: ProcShape.shelf,
      color: Color(0xFFC89A62),
      boxH: 60,
      asset: 'assets/art/hires/gen/items/room_bookshelf@4x.webp',
      fit: 0.92,
      lift: 2),
  ItemDef(
      id: 'rug',
      title: 'Коврик',
      layer: ItemLayer.rug,
      shape: ProcShape.rug,
      color: Color(0xFFC85A4A),
      w: 2,
      d: 2,
      boxH: 0,
      asset: 'assets/art/hires/gen/items/decor_rug__31a@4x.webp',
      fit: 1.0),
  ItemDef(
      id: 'lamp',
      title: 'Лампа',
      layer: ItemLayer.floor,
      shape: ProcShape.lamp,
      color: Color(0xFF9C7BD6),
      boxH: 56,
      asset: 'assets/art/hires/night/items/light_lava@4x.png',
      fit: 0.5,
      lift: 4),
  ItemDef(
      id: 'plant',
      title: 'Растение',
      layer: ItemLayer.floor,
      shape: ProcShape.plant,
      color: Color(0xFF55AE6E),
      boxH: 44,
      asset: 'assets/art/hires/night/items/plant_fern@4x.png',
      fit: 0.85,
      lift: 6),
  ItemDef(
      id: 'globe',
      title: 'Глобус',
      layer: ItemLayer.floor,
      shape: ProcShape.box,
      color: Color(0xFF3F6E8C),
      boxH: 40,
      asset: 'assets/art/hires/gen/items/decor_globe__34a@4x.webp',
      fit: 0.62,
      lift: 2),
  ItemDef(
      id: 'bear',
      title: 'Мишка',
      layer: ItemLayer.floor,
      shape: ProcShape.box,
      color: Color(0xFFA9724A),
      boxH: 36,
      asset: 'assets/art/hires/gen/items/decor_bear__40a@4x.webp',
      fit: 0.7,
      lift: 2),
  ItemDef(
      id: 'picture',
      title: 'Картина',
      layer: ItemLayer.wall,
      shape: ProcShape.frame,
      color: Color(0xFF3F6E8C),
      wallLen: 2),
  ItemDef(
      id: 'clock',
      title: 'Часы',
      layer: ItemLayer.wall,
      shape: ProcShape.clock,
      color: Color(0xFFF5E1C0)),
  ItemDef(
      id: 'wallshelf',
      title: 'Полка на стене',
      layer: ItemLayer.wall,
      shape: ProcShape.wallShelf,
      color: Color(0xFF8E5F3D),
      wallLen: 2,
      asset: 'assets/art/hires/gen/items/decor_books__38a@4x.webp'),
];

final Map<String, ItemDef> roomLabById = <String, ItemDef>{
  for (final ItemDef d in roomLabCatalog) d.id: d,
};

/// Fixed wall features: the door on the left wall, the window on the right.
class WallFeature {
  const WallFeature(this.id, this.side, this.u0, this.len);
  final String id;
  final WallSide side;
  final int u0;
  final int len;
}

const WallFeature roomLabDoor = WallFeature('door', WallSide.left, 5, 2);
const WallFeature roomLabWindow = WallFeature('window', WallSide.right, 3, 2);
const List<WallFeature> roomLabFeatures = <WallFeature>[roomLabDoor, roomLabWindow];

/// Wall items hang in one band: bottom and top, px above the floor.
const double kWallItemBottom = 54;
const double kWallItemTop = 104;

/// «Targets» mode: floor items snap to the nearest of these origin cells.
const List<(int, int)> roomLabTargets = <(int, int)>[
  (0, 0), (2, 0), (5, 0), (0, 2), (0, 5), (6, 2), (3, 3), (5, 5), (2, 6), (6, 6),
];
