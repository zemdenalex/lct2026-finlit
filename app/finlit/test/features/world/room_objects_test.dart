import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/fake_world.dart';
import 'package:finlit/domain/world/world_config.dart';
import 'package:finlit/features/world/city/city_screen.dart';
import 'package:finlit/features/world/home/room_scene.dart';
import 'package:finlit/features/world/home/room_screen.dart';
import 'package:finlit/features/world/piggy/piggy_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';

/// Мир посреди недели на стадии [stage]: неделя идёт, «Спать» доступно.
World _livingAt(WorldStage stage) {
  final World w = FakeWorld(
      config: WorldConfig(stageMinPoints: <int>[
    for (final WorldStage s in WorldStage.values)
      s.index <= stage.index ? 0 : 1000,
  ]));
  ok(w.startWeek());
  ok(w.plan(needs: w.snapshot.unallocated, wants: 0, goal: 0));
  expect(w.snapshot.stage, stage, reason: 'настройка теста');
  expect(w.phase, WeekPhase.living, reason: 'настройка теста');
  return w;
}

const Map<String, Size> _sizes = <String, Size>{
  ...bothOrientations,
  'альбомная 800×360': Size(800, 360),
  'портрет 360×800': Size(360, 800),
};

/// Зоны предметов комнаты (фидбек дизайнера 28.09, п. 4).
const List<String> _zones = <String>['room:bed', 'room:piggy', 'room:door'];

Future<void> _pumpRoom(WidgetTester tester, World w, Size size) async {
  // Новое дерево, а не обновление прежнего: иначе Navigator с открытым
  // диалогом или экраном переживает перезапуск.
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(() async {
    await pumpWorldScreen(tester, const RoomScreen(), world: w, size: size);
    for (int i = 0; i < 10; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await tester.pump();
    }
  });
  await tester.pump();
}

