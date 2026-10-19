import 'dart:math' as math;

import 'package:finlit/roomlab_b/depth.dart';
import 'package:finlit/roomlab_b/model.dart';
import 'package:finlit/roomlab_b/scene.dart';
import 'package:flutter_test/flutter_test.dart';

DepthBox box(num x0, num x1, num y0, num y1, int tie) => DepthBox(
    x0: x0.toDouble(),
    x1: x1.toDouble(),
    y0: y0.toDouble(),
    y1: y1.toDouble(),
    tie: tie);

/// Position of tie [t] in the draw order (smaller = drawn earlier = behind).
int pos(List<DepthBox> boxes, int t) {
  final List<int> order = depthOrder(boxes).order;
  return order.indexWhere((int i) => boxes[i].tie == t);
}

void main() {
  group('§6 pairs', () {
    test('T1: a=x[1,2)y[0,1), b=x[0,1)y[5,6) — no edge either way', () {
      final DepthBox a = box(1, 2, 0, 1, 1);
      final DepthBox b = box(0, 1, 5, 6, 2);
      expect(depthEdge(a, b), 0);
      expect(depthEdge(b, a), 0);
      // Order falls back to the tie-break (x0+y0): a (1) before b (5).
      expect(pos(<DepthBox>[b, a], 1), 0);
      expect(depthOrder(<DepthBox>[a, b]).cycleFallback, isFalse);
    });

    test('T2: a=x[0,1)y[0,3), b=x[1,2)y[0,1) — b after a (x1+y1 fails)', () {
      final DepthBox a = box(0, 1, 0, 3, 1);
      final DepthBox b = box(1, 2, 0, 1, 2);
      expect(depthEdge(b, a), 1);
      expect(depthEdge(a, b), -1);
      expect(pos(<DepthBox>[b, a], 2), greaterThan(pos(<DepthBox>[b, a], 1)));
    });

    test('T3: sofa x[0,3)y[0,1), Finni (0.5;1.4) in front', () {
      final DepthBox sofa = box(0, 3, 0, 1, 1);
      final DepthBox finni = DepthBox.point(0.5, 1.4, tie: heroTie);
      expect(depthEdge(finni, sofa), 1);
      final List<DepthBox> l = <DepthBox>[finni, sofa];
      expect(pos(l, heroTie), greaterThan(pos(l, 1)));
    });

    test('T4: sofa x[0,3)y[0,1), Finni (3.3;0.5) at its end — in front', () {
      final DepthBox sofa = box(0, 3, 0, 1, 1);
      final DepthBox finni = DepthBox.point(3.3, 0.5, tie: heroTie);
      expect(depthEdge(finni, sofa), 1);
      final List<DepthBox> l = <DepthBox>[finni, sofa];
      expect(pos(l, heroTie), greaterThan(pos(l, 1)));
    });

    test('T5: sofa x[0,3)y[2,3), Finni (2.5;1.5) behind it', () {
      final DepthBox sofa = box(0, 3, 2, 3, 1);
      final DepthBox finni = DepthBox.point(2.5, 1.5, tie: heroTie);
      expect(depthEdge(finni, sofa), -1);
      final List<DepthBox> l = <DepthBox>[sofa, finni];
      expect(pos(l, heroTie), lessThan(pos(l, 1)));
    });

    test('3×2 sofa next to 1×3 bookcase: bookcase in front when to its +x',
        () {
      // Sofa x[0,3)y[0,2), bookcase x[3,4)y[0,3): separated along x.
      final DepthBox sofa = box(0, 3, 0, 2, 1);
      final DepthBox shelf = box(3, 4, 0, 3, 2);
      expect(depthEdge(shelf, sofa), 1);
      // Bookcase x[0,1)y[2,5) below-left of a sofa x[1,4)y[0,2): no x
      // separation (shelf.x1 = 1 = sofa.x0 → sofa ahead on x), shelf ahead
      // on y → opposite signs; their screen intervals only touch → no edge.
      final DepthBox sofa2 = box(1, 4, 0, 2, 3);
      final DepthBox shelf2 = box(0, 1, 2, 5, 4);
      expect(depthEdge(shelf2, sofa2), 0);
      // Bookcase x[1,2)y[2,5) right in front of the sofa: in front.
      final DepthBox shelf3 = box(1, 2, 2, 5, 5);
      expect(depthEdge(shelf3, sofa2), 1);
    });

    test('pinwheel of four boxes around a hole: no cycle', () {
      final List<DepthBox> l = <DepthBox>[
        box(0, 2, 0, 1, 1),
        box(2, 3, 0, 2, 2),
        box(1, 3, 2, 3, 3),
        box(0, 1, 1, 3, 4),
      ];
      final DepthResult r = depthOrder(l);
      expect(r.cycleFallback, isFalse);
      expect(r.order.length, 4);
    });
  });

  group('T6: exhaustive pairs and random rooms', () {
    // All bases 1×1…3×3 on a 6×6 floor.
    final List<DepthBox> all = <DepthBox>[];
    int t = 1;
    for (int w = 1; w <= 3; w++) {
      for (int d = 1; d <= 3; d++) {
        for (int x = 0; x + w <= 6; x++) {
          for (int y = 0; y + d <= 6; y++) {
            all.add(box(x, x + w, y, y + d, t++));
          }
        }
      }
    }
    bool overlap(DepthBox a, DepthBox b) =>
        a.x0 < b.x1 && b.x0 < a.x1 && a.y0 < b.y1 && b.y0 < a.y1;

    test('every disjoint pair: edge is antisymmetric, never both ways', () {
      int edges = 0;
      for (int i = 0; i < all.length; i++) {
        for (int j = i + 1; j < all.length; j++) {
          final DepthBox a = all[i];
          final DepthBox b = all[j];
          if (overlap(a, b)) continue;
          final int ab = depthEdge(a, b);
          final int ba = depthEdge(b, a);
          expect(ab, -ba, reason: '$a vs $b');
          if (ab != 0) edges++;
        }
      }
      expect(edges, greaterThan(1000)); // the test really compares pairs
    });

    test('random rooms with Finni: acyclic and every edge respected', () {
      final math.Random rnd = math.Random(19);
      for (int round = 0; round < 400; round++) {
        final List<DepthBox> l = <DepthBox>[];
        for (int k = 0; k < 40 && l.length < 9; k++) {
          final DepthBox c = all[rnd.nextInt(all.length)];
          if (l.every((DepthBox o) => !overlap(o, c))) {
            l.add(box(c.x0, c.x1, c.y0, c.y1, l.length + 1));
          }
        }
        // Finni on a free cell centre, sometimes mid-step between cells.
        for (int k = 0; k < 20; k++) {
          final double fx = rnd.nextInt(6) + 0.5 + (rnd.nextBool() ? 0.5 : 0);
          final double fy = rnd.nextInt(6) + 0.5;
          final DepthBox f = DepthBox.point(fx, fy, tie: heroTie);
          if (fx + 0.25 <= 6 && l.every((DepthBox o) => !overlap(o, f))) {
            l.add(f);
            break;
          }
        }
        final DepthResult r = depthOrder(l);
        expect(r.cycleFallback, isFalse, reason: '$l');
        final List<int> at = List<int>.filled(l.length, 0);
        for (int i = 0; i < r.order.length; i++) {
          at[r.order[i]] = i;
        }
        for (int i = 0; i < l.length; i++) {
          for (int j = 0; j < l.length; j++) {
            if (depthEdge(l[i], l[j]) > 0) {
              expect(at[i], greaterThan(at[j]), reason: '${l[i]} vs ${l[j]}');
            }
          }
        }
      }
    });
  });

  group('draw plan', () {
    test('rug under the sofa: separate layer, not in the depth graph', () {
      final RoomModel m = RoomModel(items: <Placed>[
        Placed(uid: 1, def: defById('rug_big'), x: 2, y: 2),
        Placed(uid: 2, def: defById('sofa'), x: 2, y: 3),
        Placed(uid: 3, def: defById('picture'), x: 1, y: 0),
        Placed(uid: 4, def: defById('ceiling_lamp'), x: 3, y: 3),
      ]);
      expect(m.canPlace(m.items[1]), isTrue);
      final DrawPlan plan = buildDrawPlan(m, hero: (3.5, 5.5));
      expect(plan.rugs.map((Placed p) => p.uid), <int>[1]);
      expect(plan.wall.map((Placed p) => p.uid), <int>[3]);
      expect(plan.ceiling.map((Placed p) => p.uid), <int>[4]);
      expect(plan.sorted.length, 2);
      // Finni at y 5.5 stands in front of the sofa (y[3,5)).
      expect(plan.sorted.last.hero, isTrue);
    });

    test('initial room: no cycle, Finni behind the sofa when behind it', () {
      final RoomModel m = RoomModel.initial();
      final Placed sofa = m.items.firstWhere((Placed p) => p.def.id == 'sofa');
      // Sofa x[4,7) y[7,9); Finni right behind it at (5.5; 6.5).
      final DrawPlan plan = buildDrawPlan(m, hero: (5.5, 6.5));
      expect(plan.cycleFallback, isFalse);
      final int hero = plan.sorted.indexWhere((Drawable d) => d.hero);
      final int s = plan.sorted.indexWhere((Drawable d) => d.item == sofa);
      expect(hero, lessThan(s));
    });
  });
}
