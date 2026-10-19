import 'dart:ui';

/// Isometric 2:1 projection of the room-lab B grid (tile 48×24 logical px).
///
/// Grid coordinates are continuous cell units: cell (x, y) covers
/// [x, x+1)×[y, y+1). Axis x runs down-right on screen, axis y down-left;
/// the far corner of the room (0, 0) is at the top. The plane x = 0 is the
/// upper-left wall (along y), the plane y = 0 is the upper-right wall
/// (along x). Height z is in logical px and goes up.
class IsoProj {
  const IsoProj(this.origin);

  /// Half of the tile width and height.
  static const double hw = 24;
  static const double hh = 12;

  /// Screen position of grid point (0, 0) on the floor.
  final Offset origin;

  Offset toScreen(double x, double y, [double z = 0]) =>
      Offset(origin.dx + (x - y) * hw, origin.dy + (x + y) * hh - z);

  /// Screen point → continuous grid point on the floor (z = 0).
  (double, double) toGrid(Offset p) {
    final double u = (p.dx - origin.dx) / hw;
    final double v = (p.dy - origin.dy) / hh;
    return ((v + u) / 2, (v - u) / 2);
  }

  /// Screen point → cell. `floor`, not `round`: a cell is the half-open
  /// square that starts at its top vertex.
  (int, int) toCell(Offset p) {
    final (double x, double y) = toGrid(p);
    return (x.floor(), y.floor());
  }

  /// Screen point → (u, z) on the left wall (plane x = 0, u along y).
  (double, double) toLeftWall(Offset p) {
    final double u = (origin.dx - p.dx) / hw;
    return (u, origin.dy + u * hh - p.dy);
  }

  /// Screen point → (u, z) on the right wall (plane y = 0, u along x).
  (double, double) toRightWall(Offset p) {
    final double u = (p.dx - origin.dx) / hw;
    return (u, origin.dy + u * hh - p.dy);
  }
}

/// Geometry of the whole room picture: floor cols×rows plus wall height.
class RoomFrame {
  RoomFrame({required this.cols, required this.rows, required this.wallH})
      : proj = IsoProj(Offset(rows * IsoProj.hw + pad, wallH + pad));

  static const double pad = 12;

  final int cols;
  final int rows;
  final double wallH;
  final IsoProj proj;

  /// Size of the room picture in logical px at camera scale 1.
  Size get size => Size(
        (cols + rows) * IsoProj.hw + 2 * pad,
        wallH + (cols + rows) * IsoProj.hh + 2 * pad,
      );
}
