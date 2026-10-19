import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'art.dart';
import 'catalog.dart';
import 'depth.dart';
import 'iso.dart';
import 'room_model.dart';

/// Room-lab A colours. Walls and floor follow the «Лес» world palette
/// (`core/world_theme.dart`): sage walls, warm wood, gold accents.
abstract final class LabColors {
  static const Color wallLeft = Color(0xFF739E80);
  static const Color wallRight = Color(0xFF5E8869);
  static const Color wallStripe = Color(0x14FFFFFF);
  static const Color baseboard = Color(0xFF6A4328);
  static const Color floorA = Color(0xFFCB9364);
  static const Color floorB = Color(0xFFC08858);
  static const Color slab = Color(0xFF7A5232);
  static const Color gridLine = Color(0x22000000);
  static const Color gridEdit = Color(0x66FFF1D7);
  static const Color ink = Color(0xC81D2B2F);
  static const Color ok = Color(0xFF43C46B);
  static const Color bad = Color(0xFFE5484D);
  static const Color gold = Color(0xFFFFCF74);
  static const Color wood = Color(0xFF8E5F3D);
  static const Color skyDayTop = Color(0xFF7CC4EE);
  static const Color skyDayLow = Color(0xFFD6F0FB);
  static const Color skyNightTop = Color(0xFF0E1638);
  static const Color skyNightLow = Color(0xFF2C3A6E);
  static const Color nightVeil = Color(0x5C0B1430);
}

/// Everything the painter needs for one frame.
class RoomView {
  const RoomView({
    required this.grid,
    required this.room,
    required this.art,
    required this.heroX,
    required this.heroY,
    required this.heroFrame,
    required this.heroLeft,
    this.ghost,
    this.ghostOk = true,
    this.hiddenId,
    this.selectedId,
    this.night = false,
    this.carrying = false,
    this.targetsMode = false,
  });

  final IsoGrid grid;
  final RoomLayout room;
  final RoomLabArt art;
  final double heroX;
  final double heroY;
  final int heroFrame;
  final bool heroLeft;
  final Placement? ghost;
  final bool ghostOk;
  final String? hiddenId;
  final String? selectedId;
  final bool night;
  final bool carrying;
  final bool targetsMode;
}

const String heroId = '~finni';

Color _shade(Color c, double t) =>
    t >= 0 ? Color.lerp(c, Colors.white, t)! : Color.lerp(c, Colors.black, -t)!;

final Paint _edge = Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = 1
  ..color = LabColors.ink
  ..strokeJoin = StrokeJoin.round;

Path _poly(List<Offset> pts) => Path()..addPolygon(pts, true);

// ───────────────────────── geometry of drawn things ─────────────────────────

/// Content-space rectangle a floor item's picture occupies.
Rect floorSpriteRect(IsoGrid g, Placement p, ui.Image img) {
  final double l = g.toScreen(p.x.toDouble(), p.y1.toDouble()).dx;
  final double r = g.toScreen(p.x1.toDouble(), p.y.toDouble()).dx;
  final double b = g.toScreen(p.x1.toDouble(), p.y1.toDouble()).dy + p.def.lift;
  final double w = (r - l) * p.def.fit;
  final double h = w * img.height / img.width;
  final double cx = (l + r) / 2;
  return Rect.fromLTRB(cx - w / 2, b - h, cx + w / 2, b);
}

/// Content-space bounds of any placed item (hit testing).
Rect itemBounds(IsoGrid g, Placement p, ui.Image? img) {
  if (p.side != null) {
    final double len = p.def.wallLen.toDouble();
    final List<Offset> q = <Offset>[
      g.wallToScreen(p.side!, p.u.toDouble(), kWallItemBottom),
      g.wallToScreen(p.side!, p.u + len, kWallItemBottom),
      g.wallToScreen(p.side!, p.u + len, kWallItemTop),
      g.wallToScreen(p.side!, p.u.toDouble(), kWallItemTop),
    ];
    return _bounds(q);
  }
  if (img != null) return floorSpriteRect(g, p, img);
  final List<Offset> f = g.footprint(p.x.toDouble(), p.y.toDouble(), p.x1.toDouble(), p.y1.toDouble());
  final Rect base = _bounds(f);
  return Rect.fromLTRB(base.left, base.top - p.def.boxH, base.right, base.bottom);
}

