import 'dart:math';

import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/fake_world.dart';
import 'package:finlit/features/world/adult/world_adult_screen.dart';
import 'package:finlit/features/world/demo/world_autopilot.dart';
import 'package:finlit/features/world/demo/world_checklist.dart';
import 'package:finlit/features/world/demo/world_demo_screen.dart';
import 'package:finlit/features/world/onboarding/world_onboarding_screen.dart';
import 'package:finlit/features/world/world_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';

/// Спрайты анимируются бесконечно — pumpAndSettle не дождётся покоя.
Future<void> _step(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _tap(WidgetTester tester, String key) async {
  final Finder f = find.byKey(ValueKey<String>(key));
  if (f.evaluate().isEmpty) {
    // Сначала к началу списка, потом вниз до кнопки.
    final Finder list = find.byType(Scrollable).last;
    await tester.fling(list, const Offset(0, 5000), 5000);
    await _step(tester);
    await tester.scrollUntilVisible(f, 200, scrollable: list);
  }
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _step(tester);
}

/// Прокрутить весь список до конца: переполнение строки на любом месте
/// экрана бросает исключение, и тест его ловит.
Future<void> _scrollThrough(WidgetTester tester, String listKey) async {
  final Finder list = find.byKey(ValueKey<String>(listKey));
  for (int i = 0; i < 60; i++) {
    await tester.drag(list, const Offset(0, -300));
    await tester.pump();
  }
  expect(tester.takeException(), isNull);
}

Future<void> _unlockAdult(WidgetTester tester) async {
  final String q =
      tester.widget<Text>(find.byKey(WorldAdultScreen.questionKey)).data!;
  final List<int> n = q.split(' × ').map(int.parse).toList();
  await tester.enterText(
      find.byKey(WorldAdultScreen.answerKey), '${n[0] * n[1]}');
  await _tap(tester, 'adult:enter');
}

void main() {
  setUp(WorldDemoSession.clear);

  // Ловит: автопилот зовёт действия не в той фазе, уводит баланс в минус
  // или молча встаёт — демо «5 недель подряд» (ТЗ 2.5.13.2) не проходится.
  test('автопилот: 5 недель на фейке, баланс не в минусе, стадия растёт', () {
    final FakeWorld w = FakeWorld();
    final AutopilotReport r = const WorldAutopilot().run(w, 5);

    expect(r.stoppedBecause, isNull);
    expect(r.weeks, hasLength(5));
    expect(w.snapshot.weekNo, greaterThanOrEqualTo(5));
    expect(r.balanceNeverNegative, isTrue);
    for (final AutopilotWeek wk in r.weeks) {
      expect(wk.minAvailable, greaterThanOrEqualTo(0));
      expect(wk.minGoal, greaterThanOrEqualTo(0));
      expect(wk.lines, isNotEmpty);
    }
    // Фейк: +3 очка в неделю (без нехватки, своими, отложено ≥ 10 %),
    // пороги 4 / 9 — Москва на 3-й неделе, 15 очков к 5-й.
    expect(r.weeks[2].stage, WorldStage.moscow);
    expect(r.stage, WorldStage.moscow);
    expect(r.growthPoints, 15);
    expect(r.growthPoints, w.snapshot.growthPoints);

    // Второй прогон продолжает с того же места.
    const WorldAutopilot().run(w, 1);
    expect(w.snapshot.weekNo, 6);
  });

  // Ловит: сброс в демо не возвращает мир к первому запуску.
  testWidgets('демо: 5 недель, затем сброс с подтверждением → неделя 0',
      (WidgetTester tester) async {
    final WorldState ws =
        await pumpWorldScreen(tester, const WorldDemoScreen());
    await _tap(tester, 'demo:auto5');
    expect(ws.snapshot.weekNo, 5);
    expect(find.byKey(const ValueKey<String>('demo:report')), findsOneWidget);

    await _tap(tester, 'demo:reset');
    await tester.tap(find.byKey(const ValueKey<String>('demo:confirm:no')));
    await _step(tester);
    expect(ws.snapshot.weekNo, 5, reason: 'отмена ничего не сбрасывает');

    await _tap(tester, 'demo:reset');
    await tester.tap(find.byKey(const ValueKey<String>('demo:confirm:yes')));
    await _step(tester);
    expect(ws.phase, WeekPhase.onboarding);
    expect(ws.snapshot.weekNo, 0);
    expect(ws.snapshot.growthPoints, 0);
    expect(WorldDemoSession.resetDone, isTrue);
  });

  // Ловит: взрослый (или ребёнок) сбрасывает игру одним тапом.
  testWidgets('взрослым: сброс только после подтверждения → онбординг',
      (WidgetTester tester) async {
    final FakeWorld w = FakeWorld();
    const WorldAutopilot().run(w, 2);
    final WorldState ws = await pumpWorldScreen(
        tester, WorldAdultScreen(random: Random(1)),
        world: w);
    expect(find.byKey(const ValueKey<String>('adult:reset')), findsNothing,
        reason: 'до барьера управления не видно');
    await _unlockAdult(tester);
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey<String>('adult:weeks'),
                skipOffstage: false))
            .data,
        'Игровых недель: 2');

    await _tap(tester, 'adult:reset');
    expect(ws.snapshot.weekNo, 2, reason: 'один тап не сбрасывает');
    await tester.tap(find.byKey(const ValueKey<String>('adult:confirm:no')));
    await _step(tester);
    expect(ws.snapshot.weekNo, 2);

    await _tap(tester, 'adult:reset');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey<String>('adult:confirm:yes')));
      for (int i = 0; i < 10; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        await tester.pump();
      }
    });
    await _step(tester);
    expect(ws.phase, WeekPhase.onboarding);
    expect(ws.snapshot.weekNo, 0);
    expect(find.byType(WorldOnboardingScreen), findsOneWidget);
  });

  // Ловит: неверный ответ на барьере открывает раздел.
  testWidgets('взрослым: неверный ответ не открывает раздел',
      (WidgetTester tester) async {
    await pumpWorldScreen(tester, WorldAdultScreen(random: Random(2)));
    await tester.enterText(find.byKey(WorldAdultScreen.answerKey), '1');
    await _tap(tester, 'adult:enter');
    expect(find.byKey(const ValueKey<String>('adult:reset')), findsNothing);
    expect(WorldDemoSession.adultOpened, isFalse);
  });

  /// Прокрутить список [listKey] до [key] и нажать — для альбомной, где
  /// на экране две прокрутки рядом.
  Future<void> tapIn(WidgetTester tester, String listKey, String key) async {
    final Finder f = find.byKey(ValueKey<String>(key));
    final Finder list = find.descendant(
        of: find.byKey(ValueKey<String>(listKey)),
        matching: find.byType(Scrollable));
    // Сначала к началу списка, потом вниз до кнопки.
    await tester.fling(list.first, const Offset(0, 5000), 5000);
    await _step(tester);
    await tester.scrollUntilVisible(f, 120, scrollable: list.first);
    await tester.pump();
    await tester.tap(f);
    await _step(tester);
  }

  // Ловит: в альбомной (основной) барьер не влезает в 640 × 360 при шрифте
  // 1,3 или требует системную клавиатуру; сброс срабатывает без
  // подтверждения.
  testWidgets('взрослым, альбомная 640×360, шрифт 1,3: барьер цифрами, сброс',
      (WidgetTester tester) async {
    final FakeWorld w = FakeWorld();
    const WorldAutopilot().run(w, 2);
    final WorldState ws = await pumpWorldScreen(
        tester, WorldAdultScreen(random: Random(4)),
        world: w, size: landscape, textScale: 1.3);
    expect(tester.takeException(), isNull);
    // Пример, поле, все цифры и «Войти» — на экране без прокрутки.
    for (final Key k in <Key>[
      WorldAdultScreen.questionKey,
      WorldAdultScreen.answerKey,
      const ValueKey<String>('adult:enter'),
      const ValueKey<String>('adult:key:0'),
      const ValueKey<String>('adult:key:9'),
      const ValueKey<String>('adult:key:erase'),
    ]) {
      expect(find.byKey(k).hitTestable(), findsOneWidget, reason: '$k');
    }
    expect(
        tester
            .widget<TextField>(find.byKey(WorldAdultScreen.answerKey))
            .keyboardType,
        TextInputType.none,
        reason: 'системная клавиатура не должна закрывать пример');

    // Ответ — экранными цифрами, с ошибкой и «стереть».
    final String q =
        tester.widget<Text>(find.byKey(WorldAdultScreen.questionKey)).data!;
    final List<int> n = q.split(' × ').map(int.parse).toList();
    await tester.tap(find.byKey(const ValueKey<String>('adult:key:1')));
    await tester.tap(find.byKey(const ValueKey<String>('adult:key:erase')));
    for (final String d in '${n[0] * n[1]}'.split('')) {
      await tester.tap(find.byKey(ValueKey<String>('adult:key:$d')));
    }
    await tester.pump();
    expect(
        tester
            .widget<TextField>(find.byKey(WorldAdultScreen.answerKey))
            .controller!
            .text,
        '${n[0] * n[1]}');
    await tester.tap(find.byKey(const ValueKey<String>('adult:enter')));
    await _step(tester);
    expect(tester.takeException(), isNull);
    expect(WorldDemoSession.adultOpened, isTrue);

    // Две колонки: прогресс слева, «чему учит» справа.
    expect(find.byKey(const ValueKey<String>('adult:list')), findsOneWidget);
    expect(
        find.byKey(const ValueKey<String>('adult:list:more')), findsOneWidget);
    await _scrollThrough(tester, 'adult:list');
    await _scrollThrough(tester, 'adult:list:more');

    await tapIn(tester, 'adult:list', 'adult:reset');
    await tester.tap(find.byKey(const ValueKey<String>('adult:confirm:no')));
    await _step(tester);
    expect(ws.snapshot.weekNo, 2, reason: 'отмена ничего не сбрасывает');

    await tapIn(tester, 'adult:list', 'adult:reset');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey<String>('adult:confirm:yes')));
      for (int i = 0; i < 10; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        await tester.pump();
      }
    });
    await _step(tester);
    expect(ws.phase, WeekPhase.onboarding);
    expect(ws.snapshot.weekNo, 0);
    expect(find.byType(WorldOnboardingScreen), findsOneWidget);
  });

  // Ловит: в альбомной журнал автопилота и чек-лист не видны рядом с
  // кнопками, или панель переполняется при шрифте 1,3.
  testWidgets('проверка, альбомная 640×360, шрифт 1,3: автопилот и журнал',
      (WidgetTester tester) async {
    final WorldState ws = await pumpWorldScreen(tester, const WorldDemoScreen(),
        size: landscape, textScale: 1.3);
    expect(tester.takeException(), isNull);
    await tapIn(tester, 'demo:list', 'demo:auto5');
    expect(ws.snapshot.weekNo, 5);
    expect(tester.takeException(), isNull);
    // Итог и журнал — в правой колонке, рядом с кнопками.
    final Finder report = find.byKey(const ValueKey<String>('demo:report'));
    expect(report, findsOneWidget);
    expect(find.byKey(const ValueKey<String>('result:card')), findsOneWidget);
    expect(
        tester.getTopLeft(report).dx,
        greaterThan(tester
            .getCenter(find.byKey(const ValueKey<String>('demo:auto5')))
            .dx));
    await _scrollThrough(tester, 'demo:list');
    await _scrollThrough(tester, 'demo:log');

    await tapIn(tester, 'demo:list', 'demo:reset');
    await tester.tap(find.byKey(const ValueKey<String>('demo:confirm:yes')));
    await _step(tester);
    expect(ws.snapshot.weekNo, 0);
  });

  // Ловит: панель или раздел не помещаются на 360×640 при крупном шрифте.
  testWidgets('оба экрана помещаются на 360×640 при шрифте 1,3',
      (WidgetTester tester) async {
    final FakeWorld w = FakeWorld();
    await pumpWorldScreen(tester, const WorldDemoScreen(),
        world: w, textScale: 1.3);
    await _tap(tester, 'demo:auto1');
    await _scrollThrough(tester, 'demo:list');

    await pumpWorldScreen(tester, WorldAdultScreen(random: Random(3)),
        world: w, textScale: 1.3);
    expect(tester.takeException(), isNull);
    await _unlockAdult(tester);
    await _scrollThrough(tester, 'adult:list');
    // 2.5.12.2: без негативных оценок ребёнка.
    for (final String bad in <String>['ошиб', 'плохо', 'отста']) {
      expect(find.textContaining(bad), findsNothing);
    }
  });
}
