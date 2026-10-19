import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'iso.dart';
import 'model.dart';

/// Procedural iso art for room-lab B: boxes, wall decals, floor decals.
/// Placeholder until Denis generates iso sprites
/// (`assets/art/roomlab_b/<id>@3x.png` replaces an item when present).
abstract final class LabColors {
  static const Color wallLeft = Color(0xFF7C9F86);
  static const Color wallRight = Color(0xFF8FB599);
  static const Color wallStripe = Color(0x14FFFFFF);
  static const Color wallTrim = Color(0xFF4D6B58);
  static const Color baseboard = Color(0xFF6B4A33);
  static const Color floorA = Color(0xFFB98A5E);
  static const Color floorB = Color(0xFFAE7F54);
  static const Color plank = Color(0x338E6440);
  static const Color grid = Color(0xB3FFF6DC);
  static const Color ok = Color(0x9958C46A);
  static const Color bad = Color(0x99E0584A);
  static const Color select = Color(0xFFFFCF74);
  static const Color wood = Color(0xFF8A5A3A);
  static const Color woodLight = Color(0xFFA8754A);
  static const Color door = Color(0xFF7A5232);
  static const Color frame = Color(0xFFE8E0CC);
  static const Color curtain = Color(0xFFC4704F);
  static const Color skyDay = Color(0xFF9ED8F0);
  static const Color skyDay2 = Color(0xFFD9F1FA);
  static const Color skyNight = Color(0xFF1B2448);
  static const Color skyNight2 = Color(0xFF2E3A6A);
  static const Color nightTint = Color(0xFF5F6C9C);
  static const Color glow = Color(0x88FFD98A);
  static const List<Color> books = <Color>[
    Color(0xFFB0463C),
    Color(0xFF3E6E8E),
    Color(0xFFE9C46A),
    Color(0xFF4E8F4A),
    Color(0xFFE8E0CC),
    Color(0xFF7A4E8E),
  ];
}

Color _dark(Color c, double f) => Color.lerp(c, const Color(0xFF000000), f)!;
Color _light(Color c, double f) => Color.lerp(c, const Color(0xFFFFFFFF), f)!;

Path _poly(List<Offset> pts) => Path()..addPolygon(pts, true);

/// Affine (u, v) → screen as a canvas transform: x' = a·u + c·v + tx,
/// y' = b·u + d·v + ty.
void _affine(Canvas canvas, double a, double b, double c, double d, Offset t) {
  canvas.transform(Float64List.fromList(<double>[
    a, b, 0, 0, //
    c, d, 0, 0,
    0, 0, 1, 0,
    t.dx, t.dy, 0, 1,
  ]));
}

/// Draws [paint] in floor coordinates (cells).
void onFloor(Canvas canvas, IsoProj p, void Function(Canvas) paint) {
  canvas.save();
  _affine(canvas, IsoProj.hw, IsoProj.hh, -IsoProj.hw, IsoProj.hh, p.origin);
  paint(canvas);
  canvas.restore();
}

/// Draws [paint] on a back wall: u in cells along the wall, v in px up.
void onWall(
    Canvas canvas, IsoProj p, WallSide side, void Function(Canvas) paint) {
  canvas.save();
  final double a = side == WallSide.left ? -IsoProj.hw : IsoProj.hw;
  _affine(canvas, a, IsoProj.hh, 0, -1, p.origin);
  paint(canvas);
  canvas.restore();
}

/// Draws [paint] on a vertical face of a box: plane `x = c` (s runs along y)
/// when [alongY], else plane `y = c` (s along x); v in px up.
void onFace(Canvas canvas, IsoProj p,
    {required bool alongY,
    required double c,
    required void Function(Canvas) paint}) {
  canvas.save();
  final Offset o = alongY ? p.toScreen(c, 0) : p.toScreen(0, c);
  _affine(canvas, alongY ? -IsoProj.hw : IsoProj.hw, IsoProj.hh, 0, -1, o);
  paint(canvas);
  canvas.restore();
}

