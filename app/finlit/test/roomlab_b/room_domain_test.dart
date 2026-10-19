import 'dart:math' as math;
import 'dart:ui';

import 'package:finlit/roomlab_b/camera.dart';
import 'package:finlit/roomlab_b/iso.dart';
import 'package:finlit/roomlab_b/model.dart';
import 'package:finlit/roomlab_b/path.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('projection', () {
    final RoomFrame f = RoomFrame(cols: 12, rows: 10, wallH: 120);
    final IsoProj p = f.proj;

    test('grid → screen → grid round trip', () {
      final math.Random rnd = math.Random(7);
      for (int i = 0; i < 200; i++) {
        final double x = rnd.nextDouble() * 12;
        final double y = rnd.nextDouble() * 10;
        final (double gx, double gy) = p.toGrid(p.toScreen(x, y));
        expect(gx, closeTo(x, 1e-9));
        expect(gy, closeTo(y, 1e-9));
      }
    });

    test('2:1 tile 48×24 and cell picking by floor', () {
      final Offset a = p.toScreen(0, 0);
      expect(p.toScreen(1, 0) - a, const Offset(24, 12));
      expect(p.toScreen(0, 1) - a, const Offset(-24, 12));
      // Centre of cell (3, 4) and a point just inside its top vertex.
      expect(p.toCell(p.toScreen(3.5, 4.5)), (3, 4));
      expect(p.toCell(p.toScreen(3.01, 4.01)), (3, 4));
      expect(p.toCell(p.toScreen(2.99, 4.5)), (2, 4));
    });

    test('walls: screen → (u, z) inverts the wall planes', () {
      final (double u, double z) = p.toLeftWall(p.toScreen(0, 6.5, 40));
      expect(u, closeTo(6.5, 1e-9));
      expect(z, closeTo(40, 1e-9));
      final (double u2, double z2) = p.toRightWall(p.toScreen(9.25, 0, 70));
      expect(u2, closeTo(9.25, 1e-9));
      expect(z2, closeTo(70, 1e-9));
    });

    test('room picture contains every floor corner and the wall tops', () {
      final Rect r = Offset.zero & f.size;
      for (final (double, double, double) c in <(double, double, double)>[
        (0, 0, 120),
        (12, 0, 120),
        (0, 10, 120),
        (12, 10, 0),
        (12, 0, 0),
        (0, 10, 0),
      ]) {
        expect(r.contains(p.toScreen(c.$1, c.$2, c.$3)), isTrue, reason: '$c');
      }
    });
  });

  group('placement', () {
    Placed put(String id, int x, int y,
            {int uid = 50, bool rot = false, WallSide side = WallSide.left}) =>
        Placed(uid: uid, def: defById(id), x: x, y: y, rot: rot, side: side);

    test('rug under furniture is fine, furniture on furniture is not', () {
      final RoomModel m =
          RoomModel(items: <Placed>[put('rug_big', 4, 4, uid: 1)]);
      expect(m.canPlace(put('sofa', 4, 4)), isTrue);
      m.items.add(put('sofa', 4, 4, uid: 2));
      expect(m.canPlace(put('table', 6, 5)),
          isFalse); // overlaps sofa x[4,7)y[4,6)
      expect(m.canPlace(put('table', 6, 6)), isTrue);
      expect(m.canPlace(put('rug_round', 5, 5)), isFalse); // rug on rug
      expect(m.canPlace(put('rug_round', 7, 4)), isTrue);
      // Moving the sofa onto itself ignores its own cells.
      expect(m.canPlace(put('sofa', 4, 5, uid: 2), ignoreUid: 2), isTrue);
    });

    test('3×2 sofa against the far wall and the right edge', () {
      final RoomModel m = RoomModel();
      expect(m.canPlace(put('sofa', 9, 0)), isTrue); // x[9,12) fits
      expect(m.canPlace(put('sofa', 10, 0)), isFalse); // x 13 > 12
      expect(m.canPlace(put('sofa', 10, 0, rot: true)), isTrue); // 2×3
      expect(m.canPlace(put('sofa', 10, 8, rot: true)), isFalse); // y 11 > 10
      expect(m.canPlace(put('bookcase', 11, 7)), isTrue); // 1×3 y[7,10)
      expect(m.canPlace(put('bookcase', 11, 8)), isFalse);
      expect(m.canPlace(put('sofa', -1, 0)), isFalse);
    });

    test('doorway stays free for furniture, rugs may lie there', () {
      final RoomModel m = RoomModel();
      expect(m.canPlace(put('bookcase', 0, 5)), isFalse); // y[5,8) ∋ 6
      expect(m.canPlace(put('bookcase', 0, 2)), isTrue); // y[2,5)
      expect(m.canPlace(put('runner', 0, 5)), isTrue);
    });

    test('wall items: inside the wall, not on the door, window or each other',
        () {
      final RoomModel m = RoomModel();
      expect(m.canPlace(put('picture', 6, 0, side: WallSide.left)), isFalse);
      expect(m.canPlace(put('picture', 4, 0, side: WallSide.left)), isTrue);
      expect(m.canPlace(put('picture', 9, 0, side: WallSide.left)),
          isFalse); // 11 > 10
      expect(m.canPlace(put('picture', 10, 0, side: WallSide.right)),
          isTrue); // 12 ≤ 12
      expect(m.canPlace(put('picture', 3, 0, side: WallSide.right)),
          isFalse); // window
      m.items.add(put('picture', 0, 0, uid: 1, side: WallSide.right));
      expect(m.canPlace(put('clock', 1, 0, side: WallSide.right)), isFalse);
      expect(m.canPlace(put('clock', 1, 0, side: WallSide.left)), isTrue);
    });

    test('saved layout round trip; broken and colliding entries go back', () {
      final RoomModel a = RoomModel.initial();
      final RoomModel b = RoomModel.fromJson(a.toJson());
      expect(b.toJson(), a.toJson());
      final RoomModel c = RoomModel.fromJson(<String, Object?>{
        'items': <Object?>[
          <String, Object?>{'uid': 1, 'id': 'sofa', 'x': 0, 'y': 0},
          <String, Object?>{
            'uid': 2,
            'id': 'sofa',
            'x': 1,
            'y': 1
          }, // over count
          <String, Object?>{
            'uid': 3,
            'id': 'table',
            'x': 1,
            'y': 1
          }, // collides
          <String, Object?>{'uid': 4, 'id': 'nope', 'x': 5, 'y': 5},
          <String, Object?>{'uid': 5, 'id': 'chair', 'x': 30, 'y': 5},
          'garbage',
        ],
      });
      expect(c.items.map((Placed p) => p.uid), <int>[1]);
    });

    test('initial layout is valid', () {
      final RoomModel m = RoomModel.initial();
      for (final Placed p in m.items) {
        expect(m.canPlace(p), isTrue, reason: p.def.id);
      }
    });
  });

  group('path', () {
    List<List<bool>> grid(int c, int r) =>
        List<List<bool>>.generate(c, (_) => List<bool>.filled(r, false));

    test('walks around a wall of furniture through the gap', () {
      final List<List<bool>> g = grid(6, 6);
      for (int y = 0; y < 5; y++) {
        g[3][y] = true; // wall at x=3 with a gap at y=5
      }
      final List<Cell>? p = findPath(g, (0, 0), (5, 0));
      expect(p, isNotNull);
      expect(p!.first, (0, 0));
      expect(p.last, (5, 0));
      expect(p, contains((3, 5)));
      for (final Cell c in p) {
        expect(g[c.$1][c.$2], isFalse);
      }
      // Each step is a neighbour, diagonals never cut a blocked corner.
      for (int i = 1; i < p.length; i++) {
        final int dx = p[i].$1 - p[i - 1].$1;
        final int dy = p[i].$2 - p[i - 1].$2;
        expect(dx.abs() <= 1 && dy.abs() <= 1, isTrue);
        if (dx != 0 && dy != 0) {
          expect(g[p[i - 1].$1 + dx][p[i - 1].$2], isFalse);
          expect(g[p[i - 1].$1][p[i - 1].$2 + dy], isFalse);
        }
      }
    });

    test('unreachable goal → null; walk target is the nearest reachable', () {
      final List<List<bool>> g = grid(6, 6);
      for (int i = 0; i < 6; i++) {
        g[3][i] = true; // full wall
      }
      expect(findPath(g, (0, 0), (5, 5)), isNull);
      expect(findPath(g, (0, 0), (3, 2)), isNull); // goal blocked
      expect(walkTarget(g, (0, 0), (5, 2)), (2, 2));
    });

    test('Finni standing on a fresh piece of furniture can step off', () {
      final List<List<bool>> g = grid(4, 4);
      g[1][1] = true;
      expect(findPath(g, (1, 1), (3, 3)), isNotNull);
    });

    test('real room: from the door to the window around furniture', () {
      final RoomModel m = RoomModel.initial();
      final List<Cell>? p = findPath(m.blockedGrid(), (0, 6), (6, 0));
      expect(p, isNotNull);
      final List<List<bool>> b = m.blockedGrid();
      for (final Cell c in p!) {
        expect(b[c.$1][c.$2], isFalse);
      }
    });
  });

  group('camera', () {
    const Size room = Size(552, 408);
    for (final Size vp in const <Size>[
      Size(360, 420),
      Size(640, 250),
      Size(1024, 600)
    ]) {
      test('pan and zoom keep the room on screen at $vp', () {
        RoomCamera c = RoomCamera.fit(vp, room);
        expect(c.visibleShare(vp, room), closeTo(1, 1e-9));
        final math.Random rnd = math.Random(3);
        for (int i = 0; i < 300; i++) {
          c = c.move(vp, room,
              delta: Offset(rnd.nextDouble() * 4000 - 2000,
                  rnd.nextDouble() * 4000 - 2000),
              factor: math.exp(rnd.nextDouble() * 4 - 2),
              focal: Offset(
                  rnd.nextDouble() * vp.width, rnd.nextDouble() * vp.height));
          expect(
              c.scale,
              inInclusiveRange(RoomCamera.minScale(vp, room) - 1e-9,
                  RoomCamera.maxScale(vp, room) + 1e-9));
          final Rect r = c.offset & (room * c.scale);
          // At least (1 − overscroll) of the viewport (or the whole room if
          // smaller) is covered on each axis.
          final double needW = math.min(r.width, vp.width) *
              (r.width > vp.width ? 1 - RoomCamera.overscroll : 1);
          final double needH = math.min(r.height, vp.height) *
              (r.height > vp.height ? 1 - RoomCamera.overscroll : 1);
          final Rect i2 = r.intersect(Offset.zero & vp);
          expect(i2.width, greaterThanOrEqualTo(needW - 1e-6));
          expect(i2.height, greaterThanOrEqualTo(needH - 1e-6));
        }
      });
    }

    test('zoom keeps the point under the fingers in place', () {
      const Size vp = Size(1024, 600);
      final RoomCamera c = RoomCamera.fit(vp, room);
      const Offset focal = Offset(500, 300);
      final Offset world = c.toWorld(focal);
      final RoomCamera z = c.move(vp, room, factor: 1.6, focal: focal);
      expect(z.toScreen(world).dx, closeTo(focal.dx, 1e-6));
      expect(z.toScreen(world).dy, closeTo(focal.dy, 1e-6));
    });
  });
}
