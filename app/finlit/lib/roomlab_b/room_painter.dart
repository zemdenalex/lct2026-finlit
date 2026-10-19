import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'art.dart';
import 'camera.dart';
import 'iso.dart';
import 'model.dart';
import 'scene.dart';

/// Finni's state for drawing.
class HeroView {
  const HeroView(this.x, this.y, {this.facingLeft = false, this.phase = 0});
  final double x;
  final double y;
  final bool facingLeft;

  /// Walk phase (radians); 0 = standing.
  final double phase;
}

/// Item being dragged: drawn on top, its footprint green or red.
class Ghost {
  const Ghost(this.item, {required this.ok});
  final Placed item;
  final bool ok;
}

class RoomPainter extends CustomPainter {
  RoomPainter({
    required this.frame,
    required this.model,
    required this.camera,
    required this.art,
    required this.editing,
    required this.night,
    required this.hero,
    this.selectedUid,
    this.ghost,
    this.dragUid,
  });

  final RoomFrame frame;
  final RoomModel model;
  final RoomCamera camera;
  final LabArt art;
  final bool editing;
  final bool night;
  final HeroView hero;
  final int? selectedUid;
  final Ghost? ghost;
  final int? dragUid;

  IsoProj get p => frame.proj;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(camera.offset.dx, camera.offset.dy);
    canvas.scale(camera.scale);
    _walls(canvas);
    _floor(canvas);
    final RoomModel shown = RoomModel(
      items: <Placed>[
        for (final Placed it in model.items)
          if (it.uid != dragUid) it,
      ],
    );
    final DrawPlan plan = buildDrawPlan(shown, hero: (hero.x, hero.y));
    for (final Placed r in plan.rugs) {
      drawItem(canvas, p, r, art, wallH: frame.wallH);
    }
    if (!night) _sunPatch(canvas);
    if (editing) _grid(canvas);
    for (final Placed w in plan.wall) {
      drawItem(canvas, p, w, art, wallH: frame.wallH);
    }
    for (final Drawable d in plan.sorted) {
      if (d.hero) {
        _hero(canvas);
      } else {
        drawItem(canvas, p, d.item!, art, wallH: frame.wallH, night: night);
      }
    }
    for (final Placed c in plan.ceiling) {
      drawItem(canvas, p, c, art, wallH: frame.wallH, night: night);
    }
    if (night) _night(canvas, shown);
    if (editing && selectedUid != null && ghost == null) {
      final Placed? sel =
          model.items.where((Placed i) => i.uid == selectedUid).firstOrNull;
      if (sel != null) _mark(canvas, sel, LabColors.select, fill: false);
    }
    final Ghost? g = ghost;
    if (g != null) {
      _mark(canvas, g.item, g.ok ? LabColors.ok : LabColors.bad, fill: true);
      canvas.saveLayer(null, Paint()..color = const Color(0xD0FFFFFF));
      drawItem(canvas, p, g.item, art, wallH: frame.wallH, night: night);
      canvas.restore();
    }
    canvas.restore();
  }

  Path _roomOutline() {
    final double h = frame.wallH;
    final int c = frame.cols, r = frame.rows;
    return Path()
      ..addPolygon(<Offset>[
        p.toScreen(0, r.toDouble()),
        p.toScreen(0, r.toDouble(), h),
        p.toScreen(0, 0, h),
        p.toScreen(c.toDouble(), 0, h),
        p.toScreen(c.toDouble(), 0),
        p.toScreen(c.toDouble(), r.toDouble()),
      ], true);
  }

  void _walls(Canvas canvas) {
    final double h = frame.wallH;
    final int c = frame.cols, r = frame.rows;
    onWall(canvas, p, WallSide.left, (Canvas f) {
      f.drawRect(Rect.fromLTWH(0, 0, r.toDouble(), h),
          Paint()..color = LabColors.wallLeft);
      for (double u = 0.5; u < r; u += 1) {
        f.drawRect(Rect.fromLTWH(u, 6, 0.18, h - 12),
            Paint()..color = LabColors.wallStripe);
      }
      f.drawRect(Rect.fromLTWH(0, h - 6, r.toDouble(), 6),
          Paint()..color = LabColors.wallTrim);
      f.drawRect(Rect.fromLTWH(0, 0, r.toDouble(), 6),
          Paint()..color = LabColors.baseboard);
      // Door.
      const double d0 = RoomModel.doorU0 + 0.15, d1 = RoomModel.doorU1 - 0.15;
      f.drawRect(Rect.fromLTRB(d0 - 0.08, 0, d1 + 0.08, 86),
          Paint()..color = const Color(0xFF5A3B24));
      f.drawRect(Rect.fromLTRB(d0, 0, d1, 82), Paint()..color = LabColors.door);
      final Paint panel = Paint()..color = const Color(0xFF8A6040);
      f.drawRect(Rect.fromLTRB(d0 + 0.15, 46, d1 - 0.15, 76), panel);
      f.drawRect(Rect.fromLTRB(d0 + 0.15, 8, d1 - 0.15, 38), panel);
      f.drawOval(
          Rect.fromCenter(
              center: const Offset(d0 + 0.2, 42), width: 0.14, height: 6),
          Paint()..color = const Color(0xFFE9C46A));
    });
    onWall(canvas, p, WallSide.right, (Canvas f) {
      f.drawRect(Rect.fromLTWH(0, 0, c.toDouble(), h),
          Paint()..color = LabColors.wallRight);
      for (double u = 0.5; u < c; u += 1) {
        f.drawRect(Rect.fromLTWH(u, 6, 0.18, h - 12),
            Paint()..color = LabColors.wallStripe);
      }
      f.drawRect(Rect.fromLTWH(0, h - 6, c.toDouble(), 6),
          Paint()..color = LabColors.wallTrim);
      f.drawRect(Rect.fromLTWH(0, 0, c.toDouble(), 6),
          Paint()..color = LabColors.baseboard);
      // Window: frame, sky, mullions, sill, curtains.
      const double w0 = RoomModel.windowU0 + 0.2, w1 = RoomModel.windowU1 - 0.2;
      f.drawRect(const Rect.fromLTRB(w0, 34, w1, 98),
          Paint()..color = LabColors.frame);
      const Rect glass = Rect.fromLTRB(w0 + 0.12, 39, w1 - 0.12, 93);
      f.drawRect(
          glass,
          Paint()
            ..shader = ui.Gradient.linear(
              glass.topCenter,
              glass.bottomCenter,
              night
                  ? <Color>[LabColors.skyNight2, LabColors.skyNight]
                  : <Color>[LabColors.skyDay2, LabColors.skyDay],
            ));
      if (night) {
        final Paint star = Paint()..color = const Color(0xFFFFF6DC);
        for (int i = 0; i < 9; i++) {
          final double su = w0 + 0.3 + (i * 0.37) % (w1 - w0 - 0.6);
          final double sv = 50 + (i * 13) % 38;
          f.drawRect(Rect.fromLTWH(su, sv, 0.06, 2.4), star);
        }
        f.drawOval(
            Rect.fromCenter(
                center: const Offset(w1 - 0.6, 80), width: 0.5, height: 11),
            Paint()..color = const Color(0xFFFFF1C2));
      } else {
        final Paint cloud = Paint()..color = const Color(0xE6FFFFFF);
        f.drawOval(
            Rect.fromCenter(
                center: const Offset(w0 + 0.9, 78), width: 0.9, height: 8),
            cloud);
        f.drawOval(
            Rect.fromCenter(
                center: const Offset(w0 + 1.3, 81), width: 0.7, height: 8),
            cloud);
      }
      final Paint mull = Paint()..color = LabColors.frame;
      f.drawRect(
          Rect.fromLTRB((w0 + w1) / 2 - 0.05, 39, (w0 + w1) / 2 + 0.05, 93),
          mull);
      f.drawRect(const Rect.fromLTRB(w0, 64, w1, 67), mull);
      f.drawRect(const Rect.fromLTRB(w0 - 0.15, 30, w1 + 0.15, 35),
          Paint()..color = LabColors.woodLight);
      final Paint cur = Paint()..color = LabColors.curtain;
      f.drawRect(const Rect.fromLTRB(w0 - 0.25, 26, w0 + 0.12, 104), cur);
      f.drawRect(const Rect.fromLTRB(w1 - 0.12, 26, w1 + 0.25, 104), cur);
      f.drawRect(const Rect.fromLTRB(w0 - 0.35, 104, w1 + 0.35, 107),
          Paint()..color = LabColors.wood);
    });
  }

  void _floor(Canvas canvas) {
    onFloor(canvas, p, (Canvas f) {
      final Paint a = Paint()..color = LabColors.floorA;
      final Paint b = Paint()..color = LabColors.floorB;
      for (int x = 0; x < frame.cols; x++) {
        for (int y = 0; y < frame.rows; y++) {
          f.drawRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1),
              (x + y).isEven ? a : b);
        }
      }
      final Paint plank = Paint()..color = LabColors.plank;
      for (double y = 0.5; y < frame.rows; y += 1) {
        f.drawRect(
            Rect.fromLTWH(0, y - 0.015, frame.cols.toDouble(), 0.03), plank);
      }
    });
  }

  void _grid(Canvas canvas) {
    final Paint line = Paint()
      ..color = LabColors.grid
      ..strokeWidth = 1.4 / math.max(1, camera.scale);
    for (int x = 0; x <= frame.cols; x++) {
      canvas.drawLine(p.toScreen(x.toDouble(), 0),
          p.toScreen(x.toDouble(), frame.rows.toDouble()), line);
    }
    for (int y = 0; y <= frame.rows; y++) {
      canvas.drawLine(p.toScreen(0, y.toDouble()),
          p.toScreen(frame.cols.toDouble(), y.toDouble()), line);
    }
    // Doorway: furniture may not stand here.
    canvas.drawPath(
        footprintPath(
            p, 0, RoomModel.doorU0.toDouble(), 1, RoomModel.doorU1.toDouble()),
        Paint()..color = const Color(0x33FFFFFF));
  }

  void _sunPatch(Canvas canvas) {
    onFloor(canvas, p, (Canvas f) {
      final Path patch = Path()
        ..addPolygon(const <Offset>[
          Offset(RoomModel.windowU0 + 0.4, 0.1),
          Offset(RoomModel.windowU1 - 0.4, 0.1),
          Offset(RoomModel.windowU1 + 0.9, 3.4),
          Offset(RoomModel.windowU0 + 1.7, 3.4),
        ], true);
      f.drawPath(patch, Paint()..color = const Color(0x2EFFF3C4));
    });
  }

  void _hero(Canvas canvas) {
    final Offset feet = p.toScreen(hero.x, hero.y);
    final double bob = -math.sin(hero.phase).abs() * 3;
    canvas.drawOval(Rect.fromCenter(center: feet, width: 26, height: 9),
        Paint()..color = const Color(0x55000000));
    final ui.Image? img = art.hero;
    const double h = 62;
    if (img != null) {
      final double w = h * img.width / img.height;
      final Rect r =
          Rect.fromLTWH(feet.dx - w / 2, feet.dy + 3 - h + bob, w, h);
      canvas.save();
      if (hero.facingLeft) {
        canvas.translate(r.center.dx, 0);
        canvas.scale(-1, 1);
        canvas.translate(-r.center.dx, 0);
      }
      canvas.drawImageRect(
          img,
          Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          r,
          Paint()..filterQuality = FilterQuality.medium);
      canvas.restore();
      return;
    }
    // Procedural Finni: legs, hoodie, head with leafy ears.
    final Offset b = feet + Offset(0, bob);
    final Paint fill = Paint();
    canvas.drawRect(Rect.fromLTWH(b.dx - 7, b.dy - 16, 5, 16),
        fill..color = const Color(0xFF3D3A44));
    canvas.drawRect(Rect.fromLTWH(b.dx + 2, b.dy - 16, 5, 16), fill);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(b.dx - 11, b.dy - 38, 22, 24),
            const Radius.circular(6)),
        fill..color = const Color(0xFF2F6FC0));
    canvas.drawOval(Rect.fromLTWH(b.dx - 10, b.dy - 56, 20, 20),
        fill..color = const Color(0xFF9CCB6A));
    canvas.drawOval(Rect.fromLTWH(b.dx - 18, b.dy - 66, 12, 18),
        fill..color = const Color(0xFF6FAF5E));
    canvas.drawOval(Rect.fromLTWH(b.dx + 6, b.dy - 66, 12, 18), fill);
    canvas.drawRect(
        Rect.fromLTWH(b.dx + (hero.facingLeft ? -6 : 2), b.dy - 48, 3, 4),
        fill..color = const Color(0xFF1E1E1E));
  }

  void _night(Canvas canvas, RoomModel shown) {
    canvas.save();
    canvas.clipPath(_roomOutline());
    canvas.drawRect(
        Offset.zero & frame.size,
        Paint()
          ..color = LabColors.nightTint
          ..blendMode = BlendMode.multiply);
    for (final Placed it in shown.items) {
      final Offset? g = glowPoint(p, it);
      if (g == null) continue;
      final double r = it.def.id == 'desk' ? 46 : 110;
      canvas.drawCircle(
          g,
          r,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.radial(
                g, r, <Color>[LabColors.glow, const Color(0x00FFD98A)]));
    }
    canvas.restore();
  }

  void _mark(Canvas canvas, Placed it, Color c, {required bool fill}) {
    final Path path;
    if (it.def.layer == ItemLayer.wall || it.def.layer == ItemLayer.ceiling) {
      path = silhouette(p, it, art, wallH: frame.wallH);
    } else {
      path = footprintPath(p, it.x.toDouble(), it.y.toDouble(),
          it.x1.toDouble(), it.y1.toDouble());
    }
    if (it.def.layer == ItemLayer.ceiling) {
      // Spot under the lamp shows which cell it hangs over.
      canvas.drawPath(
          footprintPath(p, it.x.toDouble(), it.y.toDouble(), it.x1.toDouble(),
              it.y1.toDouble()),
          Paint()..color = fill ? c : c.withValues(alpha: 0.35));
    }
    if (fill) canvas.drawPath(path, Paint()..color = c);
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 / math.max(1, camera.scale)
          ..color = fill ? c.withValues(alpha: 1) : c);
  }

  @override
  bool shouldRepaint(RoomPainter old) => true;
}