/// A box in item-local cells (unrotated) and px of height.
class Box {
  const Box(this.x0, this.y0, this.z0, this.x1, this.y1, this.z1, this.color);
  final double x0, y0, z0, x1, y1, z1;
  final Color color;
}

void drawBox(Canvas canvas, IsoProj p, double ox, double oy, bool rot, Box b) {
  final double x0 = ox + (rot ? b.y0 : b.x0);
  final double x1 = ox + (rot ? b.y1 : b.x1);
  final double y0 = oy + (rot ? b.x0 : b.y0);
  final double y1 = oy + (rot ? b.x1 : b.y1);
  final Paint fill = Paint();
  final Paint edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.8
    ..color = _dark(b.color, 0.45);
  // Face x = x1 (lower right), face y = y1 (lower left), top.
  final Path right = _poly(<Offset>[
    p.toScreen(x1, y0, b.z0),
    p.toScreen(x1, y1, b.z0),
    p.toScreen(x1, y1, b.z1),
    p.toScreen(x1, y0, b.z1),
  ]);
  final Path left = _poly(<Offset>[
    p.toScreen(x0, y1, b.z0),
    p.toScreen(x1, y1, b.z0),
    p.toScreen(x1, y1, b.z1),
    p.toScreen(x0, y1, b.z1),
  ]);
  final Path top = _poly(<Offset>[
    p.toScreen(x0, y0, b.z1),
    p.toScreen(x1, y0, b.z1),
    p.toScreen(x1, y1, b.z1),
    p.toScreen(x0, y1, b.z1),
  ]);
  canvas.drawPath(right, fill..color = _dark(b.color, 0.12));
  canvas.drawPath(left, fill..color = _dark(b.color, 0.28));
  canvas.drawPath(top, fill..color = _light(b.color, 0.08));
  canvas.drawPath(right, edge);
  canvas.drawPath(left, edge);
  canvas.drawPath(top, edge);
}

/// Loaded sprites by item id and Finni.
class LabArt {
  LabArt({Map<String, ui.Image>? items, this.hero})
      : items = items ?? <String, ui.Image>{};
  final Map<String, ui.Image> items;
  ui.Image? hero;
}

/// Screen rect of a sprite item: bottom at the footprint's bottom vertex,
/// width of the footprint diamond (smaller for 1×1 trinkets).
Rect spriteRect(IsoProj p, Placed it, ui.Image img) {
  final double fullW = (it.fw + it.fd) * IsoProj.hw;
  final bool small = it.fw == 1 && it.fd == 1;
  final double w = small ? fullW * 0.78 : fullW;
  final double h = w * img.height / img.width;
  if (it.def.layer == ItemLayer.rug) {
    final Offset c = p.toScreen(it.x + it.fw / 2, it.y + it.fd / 2);
    return Rect.fromCenter(center: c, width: w, height: h);
  }
  final Offset bottom = p.toScreen(it.x1.toDouble(), it.y1.toDouble());
  final double left = p.toScreen(it.x.toDouble(), it.y1.toDouble()).dx;
  if (small) {
    final Offset c = p.toScreen(it.x + 0.5, it.y + 0.5);
    return Rect.fromLTWH(c.dx - w / 2, c.dy + 7 - h, w, h);
  }
  return Rect.fromLTWH(left, bottom.dy + 2 - h, w, h);
}

void _drawSprite(Canvas canvas, Rect r, ui.Image img, bool mirror) {
  canvas.save();
  if (mirror) {
    canvas.translate(r.center.dx, 0);
    canvas.scale(-1, 1);
    canvas.translate(-r.center.dx, 0);
  }
  canvas.drawImageRect(
    img,
    Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
    r,
    Paint()..filterQuality = FilterQuality.medium,
  );
  canvas.restore();
}

/// Glow centres of lit items (night), screen coordinates.
Offset? glowPoint(IsoProj p, Placed it) {
  switch (it.def.id) {
    case 'floor_lamp':
      return p.toScreen(it.x + 0.5, it.y + 0.5, 60);
    case 'ceiling_lamp':
      return p.toScreen(it.x + 0.5, it.y + 0.5, ceilingLampZ);
    case 'desk':
      return p.toScreen(it.x + 0.8, it.y + 0.8, 34);
  }
  return null;
}