/// Спрайты анимируются бесконечно — pumpAndSettle не дождётся покоя.
Future<void> _step(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

List<HitTestEntry> _hits(WidgetTester tester, Offset p) {
  final HitTestResult r = HitTestResult();
  tester.binding.hitTestInView(r, p, tester.view.viewId);
  return r.path.toList();
}

bool _reaches(WidgetTester tester, Offset p, String key) {
  final RenderObject target =
      tester.renderObject(find.byKey(ValueKey<String>(key)));
  return _hits(tester, p).any((HitTestEntry e) => identical(e.target, target));
}

/// Точка на экране, где палец попадает в [key]: внутри сцены и не под
/// Финни или питомцем. Нет такой — null.
Offset? _tapPoint(WidgetTester tester, String key, Rect scene) {
  final Rect r =
      tester.getRect(find.byKey(ValueKey<String>(key))).intersect(scene);
  if (r.width <= 0 || r.height <= 0) return null;
  const List<double> f = <double>[0.5, 0.3, 0.7, 0.15, 0.85];
  for (final double fy in f) {
    for (final double fx in f) {
      final Offset p = Offset(r.left + r.width * fx, r.top + r.height * fy);
      if (_reaches(tester, p, key)) return p;
    }
  }
  return null;
}

void main() {
  for (final WorldStage stage in WorldStage.values) {
    for (final MapEntry<String, Size> o in _sizes.entries) {
      // Ловит: кровать, копилка и дверь в комнате — просто картинка
      // (дизайнер 28.09 искала их пальцем), зона не на своём предмете или
      // накрыта Финни, питомцем или краем сцены.
      testWidgets(
          '${stage.name} · ${o.key}: кровать → «Лечь спать?», '
          'копилка → S9, дверь → город', (WidgetTester tester) async {
        Future<Offset> pointFor(String key) async {
          await _pumpRoom(tester, _livingAt(stage), o.value);
          final Rect scene = tester.getRect(find.byType(RoomScene));
          final Offset? p = _tapPoint(tester, key, scene);
          expect(p, isNotNull, reason: '$key: не попасть пальцем');
          return p!;
        }

        await tester.tapAt(await pointFor('room:bed'));
        await _step(tester);
        expect(find.text('Лечь спать?'), findsOneWidget);

        await tester.tapAt(await pointFor('room:piggy'));
        await _step(tester);
        expect(find.byType(PiggyScreen), findsOneWidget);

        await tester.tapAt(await pointFor('room:door'));
        await _step(tester);
        expect(find.byType(CityScreen), findsOneWidget);
      });

      // Ловит: зона предмета перехватила касание Финни или HUD, стала
      // меньше пальца (48 dp) или вылезла из сцены на панель и кнопки.
      testWidgets(
          '${stage.name} · ${o.key}: зоны не накрывают Финни и HUD, '
          'не меньше 48 dp', (WidgetTester tester) async {
        await _pumpRoom(tester, _livingAt(stage), o.value);
        final Rect scene = tester.getRect(find.byType(RoomScene));
        final List<RenderObject> zones = <RenderObject>[
          for (final String k in _zones)
            tester.renderObject(find.byKey(ValueKey<String>(k))),
        ];
        bool anyZone(Offset p) => _hits(tester, p).any((HitTestEntry e) =>
            zones.any((RenderObject z) => identical(e.target, z)));

        final Offset finni =
            tester.getCenter(find.byKey(const ValueKey<String>('room:finni')));
        expect(_reaches(tester, finni, 'room:finni'), isTrue);
        expect(anyZone(finni), isFalse, reason: 'зона под центром Финни');
        for (final String hud in <String>[
          'hud:coins',
          'hud:saved',
          'hud:energy',
          'hud:happiness',
          'room:goal',
          'room:now',
          'room:city',
          'room:main',
          'room:help',
        ]) {
          final Offset c = tester.getCenter(find.byKey(ValueKey<String>(hud)));
          expect(anyZone(c), isFalse, reason: 'зона над $hud');
        }
        for (final String k in _zones) {
          final Rect r = tester.getRect(find.byKey(ValueKey<String>(k)));
          expect(r.width, greaterThanOrEqualTo(48), reason: '$k $r');
          expect(r.height, greaterThanOrEqualTo(48), reason: '$k $r');
          // Видимая часть — тоже с палец: зона, выросшая до 48 dp полоской
          // у края сцены над срезанным предметом, не считается.
          final Rect seen = r.intersect(scene);
          expect(seen.width, greaterThanOrEqualTo(48),
              reason: '$k виден $seen');
          expect(seen.height, greaterThanOrEqualTo(48),
              reason: '$k виден $seen');
        }
      });
    }
  }

  // Ловит: TalkBack видит кровать, дверь и копилку надписью без действия
  // «нажать» (`Semantics(excludeSemantics: true)` без `onTap`).
  for (final WorldStage stage in WorldStage.values) {
    testWidgets('${stage.name}: предметы — кнопки TalkBack с действием',
        (WidgetTester tester) async {
      final SemanticsHandle h = tester.ensureSemantics();
      for (final (String label, Type screen) in <(String, Type)>[
        ('Дверь — в город', CityScreen),
        ('Копилка', PiggyScreen),
      ]) {
        await _pumpRoom(tester, _livingAt(stage), landscape);
        // «Копилка» есть и в нижней панели — берём ту, что в комнате.
        final Finder f = find.descendant(
            of: find.byType(RoomScene), matching: find.bySemanticsLabel(label));
        expect(f, findsOneWidget, reason: label);
        final SemanticsNode n = tester.getSemantics(f);
        expect(n.getSemanticsData().hasAction(SemanticsAction.tap), isTrue,
            reason: label);
        n.owner!.performAction(n.id, SemanticsAction.tap);
        await _step(tester);
        expect(find.byType(screen), findsOneWidget, reason: label);
      }
      await _pumpRoom(tester, _livingAt(stage), landscape);
      final SemanticsNode bed =
          tester.getSemantics(find.bySemanticsLabel('Кровать — лечь спать'));
      bed.owner!.performAction(bed.id, SemanticsAction.tap);
      await _step(tester);
      expect(find.text('Лечь спать?'), findsOneWidget);
      h.dispose();
    });
  }
}
