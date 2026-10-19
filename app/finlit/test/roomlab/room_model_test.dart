import 'package:finlit/roomlab/catalog.dart';
import 'package:finlit/roomlab/iso.dart';
import 'package:finlit/roomlab/room_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const IsoGrid grid = IsoGrid();

  group('projection', () {
    test('every cell centre maps to the screen and back to the same cell', () {
      for (int x = 0; x < grid.cols; x++) {
        for (int y = 0; y < grid.rows; y++) {
          expect(grid.cellAt(grid.cellCenter(x, y)), (x, y));
        }
      }
    });

    test('points near a cell corner stay in their own cell (floor, not round)', () {
      // 0.1 cell inside the top vertex of cell (3,4).
      expect(grid.cellAt(grid.toScreen(3.1, 4.1)), (3, 4));
      expect(grid.cellAt(grid.toScreen(3.9, 4.9)), (3, 4));
      expect(grid.cellAt(grid.toScreen(-0.1, 2)), isNull);
      expect(grid.cellAt(grid.toScreen(8.05, 2)), isNull);
    });

    test('2:1 diamond: one step in x is +halfW, +halfH on screen', () {
      final Offset a = grid.toScreen(2, 2);
      final Offset b = grid.toScreen(3, 2);
      final Offset c = grid.toScreen(2, 3);
      expect(b - a, Offset(grid.tileW / 2, grid.tileH / 2));
      expect(c - a, Offset(-grid.tileW / 2, grid.tileH / 2));
    });

    test('wall points map back to the same wall, slot and height', () {
      for (final WallSide side in WallSide.values) {
        for (double u = 0.5; u < 8; u += 1) {
          final WallPoint? w = grid.wallAt(grid.wallToScreen(side, u, 70));
          expect(w?.side, side);
          expect(w!.u, closeTo(u, 1e-9));
          expect(w.h, closeTo(70, 1e-9));
        }
      }
      // Floor points are not on a wall.
      expect(grid.wallAt(grid.cellCenter(4, 4)), isNull);
    });
  });

  group('placement', () {
    test('snapping: a 2x1 item dropped near a cell centres its footprint on the finger', () {
      expect(dropOrigin(3.6, 2.4, 2, 1), (3, 2));
      expect(dropOrigin(3.4, 2.4, 2, 1), (2, 2));
      expect(dropOrigin(0.2, 0.2, 2, 2), (-1, -1));
    });

    test('outside the room is refused on every side', () {
      final RoomLayout room = RoomLayout();
      expect(room.check(const Placement.floor('bed', 7, 0)), PlaceBlock.outside);
      expect(room.check(const Placement.floor('bed', 6, 7)), PlaceBlock.ok);
      expect(room.check(const Placement.floor('bed', -1, 3)), PlaceBlock.outside);
      expect(room.check(const Placement.floor('bed', 3, 8)), PlaceBlock.outside);
      expect(room.check(const Placement.floor('bed', 7, 6, flip: true)), PlaceBlock.ok);
      expect(room.check(const Placement.floor('bed', 7, 7, flip: true)), PlaceBlock.outside);
    });

    test('furniture cannot overlap furniture, but may stand on a rug', () {
      final RoomLayout room = RoomLayout()
        ..placed['bed'] = const Placement.floor('bed', 2, 2)
        ..placed['rug'] = const Placement.floor('rug', 5, 5);
      expect(room.check(const Placement.floor('chair', 3, 2)), PlaceBlock.overlap);
      expect(room.check(const Placement.floor('chair', 4, 2)), PlaceBlock.ok);
      expect(room.check(const Placement.floor('desk', 1, 1)), PlaceBlock.ok); // x[1,2) y[1,3)
      expect(room.check(const Placement.floor('desk', 2, 1)), PlaceBlock.overlap);
      expect(room.check(const Placement.floor('chair', 6, 6)), PlaceBlock.ok);
      // An item never clashes with itself when moved.
      expect(room.check(const Placement.floor('bed', 3, 2)), PlaceBlock.ok);
    });

    test('flip swaps the footprint and is checked again', () {
      final RoomLayout room = RoomLayout()..placed['chair'] = const Placement.floor('chair', 3, 3);
      const Placement bed = Placement.floor('bed', 2, 3); // x[2,4) y[3,4)
      expect(room.check(bed), PlaceBlock.overlap);
      expect(bed.flipped().fw, 1);
      expect(bed.flipped().fd, 2);
      expect(room.check(bed.flipped()), PlaceBlock.ok); // x[2,3) y[3,5)
    });

    test('the hero cell is refused for furniture but not for a rug', () {
      final RoomLayout room = RoomLayout();
      final Set<(int, int)> hero = <(int, int)>{(4, 4)};
      expect(room.check(const Placement.floor('chair', 4, 4), hero: hero), PlaceBlock.hero);
      expect(room.check(const Placement.floor('rug', 3, 3), hero: hero), PlaceBlock.ok);
    });

    test('wall items stay on the wall and off the door and the window', () {
      final RoomLayout room = RoomLayout()
        ..placed['picture'] = const Placement.wall('picture', WallSide.left, 1);
      expect(room.check(const Placement.wall('clock', WallSide.left, 2)), PlaceBlock.overlap);
      expect(room.check(const Placement.wall('clock', WallSide.left, 3)), PlaceBlock.ok);
      expect(room.check(Placement.wall('clock', WallSide.left, roomLabDoor.u0)), PlaceBlock.feature);
      expect(room.check(Placement.wall('wallshelf', WallSide.right, roomLabWindow.u0 - 1)),
          PlaceBlock.feature);
      expect(room.check(const Placement.wall('wallshelf', WallSide.right, 7)), PlaceBlock.outside);
      expect(room.check(const Placement.wall('wallshelf', WallSide.right, 6)), PlaceBlock.ok);
    });

    test('saved layout round-trips; broken entries go back to the shelf', () {
      final RoomLayout a = RoomLayout.initial()
        ..placed['desk'] = const Placement.floor('desk', 6, 3, flip: true)
        ..deleted.add('bear');
      final RoomLayout b = RoomLayout.fromJson(a.toJson());
      expect(b.placed.keys.toSet(), a.placed.keys.toSet());
      expect(b.placed['desk']!.flip, isTrue);
      expect(b.deleted, <String>{'bear'});
      expect(b.inventory.map((ItemDef d) => d.id), isNot(contains('bear')));

      final RoomLayout c = RoomLayout.fromJson(<String, Object?>{
        'placed': <Object?>[
          <String, Object?>{'id': 'bed', 'x': 0, 'y': 0, 'flip': false},
          <String, Object?>{'id': 'wardrobe', 'x': 1, 'y': 0, 'flip': false}, // overlaps bed
          <String, Object?>{'id': 'chair', 'x': 12, 'y': 0}, // old bigger room
          <String, Object?>{'id': 'sofa', 'x': 3, 'y': 3}, // unknown
        ],
      });
      expect(c.placed.keys, <String>['bed']);
      expect(c.inventory.map((ItemDef d) => d.id), containsAll(<String>['wardrobe', 'chair']));
    });

    test('targets mode snaps to the nearest free target', () {
      final RoomLayout room = RoomLayout()..placed['bed'] = const Placement.floor('bed', 3, 3);
      final Placement? p = snapToTarget(room, const Placement.floor('chair', 4, 3),
          const <(int, int)>[(3, 3), (5, 5), (0, 0)]);
      expect((p!.x, p.y), (5, 5));
      expect(snapToTarget(room, const Placement.floor('chair', 4, 3), const <(int, int)>[(3, 3)]), isNull);
    });
  });

  group('hero path', () {
    test('walks around furniture with 4-connected steps', () {
      final RoomLayout room = RoomLayout()
        ..placed['wardrobe'] = const Placement.floor('wardrobe', 2, 0, flip: true) // x[2,3) y[0,2)
        ..placed['bed'] = const Placement.floor('bed', 2, 2, flip: true) // x[2,3) y[2,4)
        ..placed['rug'] = const Placement.floor('rug', 0, 4); // rugs do not block
      final Set<(int, int)> blocked = room.blockedCells();
      final List<(int, int)> path = findPath((0, 0), (4, 0), blocked)!;
      expect(path.last, (4, 0));
      (int, int) at = (0, 0);
      for (final (int, int) c in path) {
        expect(blocked.contains(c), isFalse);
        expect((c.$1 - at.$1).abs() + (c.$2 - at.$2).abs(), 1);
        at = c;
      }
      // Furniture blocks x=2, y 0..3 -> detour through (2,4): 6 + 6 steps.
      expect(path.length, 12);
    });

    test('unreachable or blocked target gives no path', () {
      final Set<(int, int)> wall = <(int, int)>{for (int y = 0; y < 8; y++) (3, y)};
      expect(findPath((0, 0), (5, 5), wall), isNull);
      expect(findPath((0, 0), (3, 1), wall), isNull);
      expect(findPath((0, 0), (9, 1), const <(int, int)>{}), isNull);
      expect(findPath((1, 1), (1, 1), const <(int, int)>{}), isEmpty);
    });
  });
}