const double ceilingLampZ = 92;

/// Draws one item (any layer) at its place.
void drawItem(Canvas canvas, IsoProj p, Placed it, LabArt art,
    {double wallH = 120, bool night = false}) {
  final ui.Image? img = art.items[it.def.id];
  final double ox = it.x.toDouble();
  final double oy = it.y.toDouble();
  final bool rot = it.rot;
  void box(double x0, double y0, double z0, double x1, double y1, double z1,
          Color c) =>
      drawBox(canvas, p, ox, oy, rot, Box(x0, y0, z0, x1, y1, z1, c));

  if (img != null && it.def.layer != ItemLayer.wall) {
    if (it.def.layer == ItemLayer.floor || it.def.layer == ItemLayer.rug) {
      _drawSprite(canvas, spriteRect(p, it, img), img, rot);
      return;
    }
  }

  switch (it.def.id) {
    case 'bed':
      const Color c = Color(0xFF6E9C70);
      box(0, 0, 0, 0.3, 2, 40, LabColors.wood); // headboard
      box(0.3, 0, 0, 3, 2, 14, LabColors.woodLight);
      box(0.3, 0.05, 14, 2.95, 1.95, 20, const Color(0xFFF2EAD6));
      box(0.35, 0.3, 20, 0.95, 1.7, 26, const Color(0xFFFFF8E8));
      box(1.1, 0.05, 20, 2.95, 1.95, 23, c);
      box(2.85, 0, 0, 3, 2, 22, LabColors.wood); // footboard
    case 'desk':
      box(0, 0, 0, 0.15, 0.15, 30, LabColors.wood);
      box(1.85, 0, 0, 2, 0.15, 30, LabColors.wood);
      box(0, 1.85, 0, 0.15, 2, 30, LabColors.wood);
      box(0, 0, 30, 2, 0.9, 34, LabColors.woodLight);
      box(0, 0.9, 30, 0.9, 2, 34, LabColors.woodLight);
      box(1.85, 0.75, 0, 2, 0.9, 30, LabColors.wood);
      box(0.75, 1.85, 0, 0.9, 2, 30, LabColors.wood);
      box(0.6, 0.1, 34, 1.4, 0.25, 56, const Color(0xFF2F3A44)); // monitor
    case 'sofa':
      const Color s = Color(0xFFC4704F);
      box(0, 0, 0, 3, 0.5, 34, s);
      box(0, 0.5, 0, 0.4, 2, 22, _dark(s, 0.05));
      box(0.4, 0.5, 0, 2.6, 1.9, 12, _dark(s, 0.1));
      box(0.45, 0.55, 12, 1.48, 1.85, 17, _light(s, 0.1));
      box(1.52, 0.55, 12, 2.55, 1.85, 17, _light(s, 0.1));
      box(2.6, 0.5, 0, 3, 2, 22, _dark(s, 0.05));
    case 'bookcase':
      box(0.05, 0, 0, 0.6, 3, 84, LabColors.wood);
      onFace(canvas, p, alongY: !rot, c: (rot ? oy : ox) + 0.6,
          paint: (Canvas f) {
        final double s0 = rot ? ox : oy;
        f.drawRect(Rect.fromLTRB(s0 + 0.12, 4, s0 + 2.88, 80),
            Paint()..color = _dark(LabColors.wood, 0.45));
        int k = 0;
        for (int level = 0; level < 4; level++) {
          final double z0 = 5 + level * 19.0;
          double s = s0 + 0.15;
          while (s < s0 + 2.8) {
            final double bw = 0.13 + (k * 7 % 5) * 0.03;
            final double bh = 12 + (k * 5 % 4) * 1.5;
            if (s + bw > s0 + 2.85) break;
            f.drawRect(Rect.fromLTWH(s, z0, bw - 0.02, bh),
                Paint()..color = LabColors.books[k % LabColors.books.length]);
            s += bw;
            k++;
          }
          f.drawRect(Rect.fromLTWH(s0 + 0.1, z0 - 2, 2.8, 2),
              Paint()..color = LabColors.woodLight);
        }
      });
    case 'wardrobe':
      const Color w = Color(0xFF9A6A44);
      box(0, 0.1, 0, 2, 0.85, 92, w);
      onFace(canvas, p, alongY: rot, c: (rot ? ox : oy) + 0.85,
          paint: (Canvas f) {
        final double s0 = rot ? oy : ox;
        final Paint line = Paint()..color = _dark(w, 0.5);
        f.drawRect(Rect.fromLTWH(s0 + 0.99, 4, 0.02, 84), line);
        f.drawRect(Rect.fromLTWH(s0 + 0.85, 44, 0.06, 8),
            Paint()..color = const Color(0xFFE9C46A));
        f.drawRect(Rect.fromLTWH(s0 + 1.09, 44, 0.06, 8),
            Paint()..color = const Color(0xFFE9C46A));
      });
    case 'table':
      for (final (double, double) l in <(double, double)>[
        (0.15, 0.15),
        (1.7, 0.15),
        (0.15, 1.7),
        (1.7, 1.7)
      ]) {
        box(l.$1, l.$2, 0, l.$1 + 0.15, l.$2 + 0.15, 26, LabColors.wood);
      }
      box(0.05, 0.05, 26, 1.95, 1.95, 31, LabColors.woodLight);
      box(0.85, 0.85, 31, 1.15, 1.15, 43, const Color(0xFF3E6E8E));
    case 'chair':
      for (final (double, double) l in <(double, double)>[
        (0.2, 0.2),
        (0.7, 0.2),
        (0.2, 0.7),
        (0.7, 0.7)
      ]) {
        box(l.$1, l.$2, 0, l.$1 + 0.1, l.$2 + 0.1, 16, LabColors.wood);
      }
      box(0.2, 0.2, 16, 0.8, 0.32, 42, LabColors.woodLight);
      box(0.2, 0.32, 16, 0.8, 0.8, 19, LabColors.woodLight);
    case 'plant':
      box(0.3, 0.3, 0, 0.7, 0.7, 14, const Color(0xFFC0673F));
      final Offset c = p.toScreen(ox + 0.5, oy + 0.5, 14);
      final Paint leaf = Paint();
      for (final (double, double, double, Color) l
          in <(double, double, double, Color)>[
        (0, -6, 9, const Color(0xFF3F7A3D)),
        (-8, -14, 8, const Color(0xFF4E8F4A)),
        (8, -15, 8, const Color(0xFF4E8F4A)),
        (-3, -24, 8, const Color(0xFF6FB25E)),
        (5, -30, 6, const Color(0xFF6FB25E)),
      ]) {
        canvas.drawOval(
            Rect.fromCenter(
                center: c + Offset(l.$1, l.$2),
                width: l.$3 * 2,
                height: l.$3 * 1.6),
            leaf..color = l.$4);
      }
    case 'floor_lamp':
      box(0.32, 0.32, 0, 0.68, 0.68, 3, const Color(0xFF3D3A36));
      box(0.47, 0.47, 3, 0.53, 0.53, 52, const Color(0xFF3D3A36));
      box(0.28, 0.28, 50, 0.72, 0.72, 70,
          night ? const Color(0xFFFFE6A8) : const Color(0xFFF2D08A));
    case 'bear':
      box(0.25, 0.25, 0, 0.75, 0.75, 18, const Color(0xFF9A6A44));
      box(0.35, 0.35, 18, 0.65, 0.65, 30, const Color(0xFFA8754A));
    case 'globe':
      box(0.35, 0.35, 0, 0.65, 0.65, 6, LabColors.wood);
      final Offset c = p.toScreen(ox + 0.5, oy + 0.5, 22);
      canvas.drawCircle(c, 11, Paint()..color = const Color(0xFF3E6E8E));
      canvas.drawCircle(c + const Offset(-3, -2), 5,
          Paint()..color = const Color(0xFF6FAF5E));
    case 'rug_big':
    case 'runner':
    case 'rug_round':
      _rug(canvas, p, it);
    case 'picture':
    case 'clock':
    case 'wall_shelf':
      _wallItem(canvas, p, it);
    case 'ceiling_lamp':
      final Offset top = p.toScreen(ox + 0.5, oy + 0.5, wallH + 8);
      final Offset shade = p.toScreen(ox + 0.5, oy + 0.5, ceilingLampZ);
      canvas.drawLine(
          top,
          shade,
          Paint()
            ..color = const Color(0xFF3D3A36)
            ..strokeWidth = 1.6);
      // Cone shade: narrow top, wide rim, bulb under it.
      final Color c = night ? const Color(0xFFFFE6A8) : const Color(0xFFF2C14E);
      canvas.drawOval(
          Rect.fromCenter(
              center: shade + const Offset(0, 17), width: 9, height: 7),
          Paint()..color = const Color(0xFFFFF6DC));
      final Path cone = Path()
        ..moveTo(shade.dx - 5, shade.dy)
        ..lineTo(shade.dx + 5, shade.dy)
        ..lineTo(shade.dx + 15, shade.dy + 15)
        ..lineTo(shade.dx - 15, shade.dy + 15)
        ..close();
      canvas.drawPath(cone, Paint()..color = c);
      canvas.drawPath(
          cone,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8
            ..color = _dark(c, 0.45));
      canvas.drawOval(
          Rect.fromCenter(
              center: shade + const Offset(0, 15), width: 30, height: 6),
          Paint()..color = _dark(c, 0.2));
  }
}

