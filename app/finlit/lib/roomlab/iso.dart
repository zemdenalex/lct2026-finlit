import 'dart:ui';

/// Room-lab A: constants of the isometric room. All tunable numbers live here.
///
/// Projection is 2:1 dimetric, the same family as the city
/// (`features/world/city/city_geometry.dart`, tile 128x64). The room uses a
/// smaller logical tile so 8x8 cells plus two walls fit a phone in one view.
abstract final class RoomLabSpec {
  /// Full diamond width of one floor cell, logical px.
  static const double tileW = 64;

  /// Full diamond height of one floor cell, logical px (tileW / 2).
  static const double tileH = 32;

  /// Floor size in cells: x runs along the right back wall, y along the left.
  static const int cols = 8;
  static const int rows = 8;

  /// Height of the two back walls, logical px.
  static const double wallH = 132;

  /// Hero sprite height, logical px (feet to top of the ears).
  static const double heroH = 92;

  /// Hero speed, cells per second.
  static const double heroSpeed = 3.2;

  /// Half size of the hero's footprint box in cells (feet), used for depth.
  static const double heroR = 0.25;

  /// Wall slots per wall (one slot = one cell of floor edge).
  static int wallLen(WallSide side) => side == WallSide.left ? rows : cols;
}

enum WallSide { left, right }

/// A point on a back wall: [u] cells along the wall from the back corner,
/// [h] logical px above the floor.
class WallPoint {
  const WallPoint(this.side, this.u, this.h);
  final WallSide side;
  final double u;
  final double h;
}

/// Grid <-> content-space projection. Content space is the room's own logical
/// px before the camera scale; (0,0) is the top-left of the content box.
class IsoGrid {
  const IsoGrid({
    this.cols = RoomLabSpec.cols,
    this.rows = RoomLabSpec.rows,
    this.tileW = RoomLabSpec.tileW,
    this.tileH = RoomLabSpec.tileH,
    this.wallH = RoomLabSpec.wallH,
  });

  final int cols;
  final int rows;
  final double tileW;
  final double tileH;
  final double wallH;

  double get halfW => tileW / 2;
  double get halfH => tileH / 2;

  /// Screen position of the floor's back corner (grid point 0,0).
  Offset get origin => Offset(rows * halfW, wallH);

  /// Size of the whole room drawing: floor diamond plus the walls above it.
  Size get contentSize =>
      Size((cols + rows) * halfW, wallH + (cols + rows) * halfH);

  /// Grid point (continuous cell units) -> content px.
  Offset toScreen(double x, double y) =>
      origin + Offset((x - y) * halfW, (x + y) * halfH);

  /// Content px -> continuous grid point (inverse of [toScreen]).
  ({double x, double y}) toGrid(Offset p) {
    final double u = (p.dx - origin.dx) / halfW;
    final double v = (p.dy - origin.dy) / halfH;
    return (x: (v + u) / 2, y: (v - u) / 2);
  }

  /// Floor cell under a content point, or null outside the floor.
  (int, int)? cellAt(Offset p) {
    final g = toGrid(p);
    final int cx = g.x.floor();
    final int cy = g.y.floor();
    if (cx < 0 || cy < 0 || cx >= cols || cy >= rows) return null;
    return (cx, cy);
  }

  /// Centre of a floor cell in content px.
  Offset cellCenter(int cx, int cy) => toScreen(cx + 0.5, cy + 0.5);

  /// The four corners of a footprint [x0,x1)x[y0,y1): top, right, bottom, left.
  List<Offset> footprint(double x0, double y0, double x1, double y1) =>
      <Offset>[
        toScreen(x0, y0),
        toScreen(x1, y0),
        toScreen(x1, y1),
        toScreen(x0, y1),
      ];

  /// Wall point -> content px. Left wall is the plane x = 0 (u = y), right
  /// wall is the plane y = 0 (u = x).
  Offset wallToScreen(WallSide side, double u, double h) {
    final Offset base =
        side == WallSide.left ? toScreen(0, u) : toScreen(u, 0);
    return base.translate(0, -h);
  }

  /// Content px -> wall point, or null if the point is not on a wall face.
  WallPoint? wallAt(Offset p) {
    for (final WallSide side in WallSide.values) {
      final double u = side == WallSide.left
          ? (origin.dx - p.dx) / halfW
          : (p.dx - origin.dx) / halfW;
      final int len = side == WallSide.left ? rows : cols;
      if (u < 0 || u > len) continue;
      final double baseY = origin.dy + u * halfH;
      final double h = baseY - p.dy;
      if (h >= 0 && h <= wallH) return WallPoint(side, u, h);
    }
    return null;
  }
}
