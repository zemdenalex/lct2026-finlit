import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'iso_grid.dart';
import 'iso_room.dart';

/// Iso room colours (placeholders until Denis's iso backgrounds): walls and
/// floor follow the «Лес» world palette, as in room-lab A. Taste is Denis's —
/// these are not a chosen palette.
abstract final class IsoColors {
  static const Color back = Color(0xFF1D2B2F);
  static const Color wallLeft = Color(0xFF739E80);
  static const Color wallRight = Color(0xFF5E8869);
  static const Color wallStripe = Color(0x14FFFFFF);
  static const Color baseboard = Color(0xFF6A4328);
  static const Color floorA = Color(0xFFCB9364);
  static const Color floorB = Color(0xFFC08858);
  static const Color slab = Color(0xFF7A5232);
  static const Color gridLine = Color(0x22000000);
  static const Color gridEdit = Color(0x88FFF1D7);
  static const Color ink = Color(0xC81D2B2F);
  static const Color ok = Color(0xFF43C46B);
  static const Color gold = Color(0xFFFFCF74);
  static const Color wood = Color(0xFF8E5F3D);
  static const Color skyTop = Color(0xFF7CC4EE);
  static const Color skyLow = Color(0xFFD6F0FB);
}

Path _poly(List<Offset> pts) => Path()..addPolygon(pts, true);

Color _shade(Color c, double t) => t >= 0
    ? Color.lerp(c, Colors.white, t)!
    : Color.lerp(c, Colors.black, -t)!;

