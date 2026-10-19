import 'dart:math' as math;

import 'package:finlit/data/storage.dart';
import 'package:finlit/roomlab/art.dart';
import 'package:finlit/roomlab/iso.dart';
import 'package:finlit/roomlab/room_painter.dart';
import 'package:finlit/roomlab/roomlab_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<MemoryStorage> pumpLab(WidgetTester tester, Size size, {MemoryStorage? storage}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final MemoryStorage s = storage ?? MemoryStorage();
  // No pictures: the procedural stand-ins are drawn.
  await tester.pumpWidget(MaterialApp(home: RoomLabScreen(storage: s, art: RoomLabArt())));
  await tester.pump();
  return s;
}

/// Global position of the centre of floor cell (x, y), same camera as the screen.
Offset cellOnScreen(WidgetTester tester, int x, int y) {
  final Finder room = find.byWidgetPredicate((Widget w) => w is CustomPaint && w.painter is RoomPainter);
  final Rect r = tester.getRect(room);
  const IsoGrid g = IsoGrid();
  final Size cs = g.contentSize;
  final double k = math.min((r.width - 16) / cs.width, (r.height - 16) / cs.height);
  final Offset cam = Offset((r.width - cs.width * k) / 2, (r.height - cs.height * k) / 2);
  return r.topLeft + cam + g.cellCenter(x, y) * k;
}

String counter(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey<String>('roomlab:counter'))).data!;

void main() {
  for (final Size size in const <Size>[Size(360, 640), Size(640, 360), Size(1024, 768)]) {
    testWidgets('lays out without overflow at ${size.width.toInt()}x${size.height.toInt()}', (WidgetTester tester) async {
      await pumpLab(tester, size);
      expect(tester.takeException(), isNull);
      expect(find.text('Комната (демо A)'), findsOneWidget);
      // Shelf tiles and header buttons are at least 48 dp.
      for (final Element e in find.byType(IconButton).evaluate()) {
        final Size s = tester.getSize(find.byWidget(e.widget));
        expect(s.shortestSide, greaterThanOrEqualTo(48));
      }
      final Size tile = tester.getSize(find.byKey(const ValueKey<String>('roomlab:item:chair')));
      expect(tile.shortestSide, greaterThanOrEqualTo(48));
    });
  }

  testWidgets('tap a shelf item, tap a free cell: it stands there and is saved', (WidgetTester tester) async {
    final MemoryStorage storage = await pumpLab(tester, const Size(360, 640));
    expect(counter(tester), 'В комнате: 4 · на полке: 9');
    await tester.tap(find.byKey(const ValueKey<String>('roomlab:item:chair')));
    await tester.pump();
    // (0,1) is under the bed: refused, nothing changes.
    await tester.tapAt(cellOnScreen(tester, 0, 1));
    await tester.pump();
    expect(counter(tester), 'В комнате: 4 · на полке: 9');
    await tester.tapAt(cellOnScreen(tester, 6, 2));
    await tester.pump();
    expect(counter(tester), 'В комнате: 5 · на полке: 8');
    final Map<String, Object?>? saved = await storage.read('roomlab_a_layout');
    final List<Object?> placed = saved!['placed']! as List<Object?>;
    expect(placed.whereType<Map<String, Object?>>().any((Map<String, Object?> p) => p['id'] == 'chair' && p['x'] == 6 && p['y'] == 2),
        isTrue);
    await tester.pump(const Duration(seconds: 1)); // let the hint timer run out
  });

  testWidgets('saved layout comes back on the next start', (WidgetTester tester) async {
    final MemoryStorage storage = MemoryStorage();
    await storage.write('roomlab_a_layout', <String, Object?>{
      'placed': <Object?>[
        <String, Object?>{'id': 'wardrobe', 'x': 0, 'y': 0, 'flip': false},
      ],
      'deleted': <Object?>['bear'],
    });
    await pumpLab(tester, const Size(360, 640), storage: storage);
    await tester.pump();
    expect(counter(tester), 'В комнате: 1 · на полке: 11');
  });
}