Rect _bounds(List<Offset> pts) {
  double l = double.infinity, t = double.infinity, r = -double.infinity, b = -double.infinity;
  for (final Offset o in pts) {
    l = math.min(l, o.dx);
    t = math.min(t, o.dy);
    r = math.max(r, o.dx);
    b = math.max(b, o.dy);
  }
  return Rect.fromLTRB(l, t, r, b);
}

/// Hero sprite rectangle: feet at the grid point.
Rect heroRect(IsoGrid g, double fx, double fy) {
  final Offset feet = g.toScreen(fx, fy);
  const double h = RoomLabSpec.heroH;
  final double w = h * RoomLabArt.finniFrame.width / RoomLabArt.finniFrame.height;
  return Rect.fromLTWH(feet.dx - w / 2, feet.dy - h * 0.96, w, h);
}

/// Floor items + hero in back-to-front order.
List<DepthBox> sortedFloor(RoomView v) {
  final List<DepthBox> boxes = <DepthBox>[
    for (final Placement p in v.room.placed.values)
      if (p.side == null && p.def.layer != ItemLayer.rug && p.id != v.hiddenId) p.box,
    DepthBox.mover(heroId, v.heroX, v.heroY, RoomLabSpec.heroR),
  ];
  return depthOrder(boxes).order;
}

/// Topmost placed item under a content point, or null. Rugs only count when
/// [rugs] is set: a tap on a rug walks Finni there, a drag moves the rug.
String? hitItem(RoomView v, Offset p, {bool rugs = true}) {
  final List<DepthBox> order = sortedFloor(v);
  for (final DepthBox b in order.reversed) {
    if (b.id == heroId) continue;
    final Placement pl = v.room.placed[b.id]!;
    if (itemBounds(v.grid, pl, v.art[pl.id]).contains(p)) return pl.id;
  }
  for (final Placement pl in v.room.placed.values) {
    if (pl.side != null && itemBounds(v.grid, pl, v.art[pl.id]).contains(p)) return pl.id;
  }
  final (int, int)? c = v.grid.cellAt(p);
  if (!rugs || c == null) return null;
  return v.room.itemAtCell(c.$1, c.$2)?.id;
}

// ───────────────────────── primitives ─────────────────────────

void _prism(Canvas c, IsoGrid g, double x0, double y0, double x1, double y1, double z0,
    double z1, Color col) {
  Offset p(double x, double y, double z) => g.toScreen(x, y).translate(0, -z);
  final Path left = _poly(<Offset>[p(x0, y1, z0), p(x1, y1, z0), p(x1, y1, z1), p(x0, y1, z1)]);
  final Path right = _poly(<Offset>[p(x1, y1, z0), p(x1, y0, z0), p(x1, y0, z1), p(x1, y1, z1)]);
  final Path top = _poly(<Offset>[p(x0, y0, z1), p(x1, y0, z1), p(x1, y1, z1), p(x0, y1, z1)]);
  c.drawPath(left, Paint()..color = _shade(col, -0.06));
  c.drawPath(right, Paint()..color = _shade(col, -0.24));
  c.drawPath(top, Paint()..color = _shade(col, 0.14));
  for (final Path e in <Path>[left, right, top]) {
    c.drawPath(e, _edge);
  }
}

