import 'dart:math';

import 'package:finlit/roomlab/depth.dart';
import 'package:flutter_test/flutter_test.dart';

// Depth order of the room lab. Cases T1–T6 come from
// docs/final/room-iso-razbor.md §6 (H004); each one fails on a known wrong
// rule (asymmetric inFront, single x1+y1 key, missing overlap filter).

DepthBox box(String id, int x0, int x1, int y0, int y1) =>
    DepthBox(id, x0.toDouble(), y0.toDouble(), x1.toDouble(), y1.toDouble());

List<String> ids(List<DepthBox> boxes) =>
    depthOrder(boxes).order.map((DepthBox b) => b.id).toList();

const double r = 0.25;

void main() {
  test('T1: boxes separated in opposite directions get no edge; order is the tie-break, both ways', () {
    final DepthBox a = box('a', 1, 2, 0, 1);
    final DepthBox b = box('b', 0, 1, 5, 6);
    expect(frontOf(a, b), 0);
    expect(frontOf(b, a), 0);
    // Tie-break x0+y0: a = 1, b = 5 -> a first, whatever the input order.
    expect(ids(<DepthBox>[a, b]), <String>['a', 'b']);
    expect(ids(<DepthBox>[b, a]), <String>['a', 'b']);
  });

  test('T2: long box behind a short one: b after a (single x1+y1 key would say a after b)', () {
    final DepthBox a = box('a', 0, 1, 0, 3);
    final DepthBox b = box('b', 1, 2, 0, 1);
    expect(frontOf(b, a), 1);
    expect(frontOf(a, b), -1);
    expect(ids(<DepthBox>[b, a]), <String>['a', 'b']);
    expect(ids(<DepthBox>[a, b]), <String>['a', 'b']);
  });

  test('T3: Finni in front of the sofa long side is drawn after it', () {
    final DepthBox sofa = box('sofa', 0, 3, 0, 1);
    final DepthBox finni = DepthBox.mover('finni', 0.5, 1.4, r);
    expect(ids(<DepthBox>[finni, sofa]), <String>['sofa', 'finni']);
  });

  test('T4: Finni at the sofa end is drawn after it', () {
    final DepthBox sofa = box('sofa', 0, 3, 0, 1);
    final DepthBox finni = DepthBox.mover('finni', 3.3, 0.5, r);
    expect(ids(<DepthBox>[finni, sofa]), <String>['sofa', 'finni']);
  });

  test('T5: Finni behind the sofa is drawn before it', () {
    final DepthBox sofa = box('sofa', 0, 3, 2, 3);
    final DepthBox finni = DepthBox.mover('finni', 2.5, 1.5, r);
    expect(ids(<DepthBox>[sofa, finni]), <String>['finni', 'sofa']);
  });

  test('pinwheel of four boxes around an empty cell has one valid order', () {
    final DepthBox a = box('a', 0, 2, 0, 1);
    final DepthBox b = box('b', 2, 3, 0, 2);
    final DepthBox c = box('c', 1, 3, 2, 3);
    final DepthBox d = box('d', 0, 1, 1, 3);
    final DepthResult res = depthOrder(<DepthBox>[c, d, b, a]);
    expect(res.hadCycle, isFalse);
    expect(res.order.map((DepthBox x) => x.id).toList(), <String>['a', 'd', 'b', 'c']);
  });

  test('three boxes around a corner: order respects every edge', () {
    // Wardrobe along y, bed along x, chair in the corner they leave.
    final DepthBox wardrobe = box('w', 0, 1, 0, 3);
    final DepthBox bed = box('b', 1, 3, 0, 1);
    final DepthBox chair = box('c', 1, 2, 1, 2);
    final List<String> got = ids(<DepthBox>[chair, bed, wardrobe]);
    expect(got.indexOf('w') < got.indexOf('b'), isTrue); // T2 shape
    expect(got.indexOf('w') < got.indexOf('c'), isTrue);
    expect(got.indexOf('b') < got.indexOf('c'), isTrue);
  });

  test('T6: every pair of footprints 1x1..3x3 on a 6x6 floor is antisymmetric', () {
    final List<DepthBox> all = <DepthBox>[];
    for (int w = 1; w <= 3; w++) {
      for (int d = 1; d <= 3; d++) {
        if (w * d > 6) continue;
        for (int x = 0; x + w <= 6; x++) {
          for (int y = 0; y + d <= 6; y++) {
            all.add(box('$w$d@$x,$y', x, x + w, y, y + d));
          }
        }
      }
    }
    bool disjoint(DepthBox a, DepthBox b) =>
        a.x0 >= b.x1 || b.x0 >= a.x1 || a.y0 >= b.y1 || b.y0 >= a.y1;
    int pairs = 0;
    for (final DepthBox a in all) {
      for (final DepthBox b in all) {
        if (identical(a, b) || !disjoint(a, b)) continue;
        expect(frontOf(a, b), -frontOf(b, a), reason: '$a vs $b');
        pairs++;
      }
    }
    expect(pairs, greaterThan(10000));
  });

  test('T6: random floors with Finni boxes sort without cycles and respect every edge', () {
    final Random rnd = Random(6);
    for (int run = 0; run < 400; run++) {
      final List<List<bool>> taken = List<List<bool>>.generate(6, (_) => List<bool>.filled(6, false));
      final List<DepthBox> boxes = <DepthBox>[];
      for (int k = 0; k < 14; k++) {
        final int w = 1 + rnd.nextInt(3);
        final int d = 1 + rnd.nextInt(2);
        final bool swap = rnd.nextBool();
        final int fw = swap ? d : w;
        final int fd = swap ? w : d;
        final int x = rnd.nextInt(7 - fw);
        final int y = rnd.nextInt(7 - fd);
        bool free = true;
        for (int i = x; i < x + fw; i++) {
          for (int j = y; j < y + fd; j++) {
            free = free && !taken[i][j];
          }
        }
        if (!free) continue;
        for (int i = x; i < x + fw; i++) {
          for (int j = y; j < y + fd; j++) {
            taken[i][j] = true;
          }
        }
        boxes.add(box('i$k', x, x + fw, y, y + fd));
      }
      // Finni and a pet stand on free cells, anywhere inside the cell.
      int movers = 0;
      for (int i = 0; i < 6 && movers < 2; i++) {
        for (int j = 0; j < 6 && movers < 2; j++) {
          if (taken[i][j] || rnd.nextInt(4) != 0) continue;
          boxes.add(DepthBox.mover('m$movers', i + 0.25 + rnd.nextDouble() * 0.5,
              j + 0.25 + rnd.nextDouble() * 0.5, r));
          movers++;
        }
      }
      final DepthResult res = depthOrder(boxes);
      expect(res.hadCycle, isFalse, reason: 'run $run: $boxes');
      expect(res.order.length, boxes.length);
      final Map<String, int> at = <String, int>{
        for (int i = 0; i < res.order.length; i++) res.order[i].id: i,
      };
      for (final DepthBox a in boxes) {
        for (final DepthBox b in boxes) {
          if (frontOf(a, b) > 0) {
            expect(at[a.id]! > at[b.id]!, isTrue, reason: 'run $run: $a must be after $b');
          }
        }
      }
    }
  });
}