void _rug(Canvas canvas, IsoProj p, Placed it) {
  final Rect r = Rect.fromLTWH(
      it.x.toDouble(), it.y.toDouble(), it.fw.toDouble(), it.fd.toDouble());
  onFloor(canvas, p, (Canvas f) {
    switch (it.def.id) {
      case 'rug_big':
        f.drawRect(r.deflate(0.08), Paint()..color = const Color(0xFFE9C46A));
        f.drawRect(r.deflate(0.2), Paint()..color = const Color(0xFFB0463C));
        final Offset c = r.center;
        final Path dia = Path()
          ..moveTo(c.dx, c.dy - 1)
          ..lineTo(c.dx + 1, c.dy)
          ..lineTo(c.dx, c.dy + 1)
          ..lineTo(c.dx - 1, c.dy)
          ..close();
        f.drawPath(dia, Paint()..color = const Color(0xFFE9C46A));
        f.drawRect(Rect.fromCenter(center: c, width: 0.6, height: 0.6),
            Paint()..color = const Color(0xFF7A2E2E));
      case 'rug_round':
        f.drawOval(r.deflate(0.1), Paint()..color = const Color(0xFFE07A3F));
        f.drawOval(r.deflate(0.3), Paint()..color = const Color(0xFFE9D3A8));
      default: // runner
        f.drawRect(r.deflate(0.1), Paint()..color = const Color(0xFF3E6E8E));
        final bool alongY = it.fd > it.fw;
        final int n = math.max(it.fw, it.fd);
        for (int i = 0; i < n * 2; i++) {
          final double t = (alongY ? r.top : r.left) + 0.25 + i * 0.5;
          f.drawRect(
              alongY
                  ? Rect.fromLTWH(r.left + 0.15, t, r.width - 0.3, 0.08)
                  : Rect.fromLTWH(t, r.top + 0.15, 0.08, r.height - 0.3),
              Paint()..color = const Color(0xFFE8E0CC));
        }
    }
  });
}