/// Runs [draw] in a unit square (0..1 x 0..1, y down) mapped onto a wall
/// area: [len] slots from [u0], top edge [hTop] px above the floor, [height]
/// px tall. Frontal pictures become sheared onto the wall plane.
void _onWall(Canvas c, IsoGrid g, WallSide side, double u0, double len, double hTop,
    double height, void Function(Canvas c) draw) {
  final Offset tl = side == WallSide.left
      ? g.wallToScreen(side, u0 + len, hTop)
      : g.wallToScreen(side, u0, hTop);
  final Offset tr = side == WallSide.left
      ? g.wallToScreen(side, u0, hTop)
      : g.wallToScreen(side, u0 + len, hTop);
  final Offset a = tr - tl;
  c.save();
  c.transform(Float64List.fromList(<double>[
    a.dx, a.dy, 0, 0, //
    0, height, 0, 0,
    0, 0, 1, 0,
    tl.dx, tl.dy, 0, 1,
  ]));
  draw(c);
  c.restore();
}

void _image(Canvas c, ui.Image img, Rect dst, {bool flip = false, double opacity = 1}) {
  final Paint p = Paint()
    ..filterQuality = FilterQuality.medium
    ..color = Color.fromRGBO(0, 0, 0, opacity);
  final Rect src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
  if (!flip) {
    c.drawImageRect(img, src, dst, p);
    return;
  }
  c.save();
  c.translate(dst.center.dx, 0);
  c.scale(-1, 1);
  c.translate(-dst.center.dx, 0);
  c.drawImageRect(img, src, dst, p);
  c.restore();
}

// ───────────────────────── items ─────────────────────────

/// Draws one placed item (floor, rug or wall) at its placement.
void paintItem(Canvas c, IsoGrid g, Placement p, ui.Image? img) {
  final ItemDef d = p.def;
  if (p.side != null) {
    _onWall(c, g, p.side!, p.u.toDouble(), d.wallLen.toDouble(), kWallItemTop,
        kWallItemTop - kWallItemBottom, (Canvas u) => paintWallUnit(u, d, img));
    return;
  }
  if (img != null) {
    _image(c, img, floorSpriteRect(g, p, img), flip: p.flip);
    return;
  }
  _paintProc(c, g, p);
}

