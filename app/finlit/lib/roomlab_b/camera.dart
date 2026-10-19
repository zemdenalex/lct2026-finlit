import 'dart:math' as math;
import 'dart:ui';

/// Camera over the room picture: screen = world × [scale] + [offset].
///
/// Bounds (`clamp`): on each axis, a room picture smaller than the viewport
/// stays fully inside it; a bigger one may be panned until its edge is
/// [overscroll] of the viewport past the viewport edge — never further. So
/// the room can never leave the screen entirely.
class RoomCamera {
  const RoomCamera(this.scale, this.offset);

  final double scale;
  final Offset offset;

  static const double overscroll = 0.25;

  /// Zoom limits relative to the fit scale.
  static const double minFactor = 0.85;
  static const double maxAbs = 3.2;

  static double fitScale(Size viewport, Size room) =>
      math.min(viewport.width / room.width, viewport.height / room.height);

  static double minScale(Size viewport, Size room) =>
      fitScale(viewport, room) * minFactor;

  static double maxScale(Size viewport, Size room) =>
      math.max(maxAbs, fitScale(viewport, room) * 1.5);

  /// Whole room centred in the viewport.
  static RoomCamera fit(Size viewport, Size room) {
    final double s = fitScale(viewport, room);
    return RoomCamera(
      s,
      Offset((viewport.width - room.width * s) / 2,
          (viewport.height - room.height * s) / 2),
    );
  }

  Offset toWorld(Offset screen) => (screen - offset) / scale;
  Offset toScreen(Offset world) => world * scale + offset;

  static double _axis(double off, double extent, double vp) {
    if (extent <= vp) return off.clamp(0, vp - extent);
    final double m = vp * overscroll;
    return off.clamp(vp - extent - m, m);
  }

  RoomCamera clamp(Size viewport, Size room) {
    final double s =
        scale.clamp(minScale(viewport, room), maxScale(viewport, room));
    return RoomCamera(
      s,
      Offset(
        _axis(offset.dx, room.width * s, viewport.width),
        _axis(offset.dy, room.height * s, viewport.height),
      ),
    );
  }

  /// New camera after panning by [delta] and zooming by [factor] around the
  /// screen point [focal]; clamped.
  RoomCamera move(Size viewport, Size room,
      {Offset delta = Offset.zero, double factor = 1, Offset? focal}) {
    final Offset f = focal ?? viewport.center(Offset.zero);
    final double s =
        (scale * factor).clamp(minScale(viewport, room), maxScale(viewport, room));
    final Offset world = toWorld(f);
    final Offset o = f - world * s + delta;
    return RoomCamera(s, o).clamp(viewport, room);
  }

  /// Visible part of the room picture as a fraction of the viewport area
  /// (for tests and the «по центру» hint).
  double visibleShare(Size viewport, Size room) {
    final Rect r = offset & (room * scale);
    final Rect v = Offset.zero & viewport;
    final Rect i = r.intersect(v);
    if (i.width <= 0 || i.height <= 0) return 0;
    return (i.width * i.height) / (math.min(r.width, v.width) * math.min(r.height, v.height));
  }
}
