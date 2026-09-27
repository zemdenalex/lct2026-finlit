import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/fake_world.dart';
import 'package:finlit/features/world/home/room_scene.dart';
import 'package:finlit/features/world/home/room_screen.dart';
import 'package:finlit/features/world/home/world_hud.dart';
import 'package:finlit/features/world/review/week_review_screen.dart';
import 'package:finlit/features/world/world_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';

/// Мир посреди недели: карманные получены, план составлен, есть питомец.
FakeWorld _livingWorld() {
  final FakeWorld w = FakeWorld();
  w.startWeek();
  w.plan(needs: 250, wants: 100, goal: 50);
  return w;
}

/// Дать арту из бандла догрузиться: rootBundle в тестах асинхронный.
Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (int i = 0; i < 10; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await tester.pump();
    }
  });
  await tester.pump();
}

String _textIn(WidgetTester tester, String key) => tester
    .widgetList<Text>(find.descendant(
        of: find.byKey(ValueKey<String>(key)), matching: find.byType(Text)))
    .map((Text t) => t.data)
    .join(' ');

/// Спрайты анимируются бесконечно — pumpAndSettle не дождётся покоя.
Future<void> _step(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  // Ловит: HUD показывает не тот снимок (кешированный, не перерисован после
  // действия) — ребёнок видит старые монеты и ⚡.
  testWidgets('HUD совпадает со снимком после действия',
      (WidgetTester tester) async {
    final FakeWorld world = _livingWorld();
    final WorldState state = WorldState(world);
    await tester.runAsync(() async {
      await pumpWorldScreen(tester, const RoomScreen(), state: state);
    });
    await _settle(tester);

    void expectHud() {
      final ResourceSnapshot s = state.snapshot;
      expect(_textIn(tester, 'hud:coins'), contains('${s.available}'));
      expect(_textIn(tester, 'hud:saved'), contains('${s.saved}'));
      expect(_textIn(tester, 'hud:energy'),
          contains(WorldHud.energyText(s.energy)));
      expect(_textIn(tester, 'hud:happiness'), contains('${s.happiness}'));
    }

    expectHud();
    final int before = state.snapshot.available;
    state.act((World w) => w.completeJob('gardener', score: 1));
    await tester.pump();
    expect(state.snapshot.available, greaterThan(before));
    expectHud();
  });

  // Ловит: на маленьком телефоне с крупным шрифтом HUD, Финни, карточки или
  // кнопки вылезают за экран (ТЗ 2.5.3.1: всё без прокрутки на 360 dp) —
  // в альбомной (основной) и в портрете.
  for (final MapEntry<String, Size> o in bothOrientations.entries) {
    for (final double scale in <double>[1, 1.3]) {
      testWidgets('помещается без прокрутки · ${o.key} · шрифт $scale',
          (WidgetTester tester) async {
        final FakeWorld world = _livingWorld();
        await tester.runAsync(() async {
          await pumpWorldScreen(tester, const RoomScreen(),
              world: world, size: o.value, textScale: scale);
        });
        await _settle(tester);
        expect(tester.takeException(), isNull);
        final Rect view = Offset.zero & o.value;
        for (final String key in <String>[
          'hud:coins',
          'hud:saved',
          'hud:energy',
          'hud:happiness',
          'room:finni',
          'room:goal',
          'room:now',
          'room:city',
          'room:main',
          'room:nav:plan',
          'room:nav:jobs',
          'room:nav:shop',
          'room:nav:piggy',
        ]) {
          final Rect r = tester.getRect(find.byKey(ValueKey<String>(key)));
          expect(
              view.contains(r.topLeft) &&
                  view.contains(r.bottomRight - const Offset(0.01, 0.01)),
              isTrue,
              reason: '$key $r вне $view');
        }
        // Кнопки — не меньше 48 dp.
        for (final String key in <String>['room:city', 'room:main']) {
          expect(tester.getSize(find.byKey(ValueKey<String>(key))).height,
              greaterThanOrEqualTo(48),
              reason: key);
        }
        expect(find.byType(Scrollable), findsNothing);
      });
    }
  }

  // Ловит: в альбомной комната осталась полоской в масштабе ×1 — сцене
  // не хватило высоты под HUD и панелью.
  testWidgets('альбомная: комната слева, карточки справа, масштаб ×2',
      (WidgetTester tester) async {
    await tester.runAsync(() async {
      await pumpWorldScreen(tester, const RoomScreen(),
          world: _livingWorld(), size: landscape);
    });
    await _settle(tester);
    final Rect scene = tester.getRect(find.byType(RoomScene));
    final Rect now =
        tester.getRect(find.byKey(const ValueKey<String>('room:now')));
    expect(scene.right, lessThanOrEqualTo(now.left));
    // Фон 272×168 при ×2 — 336 в высоту: сцена показывает ≥ ¾ этого.
    expect(scene.height, greaterThanOrEqualTo(168 * 2 * 0.75));
    // Финни целиком в кадре комнаты, а не срезан потолком или краем.
    final Rect finni =
        tester.getRect(find.byKey(const ValueKey<String>('room:finni')));
    expect(scene.inflate(0.5).contains(finni.topLeft), isTrue);
    expect(scene.inflate(0.5).contains(finni.bottomRight), isTrue);
  });

  // Ловит: «Спать» не закрывает неделю или не ведёт к итогам.
  testWidgets('«Спать» заканчивает неделю и открывает итоги',
      (WidgetTester tester) async {
    final FakeWorld world = _livingWorld();
    await tester.runAsync(() async {
      await pumpWorldScreen(tester, const RoomScreen(), world: world);
    });
    await _settle(tester);

    await tester.tap(find.byKey(const ValueKey<String>('room:main')));
    await _step(tester);
    await tester.tap(find.byKey(const ValueKey<String>('sleep:confirm')));
    await _step(tester);
    expect(world.phase, WeekPhase.review);
    expect(find.textContaining('Финни'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey<String>('sleep:next')));
    await _step(tester);
    expect(find.byType(RoomScreen), findsNothing);
    expect(find.byType(WeekReviewScreen), findsOneWidget);
  });
}