void _paintProc(Canvas c, IsoGrid g, Placement p) {
  final ItemDef d = p.def;
  const double i = 0.08;
  final double x0 = p.x + i, y0 = p.y + i, x1 = p.x1 - i, y1 = p.y1 - i;
  final bool alongX = p.fw >= p.fd;
  switch (d.shape) {
    case ProcShape.rug:
      final Path rug = _poly(g.footprint(x0, y0, x1, y1));
      c.drawPath(rug, Paint()..color = d.color);
      c.drawPath(_poly(g.footprint(x0 + 0.2, y0 + 0.2, x1 - 0.2, y1 - 0.2)),
          Paint()..color = _shade(d.color, 0.3));
    case ProcShape.bed:
      _prism(c, g, x0, y0, x1, y1, 0, 12, LabColors.wood);
      if (alongX) {
        _prism(c, g, x0, y0, x0 + 0.16, y1, 12, 38, _shade(LabColors.wood, -0.1));
        _prism(c, g, x0 + 0.18, y0 + 0.05, x1 - 0.04, y1 - 0.05, 12, 20, const Color(0xFFEFE3CC));
        _prism(c, g, x0 + 0.85, y0 + 0.04, x1 - 0.02, y1 - 0.04, 20, 22, const Color(0xFF5E8F6A));
      } else {
        _prism(c, g, x0, y0, x1, y0 + 0.16, 12, 38, _shade(LabColors.wood, -0.1));
        _prism(c, g, x0 + 0.05, y0 + 0.18, x1 - 0.05, y1 - 0.04, 12, 20, const Color(0xFFEFE3CC));
        _prism(c, g, x0 + 0.04, y0 + 0.85, x1 - 0.04, y1 - 0.02, 20, 22, const Color(0xFF5E8F6A));
      }
    case ProcShape.table:
      const double t = 0.12;
      final double h = d.boxH;
      for (final (double, double) leg in <(double, double)>[(x0, y0), (x1 - t, y0), (x0, y1 - t), (x1 - t, y1 - t)]) {
        _prism(c, g, leg.$1, leg.$2, leg.$1 + t, leg.$2 + t, 0, h - 5, _shade(d.color, -0.15));
      }
      _prism(c, g, x0, y0, x1, y1, h - 5, h, d.color);
    case ProcShape.chair:
      const double t = 0.1;
      for (final (double, double) leg in <(double, double)>[(x0 + 0.1, y0 + 0.1), (x1 - 0.1 - t, y0 + 0.1), (x0 + 0.1, y1 - 0.1 - t), (x1 - 0.1 - t, y1 - 0.1 - t)]) {
        _prism(c, g, leg.$1, leg.$2, leg.$1 + t, leg.$2 + t, 0, 14, LabColors.wood);
      }
      if (p.flip) {
        _prism(c, g, x0 + 0.1, y0 + 0.1, x0 + 0.22, y1 - 0.1, 14, 40, d.color);
      } else {
        _prism(c, g, x0 + 0.1, y0 + 0.1, x1 - 0.1, y0 + 0.22, 14, 40, d.color);
      }
      _prism(c, g, x0 + 0.1, y0 + 0.1, x1 - 0.1, y1 - 0.1, 14, 19, _shade(d.color, 0.1));
    case ProcShape.wardrobe:
      _prism(c, g, x0, y0, x1, y1, 0, d.boxH, d.color);
      final Paint line = Paint()
        ..color = _shade(d.color, -0.45)
        ..strokeWidth = 1.2;
      Offset q(double x, double y, double z) => g.toScreen(x, y).translate(0, -z);
      if (alongX) {
        final double mx = (x0 + x1) / 2;
        c.drawLine(q(mx, y1, 6), q(mx, y1, d.boxH - 6), line);
        c.drawCircle(q(mx - 0.12, y1, d.boxH * 0.5), 1.8, Paint()..color = LabColors.gold);
        c.drawCircle(q(mx + 0.12, y1, d.boxH * 0.5), 1.8, Paint()..color = LabColors.gold);
      } else {
        final double my = (y0 + y1) / 2;
        c.drawLine(q(x1, my, 6), q(x1, my, d.boxH - 6), line);
        c.drawCircle(q(x1, my - 0.12, d.boxH * 0.5), 1.8, Paint()..color = LabColors.gold);
        c.drawCircle(q(x1, my + 0.12, d.boxH * 0.5), 1.8, Paint()..color = LabColors.gold);
      }
    case ProcShape.shelf:
      _prism(c, g, x0, y0, x1, y1, 0, d.boxH, d.color);
    case ProcShape.lamp:
      _prism(c, g, x0 + 0.32, y0 + 0.32, x1 - 0.32, y1 - 0.32, 0, 4, const Color(0xFF4A4458));
      _prism(c, g, x0 + 0.45, y0 + 0.45, x1 - 0.45, y1 - 0.45, 4, d.boxH - 16, const Color(0xFF4A4458));
      _prism(c, g, x0 + 0.22, y0 + 0.22, x1 - 0.22, y1 - 0.22, d.boxH - 16, d.boxH, const Color(0xFFF3D9A0));
    case ProcShape.plant:
      _prism(c, g, x0 + 0.25, y0 + 0.25, x1 - 0.25, y1 - 0.25, 0, 14, const Color(0xFFB8673F));
      final Offset top = g.toScreen((x0 + x1) / 2, (y0 + y1) / 2).translate(0, -24);
      for (final (double, double, double) leaf in <(double, double, double)>[(-7, 0, 9), (7, -2, 9), (0, -9, 10), (0, 2, 8)]) {
        c.drawCircle(top.translate(leaf.$1, leaf.$2), leaf.$3, Paint()..color = _shade(d.color, leaf.$2 / 40));
      }
    case ProcShape.box:
    case ProcShape.frame:
    case ProcShape.clock:
    case ProcShape.wallShelf:
      _prism(c, g, x0 + 0.15, y0 + 0.15, x1 - 0.15, y1 - 0.15, 0, d.boxH, d.color);
  }
}