/// Runs [draw] in a unit square mapped onto a wall area: [len] slots from
/// [u0], top edge [hTop] px above the floor, [height] px tall.
void _onWall(Canvas c, IsoGrid g, IsoWall side, double u0, double len,
    double hTop, double height, void Function(Canvas c) draw) {
  final Offset tl = side == IsoWall.left
      ? g.wallToScreen(side, u0 + len, hTop)
      : g.wallToScreen(side, u0, hTop);
  final Offset tr = side == IsoWall.left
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

/// Floor, walls, window, grid and the «Расставить» highlights, in screen
/// px ([offset] + content × [k]).
class IsoShellPainter extends CustomPainter {
  const IsoShellPainter({
    required this.spec,
    required this.k,
    required this.offset,
    this.arrange = false,
    this.okCells = const <(int, int)>{},
    this.okWall = const <(IsoWall, int)>{},
    this.selected,
  });

  final IsoRoomSpec spec;
  final double k;
  final Offset offset;
  final bool arrange;
  final Set<(int, int)> okCells;
  final Set<(IsoWall, int)> okWall;
  final IsoPlacement? selected;

  @override
  void paint(Canvas c, Size size) {
    final IsoGrid g = spec.grid;
    c.save();
    c.translate(offset.dx, offset.dy);
    c.scale(k);
    final double cols = g.cols.toDouble(), rows = g.rows.toDouble();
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
        Paint()..color = IsoColors.slab);
    for (int x = 0; x < g.cols; x++) {
      for (int y = 0; y < g.rows; y++) {
        c.drawPath(
            _poly(g.footprint(x.toDouble(), y.toDouble(), x + 1.0, y + 1.0)),
            Paint()
              ..color = (x + y).isEven ? IsoColors.floorA : IsoColors.floorB);
      }
    }
    // Walls.
    for (final IsoWall side in IsoWall.values) {
      final double len = g.wallLen(side).toDouble();
      final Color col =
          side == IsoWall.left ? IsoColors.wallLeft : IsoColors.wallRight;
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
        for (int s = 0; s < stripes; s += 2) {
          u.drawRect(Rect.fromLTWH(s / stripes, 0, 1 / stripes, 1),
              Paint()..color = IsoColors.wallStripe);
        }
        u.drawRect(const Rect.fromLTRB(0, 0.94, 1, 1),
            Paint()..color = IsoColors.baseboard);
      });
    }
    c.drawLine(
        g.wallToScreen(IsoWall.left, 0, 0),
        g.wallToScreen(IsoWall.left, 0, g.wallH),
        Paint()
          ..color = const Color(0x33000000)
          ..strokeWidth = 1.5);
    _window(c, g);
    // Grid lines: faint, brighter in «Расставить».
    final Paint grid = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = arrange ? 1.2 : 0.8
      ..color = arrange ? IsoColors.gridEdit : IsoColors.gridLine;
    for (int s = 0; s <= g.cols; s++) {
      c.drawLine(g.toScreen(s.toDouble(), 0), g.toScreen(s.toDouble(), rows),
          grid);
    }
    for (int s = 0; s <= g.rows; s++) {
      c.drawLine(g.toScreen(0, s.toDouble()), g.toScreen(cols, s.toDouble()),
          grid);
    }
    // Where the selected thing can go: green diamonds / wall slots.
    for (final (int, int) cell in okCells) {
      final Path p = _poly(g.footprint(cell.$1.toDouble(), cell.$2.toDouble(),
          cell.$1 + 1.0, cell.$2 + 1.0));
      c.drawPath(p, Paint()..color = IsoColors.ok.withValues(alpha: 0.28));
    }
    for (final (IsoWall, int) w in okWall) {
      final Path p = _poly(<Offset>[
        g.wallToScreen(w.$1, w.$2.toDouble(), spec.bandBottom),
        g.wallToScreen(w.$1, w.$2 + 1.0, spec.bandBottom),
        g.wallToScreen(w.$1, w.$2 + 1.0, spec.bandTop),
        g.wallToScreen(w.$1, w.$2.toDouble(), spec.bandTop),
      ]);
      c.drawPath(p, Paint()..color = IsoColors.ok.withValues(alpha: 0.32));
    }
    final IsoPlacement? s = selected;
    if (s != null) {
      final Path p = s.isWall
          ? _poly(<Offset>[
              g.wallToScreen(s.side!, s.u.toDouble(), spec.bandBottom - 4),
              g.wallToScreen(s.side!, s.u + s.spec.len.toDouble(),
                  spec.bandBottom - 4),
              g.wallToScreen(
                  s.side!, s.u + s.spec.len.toDouble(), spec.highTop + 2),
              g.wallToScreen(s.side!, s.u.toDouble(), spec.highTop + 2),
            ])
          : _poly(g.footprint(s.x.toDouble(), s.y.toDouble(), s.x1.toDouble(),
              s.y1.toDouble()));
      c.drawPath(p, Paint()..color = IsoColors.gold.withValues(alpha: 0.35));
      c.drawPath(
          p,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = IsoColors.gold);
    }
    c.restore();
  }

  void _window(Canvas c, IsoGrid g) {
    final IsoFeature w = spec.window;
    _onWall(c, g, w.side, w.u.toDouble(), w.len.toDouble(), w.top,
        w.top - w.bottom, (Canvas u) {
      u.drawRect(const Rect.fromLTRB(0, 0, 1, 1),
          Paint()..color = IsoColors.wood);
      const Rect glass = Rect.fromLTRB(0.07, 0.09, 0.93, 0.88);
      u.drawRect(
          glass,
          Paint()
            ..shader = ui.Gradient.linear(glass.topCenter, glass.bottomCenter,
                const <Color>[IsoColors.skyTop, IsoColors.skyLow]));
      u.drawRect(const Rect.fromLTRB(0.485, 0.09, 0.515, 0.88),
          Paint()..color = IsoColors.wood);
      u.drawRect(const Rect.fromLTRB(0.07, 0.47, 0.93, 0.51),
          Paint()..color = IsoColors.wood);
      u.drawRect(const Rect.fromLTRB(-0.04, 0.88, 1.04, 1.0),
          Paint()..color = _shade(IsoColors.wood, 0.15));
    });
  }

  @override
  bool shouldRepaint(IsoShellPainter old) =>
      old.k != k ||
      old.offset != offset ||
      old.arrange != arrange ||
      old.okCells.length != okCells.length ||
      old.okWall.length != okWall.length ||
      old.selected?.spot != selected?.spot ||
      old.selected?.id != selected?.id;
}

/// Stand-in for a thing without a picture: a wooden box (rug: a flat mat).
class IsoStubPainter extends CustomPainter {
  const IsoStubPainter(this.rug);
  final bool rug;

  @override
  void paint(Canvas c, Size s) {
    final Paint p = Paint()..color = rug ? const Color(0xFFC85A4A) : IsoColors.wood;
    if (rug) {
      c.drawOval(Offset.zero & s, p);
    } else {
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(s.width * 0.15, s.height * 0.2, s.width * 0.7,
                  s.height * 0.8),
              const Radius.circular(4)),
          p);
    }
  }

  @override
  bool shouldRepaint(IsoStubPainter old) => old.rug != rug;
}

/// Door without a picture.
class IsoDoorPainter extends CustomPainter {
  const IsoDoorPainter();

  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = _shade(IsoColors.wood, -0.2));
    c.drawRect(Rect.fromLTRB(s.width * 0.1, s.height * 0.06, s.width * 0.9, s.height),
        Paint()..color = IsoColors.wood);
    c.drawCircle(Offset(s.width * 0.8, s.height * 0.55), s.width * 0.04,
        Paint()..color = IsoColors.gold);
  }

  @override
  bool shouldRepaint(IsoDoorPainter old) => false;
}
