import 'dart:io';

import 'package:finlit/data/onboarding_store.dart';
import 'package:finlit/data/storage.dart';
import 'package:finlit/data/world_save.dart';
import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/features/world/onboarding/world_onboarding_screen.dart';
import 'package:finlit/features/world/pic_text.dart';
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
Future<WorldState> _walk(WidgetTester tester, WorldKind kind,
    {double textScale = 1, Size size = portrait}) async {
  final WorldState ws = await pumpWorldScreen(
      tester, const WorldOnboardingScreen(),
      world: kind.make(), textScale: textScale, size: size);
  await _tapNext(tester); // 1 → 2
  await _tapNext(tester); // 2 → 3
  expect(tester.widget<FilledButton>(_next).onPressed, isNull,
      reason: 'без ника дальше нельзя');
  await tester.enterText(
      find.byKey(const ValueKey<String>('onboarding-nick')), 'Звёздочка');
  await tester.pump();
  await _tapNext(tester); // 3 → 4
  final Finder girl = find.byKey(const ValueKey<String>('gender:girl'));
  await tester.ensureVisible(girl);
  await tester.tap(girl);
  await tester.pump();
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
  forEachWorld((WorldKind kind) {
    testWidgets(
        'шесть шагов: неделя 1 идёт, план 400 в НУЖНО, профиль сохранён',
        (WidgetTester tester) async {
      final WorldState ws = await _walk(tester, kind);

      expect(ws.phase, WeekPhase.living);
      expect(ws.snapshot.weekNo, 1);
      expect(ws.snapshot.need, 400);
      expect(ws.snapshot.want, 0);
      expect(ws.snapshot.unallocated, 0);
      expect(ws.snapshot.activeGoalId, 'pet_fish');
      final OnboardingProgress p = ws.world.onboarding;
      expect(p.nickname, 'Звёздочка');
      expect(p.finniName, 'Бублик');
      expect(p.finniSpecies, 'finni-a2');
      expect(p.finniLook, 3);
      expect(p.finniGender, FinniGender.girl);
      expect(p.done, isTrue);
      expect(find.byType(WorldOnboardingScreen), findsNothing,
          reason: 'в конце — переход в комнату');
    });

    testWidgets('назад с шага 5 и снова вперёд не начисляет карманные дважды',
        (WidgetTester tester) async {
      final WorldState ws = await pumpWorldScreen(
          tester, const WorldOnboardingScreen(),
          world: kind.make());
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
              await _walk(tester, kind, textScale: scale, size: o.value);
          expect(ws.phase, WeekPhase.living);
          expect(ws.world.onboarding.finniLook, 3);
          expect(ws.world.onboarding.finniGender, FinniGender.girl);
          expect(tester.takeException(), isNull);
        });
      }
    }

    // Ловит: после перезапуска онбординг начинается с нуля и ник потерян —
    // экран должен продолжить с сохранённого шага (A14).
    testWidgets('сохранённый шаг 3: экран продолжает с облика, ник на месте',
        (WidgetTester tester) async {
      final World world = kind.make(
        onboarding: const OnboardingProgress(
            step: OnboardingProgress.stepFinni, nickname: 'Звёздочка'),
      );
      await pumpWorldScreen(tester, const WorldOnboardingScreen(),
          world: world);
      await _settle(tester);
      expect(find.text('Шаг 4 из 6'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('gender:boy')), findsOneWidget);

      await tester.tap(find.byTooltip('Назад'));
      await _settle(tester);
      final TextField nick = tester.widget<TextField>(
          find.byKey(const ValueKey<String>('onboarding-nick')));
      expect(nick.controller!.text, 'Звёздочка');
    });

    // Ловит: шаги не доходят до хранилища — после перезапуска всё заново.
    testWidgets('ник, облик и имя уходят в хук сохранения',
        (WidgetTester tester) async {
      final List<Map<String, Object?>> saved = <Map<String, Object?>>[];
      final World world = kind.make(
          saveOnboarding: (Map<String, Object?> json) async => saved.add(json));
      await pumpWorldScreen(tester, const WorldOnboardingScreen(),
          world: world);
      await _tapNext(tester);
      await _tapNext(tester);
      await tester.enterText(
          find.byKey(const ValueKey<String>('onboarding-nick')), 'Кот');
      await tester.pump();
      await _tapNext(tester);
      expect(saved.last['nickname'], 'Кот');
      expect(saved.last['step'], OnboardingProgress.stepFinni);

      await tester.tap(find.byKey(const ValueKey<String>('gender:boy')));
      await tester.pump();
      expect(saved.last['finniGender'], 'boy');

      await tester.enterText(
          find.byKey(const ValueKey<String>('onboarding-finni-name')),
          'Бублик');
      await _tapNext(tester);
      expect(saved.last['finniName'], 'Бублик');
      expect(saved.last['step'], OnboardingProgress.stepMoney);
    });

    // Ловит: цели шага 6 без цены или из списка экранов, а не из каталога мира.
    testWidgets('цели шага 6 — из каталога мира, цена видна до выбора',
        (WidgetTester tester) async {
      final World world = kind.make();
      ok(world.startWeek());
      ok(world.plan(needs: 400, wants: 0, goal: 0));
      await pumpWorldScreen(tester, const WorldOnboardingScreen(),
          world: world);
      await _settle(tester);
      expect(find.text('Шаг 6 из 6'), findsOneWidget);
      final WorldCatalogItem fish = world.catalogItem('pet_fish')!;
      expect(
          find.byWidgetPredicate((Widget w) =>
              w is PicText && w.text == '${fish.title} · ${fish.price} 💰'),
          findsOneWidget);
    });

    // Ловит: в альбомной шаг снова стал узким портретным столбцом — Финни
    // и управление шага должны стоять рядом, «Дальше» — в правой панели.
    testWidgets('альбомная: Финни слева, шаг и «Дальше» справа',
        (WidgetTester tester) async {
      await tester.runAsync(() async {
        await pumpWorldScreen(tester, const WorldOnboardingScreen(),
            world: kind.make(), size: landscape);
        for (int i = 0; i < 10; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 30));
          await tester.pump();
        }
      });
      await _settle(tester);
      final Rect stage = tester
          .getRect(find.byKey(const ValueKey<String>('onboarding:stage')));
      final Rect next = tester.getRect(_next);
      expect(stage.right, lessThanOrEqualTo(next.left));
      expect(stage.height, greaterThan(landscape.height * 0.6));
      expect(next.bottom, lessThanOrEqualTo(landscape.height));
      expect(next.height, greaterThanOrEqualTo(48));
      expect(find.byKey(const ValueKey<String>('onboarding:help')),
          findsOneWidget);
      expect(find.byType(AppBar), findsNothing, reason: 'шапка — одна строка');
    });
  });

  // Ловит: сброс оставляет сохранённый онбординг — после перезапуска
  // ребёнок попадает в середину старого профиля. Проводка — ровно как в
  // main.dart: openSavedWorld → WorldState.persistent.
  test('сброс через SavedWorld: свежий мир, сохранённое стёрто', () async {
    final MemoryStorage storage = MemoryStorage();
    await storage.write(onboardingStorageKey,
        const OnboardingProgress(step: 3, nickname: 'Кот').toJson());
    final SavedWorld saved = await openSavedWorld(
        read: (String p) => File(p).readAsString(), storage: storage);
    final WorldState ws = WorldState.persistent(saved.world,
        freshWorld: saved.freshWorld, onReset: saved.forget);
    expect(ws.onboarding.nickname, 'Кот');
    await ws.reset();
    expect(ws.onboarding.nickname, isEmpty);
    expect(ws.world, same(saved.world), reason: 'сохраняется новый мир');
    expect(await storage.read(onboardingStorageKey), isNull);

    // Ловит: стирание шло без ожидания и съедало выбор, сделанный сразу
    // после сброса (демо-панель ставит ник «Тест» следом за сбросом).
    await ws.setNickname('Тест');
    await saved.flush();
    expect((await loadOnboarding(storage)).nickname, 'Тест');
  });

  // Ревью 28.09: знакомство рисует ту же комнату без обработчиков — дверь,
  // холодильник и кровать были кнопками TalkBack, которые ничего не делают.
  forEachWorld((WorldKind kind) {
    testWidgets(
        'знакомство: предметы комнаты — картинки, не пустые кнопки · ${kind.name}',
        (WidgetTester tester) async {
      final SemanticsHandle sem = tester.ensureSemantics();
      await tester.runAsync(() async {
        await pumpWorldScreen(tester, const WorldOnboardingScreen(),
            world: kind.make(), size: const Size(800, 360));
        for (int i = 0; i < 10; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 30));
          await tester.pump();
        }
      });
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('room:fridge')), findsOneWidget,
          reason: 'комната с предметами нарисована — иначе проверка пустая');
      expect(
          find.bySemanticsLabel(
              RegExp(r'^(Холодильник|Дверь — в город|Кровать — лечь спать)')),
          findsNothing);
      sem.dispose();
    });
  });
}