/// Wall item drawn frontally in a unit square; [_onWall] shears it.
void paintWallUnit(Canvas c, ItemDef d, ui.Image? img) {
  switch (d.shape) {
    case ProcShape.frame:
      c.drawRect(const Rect.fromLTRB(0.05, 0.05, 0.95, 0.95), Paint()..color = LabColors.wood);
      final Rect pic = const Rect.fromLTRB(0.12, 0.14, 0.88, 0.86);
      c.drawRect(pic, Paint()..color = const Color(0xFFBFE2F4));
      c.drawPath(
          Path()
            ..moveTo(0.12, 0.86)
            ..lineTo(0.38, 0.42)
            ..lineTo(0.55, 0.66)
            ..lineTo(0.7, 0.5)
            ..lineTo(0.88, 0.86)
            ..close(),
          Paint()..color = const Color(0xFF55AE6E));
      c.drawCircle(const Offset(0.74, 0.3), 0.07, Paint()..color = LabColors.gold);
    case ProcShape.clock:
      c.drawOval(const Rect.fromLTRB(0.06, 0.04, 0.94, 0.96), Paint()..color = LabColors.wood);
      c.drawOval(const Rect.fromLTRB(0.14, 0.12, 0.86, 0.88), Paint()..color = d.color);
      final Paint hand = Paint()
        ..color = const Color(0xFF1D2B2F)
        ..strokeWidth = 0.05
        ..strokeCap = StrokeCap.round;
      c.drawLine(const Offset(0.5, 0.5), const Offset(0.5, 0.24), hand);
      c.drawLine(const Offset(0.5, 0.5), const Offset(0.68, 0.58), hand);
    case ProcShape.wallShelf:
      if (img != null) {
        _image(c, img, const Rect.fromLTRB(0.1, 0.0, 0.9, 0.84));
      } else {
        for (int k = 0; k < 5; k++) {
          c.drawRect(Rect.fromLTRB(0.14 + k * 0.14, 0.2 + (k % 2) * 0.08, 0.26 + k * 0.14, 0.84),
              Paint()..color = <Color>[const Color(0xFFC85A4A), const Color(0xFF3F6E8C), const Color(0xFFEFE3CC), const Color(0xFF55AE6E), const Color(0xFF4B3BB5)][k]);
        }
      }
      c.drawRect(const Rect.fromLTRB(0.02, 0.84, 0.98, 1.0), Paint()..color = d.color);
    case ProcShape.box:
    case ProcShape.bed:
    case ProcShape.table:
    case ProcShape.chair:
    case ProcShape.wardrobe:
    case ProcShape.shelf:
    case ProcShape.lamp:
    case ProcShape.plant:
    case ProcShape.rug:
      c.drawRect(const Rect.fromLTRB(0.1, 0.1, 0.9, 0.9), Paint()..color = d.color);
  }
}

/// Shelf thumbnail: the item alone, fitted into [size].
void paintPreview(Canvas c, Size size, ItemDef d, ui.Image? img) {
  if (d.isWall) {
    final double s = math.min(size.width / d.wallLen, size.height) * 0.8;
    c.save();
    c.translate((size.width - s * d.wallLen) / 2, (size.height - s) / 2);
    c.scale(s * d.wallLen, s);
    paintWallUnit(c, d, img);
    c.restore();
    return;
  }
  final IsoGrid g = IsoGrid(cols: d.w, rows: d.d, wallH: d.boxH + 12);
  final Placement p = Placement.floor(d.id, 0, 0);
  final Rect b = img != null
      ? floorSpriteRect(g, p, img).expandToInclude(_bounds(g.footprint(0, 0, d.w.toDouble(), d.d.toDouble())))
      : itemBounds(g, p, null);
  final double k = math.min(size.width / b.width, size.height / b.height) * 0.9;
  c.save();
  c.translate(size.width / 2, size.height / 2);
  c.scale(k);
  c.translate(-b.center.dx, -b.center.dy);
  paintItem(c, g, p, img);
  c.restore();
}

// ───────────────────────── the room ─────────────────────────

