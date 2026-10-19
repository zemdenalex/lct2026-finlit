import 'package:finlit/data/storage.dart';
import 'package:finlit/roomlab_b/model.dart';
import 'package:finlit/roomlab_b/room_lab_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<MemoryStorage> pumpLab(WidgetTester tester, Size size,
    {MemoryStorage? storage}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final MemoryStorage s = storage ?? MemoryStorage();
  await tester.pumpWidget(MaterialApp(
    home: RoomLabScreen(storage: s, loadArt: false),
  ));
  await tester.pump();
  return s;
}

void main() {
  for (final Size size in const <Size>[
    Size(360, 640),
    Size(640, 360),
    Size(1024, 768),
  ]) {
    testWidgets('no overflow and ≥48 dp targets at $size',
        (WidgetTester t) async {
      await pumpLab(t, size);
      expect(t.takeException(), isNull);
      expect(find.byKey(const ValueKey<String>('lab:room')), findsOneWidget);
      expect(
          find.byKey(const ValueKey<String>('lab:shelf:sofa')), findsOneWidget);
      for (final String k in <String>[
        'lab:mode:edit',
        'lab:mode:live',
        'lab:daynight',
        'lab:center',
        'lab:zoom:in',
        'lab:shelf:sofa',
      ]) {
        final Size s = t.getSize(find.byKey(ValueKey<String>(k)));
        expect(s.width, greaterThanOrEqualTo(48), reason: k);
        expect(s.height, greaterThanOrEqualTo(48), reason: k);
      }
      // Live mode and night must also lay out.
      await t.tap(find.byKey(const ValueKey<String>('lab:mode:live')));
      await t.tap(find.byKey(const ValueKey<String>('lab:daynight')));
      await t.pump();
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('shelf → room → shelf, saved to storage', (WidgetTester t) async {
    final MemoryStorage s = await pumpLab(t, const Size(1024, 768));
    expect(await s.read(RoomLabScreen.saveKey), isNull);
    await t.tap(find.byKey(const ValueKey<String>('lab:shelf:globe')));
    await t.pump();
    final Map<String, Object?>? saved = await s.read(RoomLabScreen.saveKey);
    expect(saved, isNotNull);
    final RoomModel m = RoomModel.fromJson(saved!);
    expect(m.items.where((Placed p) => p.def.id == 'globe').length, 1);
    // Selected → action bar → back to the shelf.
    await t.tap(find.byKey(const ValueKey<String>('lab:remove')));
    await t.pump();
    final RoomModel m2 =
        RoomModel.fromJson((await s.read(RoomLabScreen.saveKey))!);
    expect(m2.items.where((Placed p) => p.def.id == 'globe'), isEmpty);
    // Reset restores the starting room.
    await t.tap(find.byKey(const ValueKey<String>('lab:reset')));
    await t.pump();
    final RoomModel m3 =
        RoomModel.fromJson((await s.read(RoomLabScreen.saveKey))!);
    expect(m3.toJson(), RoomModel.initial().toJson());
  });

  testWidgets('saved layout is restored on start', (WidgetTester t) async {
    final MemoryStorage s = MemoryStorage();
    final RoomModel m = RoomModel(items: <Placed>[
      Placed(uid: 1, def: defById('sofa'), x: 2, y: 2),
    ]);
    await s.write(RoomLabScreen.saveKey, m.toJson());
    await pumpLab(t, const Size(1024, 768), storage: s);
    await t.pump();
    // Only the sofa is in the room: the bed is back on the shelf (×1).
    expect(
        find.descendant(
            of: find.byKey(const ValueKey<String>('lab:shelf:bed')),
            matching: find.text('×1')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey<String>('lab:shelf:sofa')),
            matching: find.text('в комнате')),
        findsOneWidget);
  });

  testWidgets('drag a wheel and pinch never lose the room',
      (WidgetTester t) async {
    await pumpLab(t, const Size(360, 640));
    final Finder scene = find.byKey(const ValueKey<String>('lab:scene'));
    await t.drag(scene, const Offset(-3000, -3000));
    await t.pump();
    await t.drag(scene, const Offset(5000, 4000));
    await t.pump();
    final RenderBox box = t.renderObject(scene) as RenderBox;
    expect(box.size.width, greaterThan(0));
    expect(t.takeException(), isNull);
    // Zoom buttons and "по центру" work without errors.
    for (int i = 0; i < 8; i++) {
      await t.tap(find.byKey(const ValueKey<String>('lab:zoom:in')));
    }
    await t.tap(find.byKey(const ValueKey<String>('lab:center')));
    await t.pump();
    expect(t.takeException(), isNull);
  });
}
