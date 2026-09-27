import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/features/world/onboarding/world_onboarding_screen.dart';
import 'package:finlit/features/world/world_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';

final Finder _next = find.byKey(const ValueKey<String>('onboarding-next'));

Future<void> _tapNext(WidgetTester tester) async {
  await tester.ensureVisible(_next);
  await tester.tap(_next);
  await _settle(tester);
}

/// Финни дышит (idle) без конца, поэтому не pumpAndSettle, а время
/// перехода шага с запасом.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// Проходит все шесть шагов; возвращает состояние мира.
Future<WorldState> _walk(WidgetTester tester,
    {double textScale = 1, Size size = portrait}) async {
  final WorldState ws = await pumpWorldScreen(
      tester, const WorldOnboardingScreen(),
      textScale: textScale, size: size);
  await _tapNext(tester); // 1 → 2
  await _tapNext(tester); // 2 → 3
  expect(tester.widget<FilledButton>(_next).onPressed, isNull,
      reason: 'без ника дальше нельзя');
  await tester.enterText(
      find.byKey(const ValueKey<String>('onboarding-nick')), 'Звёздочка');
  await tester.pump();
  await _tapNext(tester); // 3 → 4
  final Finder look = find.byKey(const ValueKey<String>('look:finni-a2:3'));
  await tester.ensureVisible(look);
  await tester.tap(look);
  await tester.pump();
  await tester.enterText(
      find.byKey(const ValueKey<String>('onboarding-finni-name')), 'Бублик');
  await tester.pump();
  await _tapNext(tester); // 4 → 5: неделя 1 началась
  expect(ws.phase, WeekPhase.planning);
  await _tapNext(tester); // 5 → 6: план 400/0/0
  expect(ws.phase, WeekPhase.living);
  expect(tester.widget<FilledButton>(_next).onPressed, isNull,
      reason: 'цель по умолчанию не выбирается');
  final Finder goal = find.byKey(const ValueKey<String>('goal:pet_fish'));
  await tester.ensureVisible(goal);
  await tester.tap(goal);
  await _settle(tester);
  await _tapNext(tester); // 6 → комната
  return ws;
}

/// Ловит: онбординг не доводит мир до недели 1 с планом, теряет выбор
/// ребёнка или не помещается на маленьком экране с крупным шрифтом.
void main() {
  testWidgets('шесть шагов: неделя 1 идёт, план 400 в НУЖНО, профиль сохранён',
      (WidgetTester tester) async {
    final WorldState ws = await _walk(tester);

    expect(ws.phase, WeekPhase.living);
    expect(ws.snapshot.weekNo, 1);
    expect(ws.snapshot.need, 400);
    expect(ws.snapshot.want, 0);
    expect(ws.snapshot.unallocated, 0);
    expect(ws.snapshot.activeGoalId, 'pet_fish');
    expect(ws.profile.childNick, 'Звёздочка');
    expect(ws.profile.finniName, 'Бублик');
    expect(ws.profile.species, 'finni-a2');
    expect(ws.profile.look, 3);
    expect(find.byType(WorldOnboardingScreen), findsNothing,
        reason: 'в конце — переход в комнату');
  });

  testWidgets('назад с шага 5 и снова вперёд не начисляет карманные дважды',
      (WidgetTester tester) async {
    final WorldState ws =
        await pumpWorldScreen(tester, const WorldOnboardingScreen());
    await _tapNext(tester);
    await _tapNext(tester);
    await tester.enterText(
        find.byKey(const ValueKey<String>('onboarding-nick')), 'Кот');
    await tester.pump();
    await _tapNext(tester);
    await _tapNext(tester); // шаг 5
    await tester.tap(find.byTooltip('Назад'));
    await _settle(tester);
    await _tapNext(tester); // снова шаг 5
    expect(ws.snapshot.weekNo, 1);
    expect(ws.snapshot.unallocated, 400);
  });

  // Переполнение Flex бросает исключение, и тест упадёт на нём.
  for (final MapEntry<String, Size> o in bothOrientations.entries) {
    for (final double scale in <double>[1, 1.3]) {
      testWidgets('все шаги проходятся · ${o.key} · шрифт $scale',
          (WidgetTester tester) async {
        final WorldState ws =
            await _walk(tester, textScale: scale, size: o.value);
        expect(ws.phase, WeekPhase.living);
        expect(ws.profile.look, 3);
        expect(tester.takeException(), isNull);
      });
    }
  }

  // Ловит: в альбомной шаг снова стал узким портретным столбцом — Финни
  // и управление шага должны стоять рядом, «Дальше» — в правой панели.
  testWidgets('альбомная: Финни слева, шаг и «Дальше» справа',
      (WidgetTester tester) async {
    await tester.runAsync(() async {
      await pumpWorldScreen(tester, const WorldOnboardingScreen(),
          size: landscape);
      for (int i = 0; i < 10; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        await tester.pump();
      }
    });
    await _settle(tester);
    final Rect stage =
        tester.getRect(find.byKey(const ValueKey<String>('onboarding:stage')));
    final Rect next = tester.getRect(_next);
    expect(stage.right, lessThanOrEqualTo(next.left));
    expect(stage.height, greaterThan(landscape.height * 0.6));
    expect(next.bottom, lessThanOrEqualTo(landscape.height));
    expect(next.height, greaterThanOrEqualTo(48));
    expect(find.byTooltip('Подсказка'), findsOneWidget);
    expect(find.byType(AppBar), findsNothing, reason: 'шапка — одна строка');
  });
}