void _paintShell(Canvas c, RoomView v) {
  final IsoGrid g = v.grid;
  final double cols = g.cols.toDouble(), rows = g.rows.toDouble();
  // Floor slab (cut-away thickness under the front edges).
  const double slab = 10;
  c.drawPath(
      _poly(<Offset>[
        g.toScreen(0, rows),
        g.toScreen(cols, rows),
        g.toScreen(cols, 0),
        g.toScreen(cols, 0).translate(0, slab),
        g.toScreen(cols, rows).translate(0, slab),
        g.toScreen(0, rows).translate(0, slab),
      ]),
      Paint()..color = LabColors.slab);
  // Floor cells.
  for (int x = 0; x < g.cols; x++) {
    for (int y = 0; y < g.rows; y++) {
      c.drawPath(_poly(g.footprint(x.toDouble(), y.toDouble(), x + 1.0, y + 1.0)),
          Paint()..color = (x + y).isEven ? LabColors.floorA : LabColors.floorB);
    }
  }
  final Paint grid = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = v.carrying ? 1.2 : 0.8
    ..color = v.carrying ? LabColors.gridEdit : LabColors.gridLine;
  for (int k = 0; k <= g.cols; k++) {
    c.drawLine(g.toScreen(k.toDouble(), 0), g.toScreen(k.toDouble(), rows), grid);
  }
  for (int k = 0; k <= g.rows; k++) {
    c.drawLine(g.toScreen(0, k.toDouble()), g.toScreen(cols, k.toDouble()), grid);
  }
  // Walls.
  for (final WallSide side in WallSide.values) {
    final double len = RoomLabSpec.wallLen(side).toDouble();
    final Color col = side == WallSide.left ? LabColors.wallLeft : LabColors.wallRight;
    c.drawPath(
        _poly(<Offset>[
          g.wallToScreen(side, 0, 0),
          g.wallToScreen(side, len, 0),
          g.wallToScreen(side, len, g.wallH),
          g.wallToScreen(side, 0, g.wallH),
        ]),
        Paint()..color = col);
    _onWall(c, g, side, 0, len, g.wallH, g.wallH, (Canvas u) {
      final int stripes = (len * 2).round();
      for (int k = 0; k < stripes; k += 2) {
        u.drawRect(Rect.fromLTWH(k / stripes, 0, 1 / stripes, 1), Paint()..color = LabColors.wallStripe);
      }
      u.drawRect(const Rect.fromLTRB(0, 0.94, 1, 1), Paint()..color = LabColors.baseboard);
      u.drawRect(const Rect.fromLTRB(0, 0, 1, 0.025), Paint()..color = _shade(col, 0.25));
    });
  }
  // The corner line between the walls.
  c.drawLine(g.wallToScreen(WallSide.left, 0, 0), g.wallToScreen(WallSide.left, 0, g.wallH),
      Paint()
        ..color = const Color(0x33000000)
        ..strokeWidth = 1.5);
}

void _paintWindow(Canvas c, RoomView v) {
  const WallFeature w = roomLabWindow;
  _onWall(c, v.grid, w.side, w.u0.toDouble(), w.len.toDouble(), 116, 70, (Canvas u) {
    u.drawRect(const Rect.fromLTRB(0, 0, 1, 1), Paint()..color = LabColors.wood);
    const Rect glass = Rect.fromLTRB(0.07, 0.09, 0.93, 0.88);
    u.drawRect(
        glass,
        Paint()
          ..shader = ui.Gradient.linear(
            glass.topCenter,
            glass.bottomCenter,
            v.night
                ? const <Color>[LabColors.skyNightTop, LabColors.skyNightLow]
                : const <Color>[LabColors.skyDayTop, LabColors.skyDayLow],
          ));
    if (v.night) {
      u.drawCircle(const Offset(0.72, 0.3), 0.07, Paint()..color = const Color(0xFFFFF1C4));
      for (final Offset s in const <Offset>[Offset(0.2, 0.25), Offset(0.35, 0.5), Offset(0.55, 0.2), Offset(0.85, 0.6), Offset(0.15, 0.7)]) {
        u.drawRect(Rect.fromCenter(center: s, width: 0.015, height: 0.03), Paint()..color = Colors.white);
      }
    } else {
      u.drawCircle(const Offset(0.75, 0.3), 0.08, Paint()..color = const Color(0xFFFFE08A));
      u.drawOval(const Rect.fromLTRB(0.15, 0.45, 0.45, 0.6), Paint()..color = Colors.white);
      u.drawPath(
          Path()
            ..moveTo(0.07, 0.88)
            ..quadraticBezierTo(0.35, 0.62, 0.6, 0.8)
            ..quadraticBezierTo(0.8, 0.7, 0.93, 0.78)
            ..lineTo(0.93, 0.88)
            ..close(),
          Paint()..color = const Color(0xFF55AE6E));
    }
    u.drawRect(const Rect.fromLTRB(0.485, 0.09, 0.515, 0.88), Paint()..color = LabColors.wood);
    u.drawRect(const Rect.fromLTRB(0.07, 0.47, 0.93, 0.51), Paint()..color = LabColors.wood);
    u.drawRect(const Rect.fromLTRB(-0.04, 0.88, 1.04, 1.0), Paint()..color = _shade(LabColors.wood, 0.15));
  });
}