/// Hit-test: topmost item under the screen point [world] (room picture
/// coordinates), in reverse draw order.
Placed? hitItem(RoomFrame frame, RoomModel m, LabArt art, Offset world,
    {required (double, double) hero}) {
  final IsoProj p = frame.proj;
  final DrawPlan plan = buildDrawPlan(m, hero: hero);
  for (final Placed c in plan.ceiling.reversed) {
    if (silhouette(p, c, art, wallH: frame.wallH).contains(world)) return c;
  }
  for (final Drawable d in plan.sorted.reversed) {
    final Placed? it = d.item;
    if (it == null) continue;
    if (silhouette(p, it, art, wallH: frame.wallH).contains(world)) return it;
  }
  for (final Placed w in plan.wall.reversed) {
    if (silhouette(p, w, art, wallH: frame.wallH).contains(world)) return w;
  }
  for (final Placed r in plan.rugs.reversed) {
    if (silhouette(p, r, art, wallH: frame.wallH).contains(world)) return r;
  }
  return null;
}

/// Thumbnail of one item for the shelf.
class ItemThumbPainter extends CustomPainter {
  ItemThumbPainter(this.def, this.art, this.version);
  final ItemDef def;
  final LabArt art;

  /// Bumped when sprites finish loading.
  final int version;

  @override
  void paint(Canvas canvas, Size size) {
    final bool wall = def.layer == ItemLayer.wall;
    final Placed it =
        Placed(uid: 0, def: def, x: 0, y: 0, side: WallSide.right);
    // Item bounds at scale 1 around origin (0, 0).
    const IsoProj p0 = IsoProj(Offset.zero);
    final Rect b = wall
        ? silhouette(p0, it, art).getBounds()
        : silhouette(p0, it, art).getBounds().expandToInclude(
            footprintPath(p0, 0, 0, it.fw.toDouble(), it.fd.toDouble())
                .getBounds());
    final Rect box = def.layer == ItemLayer.ceiling
        ? b.expandToInclude(Rect.fromCenter(
            center: p0.toScreen(0.5, 0.5, ceilingLampZ + 10),
            width: 4,
            height: 30))
        : b;
    final double s =
        math.min(size.width / box.width, size.height / box.height) * 0.86;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(s);
    canvas.translate(-box.center.dx, -box.center.dy);
    drawItem(canvas, p0, it, art, wallH: ceilingLampZ + 10);
    canvas.restore();
  }

  @override
  bool shouldRepaint(ItemThumbPainter old) =>
      old.def != def || old.version != version;
}