void _wallItem(Canvas canvas, IsoProj p, Placed it) {
  final double u = it.x.toDouble();
  final ItemDef d = it.def;
  onWall(canvas, p, it.side, (Canvas f) {
    switch (d.id) {
      case 'picture':
        // v grows upwards here: rect top = lower edge on screen.
        final Rect fr =
            Rect.fromLTRB(u + 0.15, d.lift, u + 1.85, d.lift + d.height);
        f.drawRect(fr, Paint()..color = LabColors.baseboard);
        final Rect pic = Rect.fromLTRB(
            fr.left + 0.1, fr.top + 3, fr.right - 0.1, fr.bottom - 3);
        f.drawRect(pic, Paint()..color = LabColors.skyDay);
        final Path hill = Path()
          ..moveTo(pic.left, pic.top)
          ..quadraticBezierTo(
              pic.center.dx - 0.3, pic.top + 22, pic.right, pic.top + 8)
          ..lineTo(pic.right, pic.top)
          ..close();
        f.drawPath(hill, Paint()..color = const Color(0xFF6FAF5E));
        f.drawOval(
            Rect.fromCenter(
                center: Offset(pic.right - 0.35, pic.bottom - 6),
                width: 0.3,
                height: 7),
            Paint()..color = const Color(0xFFF2C14E));
      case 'clock':
        final Offset c = Offset(u + 0.5, d.lift + d.height / 2);
        f.drawOval(Rect.fromCenter(center: c, width: 0.86, height: d.height),
            Paint()..color = LabColors.baseboard);
        f.drawOval(
            Rect.fromCenter(center: c, width: 0.68, height: d.height - 4),
            Paint()..color = const Color(0xFFF4EBD0));
        final Paint hand = Paint()..color = const Color(0xFF2B2B2B);
        f.drawRect(Rect.fromLTWH(c.dx - 0.02, c.dy, 0.04, 8), hand);
        f.drawRect(Rect.fromLTWH(c.dx, c.dy - 0.8, 0.22, 1.6), hand);
      case 'wall_shelf':
        f.drawRect(Rect.fromLTWH(u + 0.1, d.lift, 1.8, 4),
            Paint()..color = LabColors.wood);
        double s = u + 0.2;
        int k = 3;
        while (s < u + 1.5) {
          final double bw = 0.12 + (k % 3) * 0.03;
          f.drawRect(
              Rect.fromLTWH(s, d.lift + 4, bw - 0.02, 12 + (k % 4) * 1.5),
              Paint()..color = LabColors.books[k % LabColors.books.length]);
          s += bw;
          k++;
        }
        f.drawOval(Rect.fromLTWH(u + 1.55, d.lift + 4, 0.25, 10),
            Paint()..color = const Color(0xFF4E8F4A));
    }
  });
}