void _paintDoor(Canvas c, RoomView v) {
  const WallFeature d = roomLabDoor;
  final ui.Image? img = v.art['door'];
  _onWall(c, v.grid, d.side, d.u0.toDouble() + 0.2, d.len - 0.4, 108, 108, (Canvas u) {
    if (img != null) {
      _image(u, img, const Rect.fromLTRB(0, 0, 1, 1));
    } else {
      u.drawRect(const Rect.fromLTRB(0, 0, 1, 1), Paint()..color = _shade(LabColors.wood, -0.2));
      u.drawRect(const Rect.fromLTRB(0.1, 0.06, 0.9, 1), Paint()..color = LabColors.wood);
      u.drawCircle(const Offset(0.8, 0.55), 0.04, Paint()..color = LabColors.gold);
    }
  });
}

void _paintHero(Canvas c, RoomView v) {
  final Rect r = heroRect(v.grid, v.heroX, v.heroY);
  final Offset feet = v.grid.toScreen(v.heroX, v.heroY);
  c.drawOval(Rect.fromCenter(center: feet, width: 30, height: 11), Paint()..color = const Color(0x33000000));
  final ui.Image? sheet = v.art['finni'];
  if (sheet == null) {
    // Procedural stand-in: a green bean with a hoodie.
    final Paint body = Paint()..color = const Color(0xFF74CDA8);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(r.left + 8, r.top + 30, r.right - 8, r.bottom - 4), const Radius.circular(14)), Paint()..color = const Color(0xFF3F6EC8));
    c.drawCircle(Offset(r.center.dx, r.top + 26), 18, body);
    return;
  }
  final Rect src = RoomLabArt.finniSrc(v.heroFrame);
  c.save();
  if (v.heroLeft) {
    c.translate(r.center.dx, 0);
    c.scale(-1, 1);
    c.translate(-r.center.dx, 0);
  }
  c.drawImageRect(sheet, src, r, Paint()..filterQuality = FilterQuality.medium);
  c.restore();
}

void _highlight(Canvas c, IsoGrid g, Placement p, Color col) {
  final Path path;
  if (p.side != null) {
    final double len = p.def.wallLen.toDouble();
    path = _poly(<Offset>[
      g.wallToScreen(p.side!, p.u.toDouble(), kWallItemBottom - 4),
      g.wallToScreen(p.side!, p.u + len, kWallItemBottom - 4),
      g.wallToScreen(p.side!, p.u + len, kWallItemTop + 4),
      g.wallToScreen(p.side!, p.u.toDouble(), kWallItemTop + 4),
    ]);
  } else {
    path = _poly(g.footprint(p.x.toDouble(), p.y.toDouble(), p.x1.toDouble(), p.y1.toDouble()));
  }
  c.drawPath(path, Paint()..color = col.withValues(alpha: 0.38));
  c.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = col);
}

