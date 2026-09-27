import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/fake_world.dart';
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

  // Ловит: на маленьком телефоне с крупным шрифтом HUD, карточки или кнопки
  // вылезают за экран (ТЗ 2.5.3.1: всё без прокрутки на 360 dp).
  for (final double scale in <double>[1, 1.3]) {
    testWidgets('помещается на 360×640 при шрифте $scale',
        (WidgetTester tester) async {
      final FakeWorld world = _livingWorld();
      await tester.runAsync(() async {
        await pumpWorldScreen(tester, const RoomScreen(),
            world: world, textScale: scale);
      });
      await _settle(tester);
      expect(tester.takeException(), isNull);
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
        'room:nav:piggy',
      ]) {
        final Rect r = tester.getRect(find.byKey(ValueKey<String>(key)));
        expect(r.bottom, lessThanOrEqualTo(640), reason: key);
        expect(r.right, lessThanOrEqualTo(360), reason: key);
      }
      expect(find.byType(Scrollable), findsNothing);
    });
  }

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