/// Silhouette of an item for hit-testing and highlight.
Path silhouette(IsoProj p, Placed it, LabArt art, {double wallH = 120}) {
  final ItemDef d = it.def;
  final double x0 = it.x.toDouble(), y0 = it.y.toDouble();
  final double x1 = it.x1.toDouble(), y1 = it.y1.toDouble();
  switch (d.layer) {
    case ItemLayer.rug:
      return footprintPath(p, x0, y0, x1, y1);
    case ItemLayer.wall:
      final double a = it.x.toDouble(), b = a + d.w;
      Offset at(double u, double v) =>
          it.side == WallSide.left ? p.toScreen(0, u, v) : p.toScreen(u, 0, v);
      return _poly(<Offset>[
        at(a, d.lift - 2),
        at(b, d.lift - 2),
        at(b, d.lift + d.height + 2),
        at(a, d.lift + d.height + 2),
      ]);
    case ItemLayer.ceiling:
      final Offset c = p.toScreen(x0 + 0.5, y0 + 0.5, ceilingLampZ);
      return Path()..addRect(Rect.fromLTWH(c.dx - 18, c.dy - 14, 36, 36));
    case ItemLayer.floor:
      final ui.Image? img = art.items[d.id];
      if (img != null) return Path()..addRect(spriteRect(p, it, img));
      final double h = d.height;
      return _poly(<Offset>[
        p.toScreen(x0, y1),
        p.toScreen(x1, y1),
        p.toScreen(x1, y0),
        p.toScreen(x1, y0, h),
        p.toScreen(x0, y0, h),
        p.toScreen(x0, y1, h),
      ]);
  }
}

Path footprintPath(IsoProj p, double x0, double y0, double x1, double y1) =>
    _poly(<Offset>[
      p.toScreen(x0, y0),
      p.toScreen(x1, y0),
      p.toScreen(x1, y1),
      p.toScreen(x0, y1),
    ]);