/// Paints the whole room in content space.
void paintRoom(Canvas c, RoomView v) {
  final IsoGrid g = v.grid;
  _paintShell(c, v);
  _paintWindow(c, v);
  _paintDoor(c, v);
  if (!v.night) {
    // Sunlight from the window on the floor.
    final double u0 = roomLabWindow.u0.toDouble();
    c.drawPath(
        _poly(<Offset>[g.toScreen(u0, 0), g.toScreen(u0 + 2, 0), g.toScreen(u0 + 3, 2.4), g.toScreen(u0 + 1, 2.4)]),
        Paint()..color = const Color(0x1FFFF6D8));
  }
  final Iterable<Placement> visible = v.room.placed.values.where((Placement p) => p.id != v.hiddenId);
  for (final Placement p in visible) {
    if (p.side == null && p.def.layer == ItemLayer.rug) paintItem(c, g, p, v.art[p.id]);
  }
  if (v.carrying && v.targetsMode && v.ghost != null && v.ghost!.side == null) {
    for (final (int, int) t in roomLabTargets) {
      final Path cell = _poly(g.footprint(t.$1.toDouble(), t.$2.toDouble(), t.$1 + 1.0, t.$2 + 1.0));
      c.drawPath(cell, Paint()..color = const Color(0x33FFCF74));
      c.drawPath(
          cell,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = LabColors.gold);
    }
  }
  final Placement? sel = v.selectedId == null ? null : v.room.placed[v.selectedId];
  if (sel != null && v.ghost == null) _highlight(c, g, sel, LabColors.gold);
  if (v.ghost != null) _highlight(c, g, v.ghost!, v.ghostOk ? LabColors.ok : LabColors.bad);
  for (final Placement p in visible) {
    if (p.side != null) paintItem(c, g, p, v.art[p.id]);
  }
  for (final DepthBox b in sortedFloor(v)) {
    if (b.id == heroId) {
      _paintHero(c, v);
    } else {
      final Placement p = v.room.placed[b.id]!;
      paintItem(c, g, p, v.art[p.id]);
    }
  }
  if (v.ghost != null) {
    c.saveLayer(null, Paint()..color = const Color.fromRGBO(0, 0, 0, 0.72));
    paintItem(c, g, v.ghost!, v.art[v.ghost!.id]);
    c.restore();
  }
  if (v.night) {
    final double cols = g.cols.toDouble(), rows = g.rows.toDouble();
    c.drawPath(
        _poly(<Offset>[
          g.wallToScreen(WallSide.left, 0, g.wallH),
          g.wallToScreen(WallSide.left, rows, g.wallH),
          g.toScreen(0, rows).translate(0, 10),
          g.toScreen(cols, rows).translate(0, 10),
          g.toScreen(cols, 0).translate(0, 10),
          g.wallToScreen(WallSide.right, cols, g.wallH),
        ]),
        Paint()..color = LabColors.nightVeil);
    final Placement? lamp = v.room.placed['lamp'];
    if (lamp != null && lamp.id != v.hiddenId) {
      final Offset at = g.toScreen(lamp.x + 0.5, lamp.y + 0.5).translate(0, -lamp.def.boxH + 10);
      c.drawCircle(
          at,
          90,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.radial(at, 90, const <Color>[Color(0x40FFD98A), Color(0x00FFD98A)]));
    }
  }
}

class RoomPainter extends CustomPainter {
  RoomPainter(this.view, this.scale, this.offset, {super.repaint});

  final RoomView view;
  final double scale;
  final Offset offset;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(scale);
    paintRoom(canvas, view);
    canvas.restore();
  }

  @override
  bool shouldRepaint(RoomPainter old) => true;
}

class PreviewPainter extends CustomPainter {
  const PreviewPainter(this.def, this.img);
  final ItemDef def;
  final ui.Image? img;

  @override
  void paint(Canvas canvas, Size size) => paintPreview(canvas, size, def, img);

  @override
  bool shouldRepaint(PreviewPainter old) => old.def != def || old.img != img;
}
