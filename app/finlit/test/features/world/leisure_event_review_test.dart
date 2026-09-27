import 'package:finlit/core/theme.dart';
import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/fake_world.dart';
import 'package:finlit/features/world/event/event_screen.dart';
import 'package:finlit/features/world/home/world_hud.dart';
import 'package:finlit/features/world/leisure/leisure_screen.dart';
import 'package:finlit/features/world/review/week_review_screen.dart';
import 'package:finlit/features/world/world_routes.dart';
import 'package:finlit/features/world/world_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/world_harness.dart';

/// Ловит (B8): досуг показывает не те числа, что вернул мир, или HUD не
/// обновился; отказ досуга что-то списал или молчит о причине; итоги недели
/// не доводят до новой недели, уводят баланс в минус или не влезают в
/// 360 × 640 при шрифте 1,3; выбор в событии не снимает маркер «!».
void main() {
  /// Неделя идёт: 400 карманных, 250 в НУЖНО, ХОЧУ пусто, 150 в заработке.
  FakeWorld livingWorld() {
    final FakeWorld w = FakeWorld();
    w.startWeek();
    w.plan(needs: 250, wants: 0, goal: 0);
    return w;
  }

  String textIn(WidgetTester tester, String key) => tester
      .widget<Text>(find
          .descendant(
              of: find.byKey(ValueKey<String>(key)),
              matching: find.byType(Text))
          .last)
      .data!;

  Future<void> tap(WidgetTester tester, String key) async {
    final Finder f = find.byKey(ValueKey<String>(key));
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await tester.pump();
  }

  group('S8 досуг', () {
    testWidgets('парк: ⚡ и 😊 меняются как говорит мир, HUD обновлён',
        (WidgetTester tester) async {
      final FakeWorld w = livingWorld();
      final ResourceSnapshot before = w.snapshot;
      await pumpWorldScreen(tester, const LeisureScreen(place: 'park'),
          world: w);

      await tap(tester, 'leisure:go:park');

      final ResourceSnapshot after = w.snapshot;
      expect(after.energy, lessThan(before.energy));
      expect(after.happiness, greaterThan(before.happiness));
      expect(after.available, before.available, reason: 'парк бесплатный');
      expect(
          find.byKey(const ValueKey<String>('leisure:result')), findsOneWidget);
      final String delta = tester
          .widget<Text>(find.byKey(const ValueKey<String>('leisure:delta')))
          .data!;
      expect(delta, contains('😊 +${after.happiness - before.happiness}'));
      expect(textIn(tester, 'hud:energy'), WorldHud.energyText(after.energy));
      expect(
          textIn(tester, 'hud:happiness'), startsWith('${after.happiness} '));
    });

    testWidgets('кино без денег: кнопка погашена, причина мира на карточке',
        (WidgetTester tester) async {
      final FakeWorld w = livingWorld();
      final ResourceSnapshot before = w.snapshot;
      await pumpWorldScreen(tester, const LeisureScreen(place: 'cinema'),
          world: w, textScale: 1.3);

      final BlockReason block = w.canDo(WorldAction.leisure, id: 'cinema')!;
      expect(block.text, contains('Не хватает'));
      final Finder go = find.byKey(const ValueKey<String>('leisure:go:cinema'));
      expect(tester.widget<FilledButton>(go).onPressed, isNull);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey<String>('leisure:block:cinema')),
              matching: find.text(block.text)),
          findsOneWidget);

      await tester.ensureVisible(go);
      await tester.tap(go, warnIfMissed: false);
      await tester.pump();

      final ResourceSnapshot after = w.snapshot;
      expect(after.available, before.available);
      expect(after.energy, before.energy);
      expect(after.happiness, before.happiness);
      expect(find.byKey(const ValueKey<String>('leisure:delta')), findsNothing);
    });

    // Ловит: цена ⚡ на карточке примерная или не та, что спишет мир, и не
    // обновляется, когда 😊 изменилось (каталог живой).
    testWidgets('⚡ и 😊 на карточке — из каталога мира, после действия заново',
        (WidgetTester tester) async {
      final FakeWorld w = livingWorld();
      await pumpWorldScreen(tester, const LeisureScreen(place: 'park'),
          world: w);
      expect(find.textContaining('≈'), findsNothing);

      void expectCard(String id) {
        final WorldCatalogItem i = w.catalogItem(id)!;
        expect(
            tester
                .widget<Text>(
                    find.byKey(ValueKey<String>('leisure:energy:$id')))
                .data,
            '⚡ ${WorldHud.energyText(-i.energy)}');
        expect(
            tester
                .widget<Text>(
                    find.byKey(ValueKey<String>('leisure:happiness:$id')))
                .data,
            '😊 +${i.happiness}');
      }

      expectCard('park');
      final double parkCost = -w.catalogItem('park')!.energy;
      final double before = w.snapshot.energy;
      await tap(tester, 'leisure:go:park');
      // Спишется ровно то, что было на карточке.
      expect(before - w.snapshot.energy, closeTo(parkCost, 1e-9));
      expectCard('park');
      expectCard('cafe');
    });

    // Ловит: в альбомной (основной) варианты не видны разом, итог прячется
    // под карточками или экран переполняется при шрифте 1,3.
    testWidgets('альбомная 640 × 360, шрифт 1,3: парк, итог сбоку',
        (WidgetTester tester) async {
      final FakeWorld w = livingWorld();
      final ResourceSnapshot before = w.snapshot;
      await pumpWorldScreen(tester, const LeisureScreen(place: 'park'),
          world: w, size: landscape, textScale: 1.3);
      expect(tester.takeException(), isNull);
      // Варианты — сеткой: вторая карточка справа от первой, в одном ряду.
      for (final String k in <String>['park', 'cafe', 'cinema']) {
        expect(find.byKey(ValueKey<String>('leisure:card:$k')), findsOneWidget);
      }
      final Rect park = tester
          .getRect(find.byKey(const ValueKey<String>('leisure:card:park')));
      final Rect cafe = tester
          .getRect(find.byKey(const ValueKey<String>('leisure:card:cafe')));
      expect(cafe.left, greaterThan(park.right));
      expect(cafe.top, park.top);

      await tap(tester, 'leisure:go:park');

      final ResourceSnapshot after = w.snapshot;
      expect(after.energy, lessThan(before.energy));
      expect(after.happiness, greaterThan(before.happiness));
      expect(tester.takeException(), isNull);
      final Finder result =
          find.byKey(const ValueKey<String>('leisure:result'));
      expect(result.hitTestable(), findsOneWidget);
      // Итог — справа от карточек, а не над ними.
      expect(
          tester.getTopLeft(result).dx,
          greaterThan(tester
              .getTopRight(
                  find.byKey(const ValueKey<String>('leisure:card:park')))
              .dx));
      expect(textIn(tester, 'hud:energy'), WorldHud.energyText(after.energy));
    });

    testWidgets('игра с питомцем — только если питомец есть',
        (WidgetTester tester) async {
      await pumpWorldScreen(tester, const LeisureScreen(place: 'park'),
          world: livingWorld());
      expect(find.byKey(const ValueKey<String>('leisure:card:pet_play')),
          findsNothing);
      expect(find.byKey(const ValueKey<String>('leisure:card:park')),
          findsOneWidget);
    });
  });

  group('S11 итоги', () {
    Future<WorldState> pumpReview(WidgetTester tester, World w,
        {double textScale = 1, Size size = portrait}) async {
      final WorldState ws = WorldState(w);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ChangeNotifierProvider<WorldState>.value(
        value: ws,
        child: MaterialApp(
          theme: buildAppTheme(),
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          // Комната со спрайтами — зонд: проверяем только переход.
          routes: <String, WidgetBuilder>{
            WorldRoutes.room: (_) => const Scaffold(body: Text('room probe')),
          },
          home: const WeekReviewScreen(),
        ),
      ));
      await tester.pump();
      return ws;
    }

    void expectNotNegative(ResourceSnapshot s) {
      expect(s.need, greaterThanOrEqualTo(0));
      expect(s.want, greaterThanOrEqualTo(0));
      expect(s.free, greaterThanOrEqualTo(0));
      expect(s.goal, greaterThanOrEqualTo(0));
    }

    testWidgets('спать → счета → новая неделя: неделя +1 и план',
        (WidgetTester tester) async {
      final FakeWorld w = livingWorld();
      w.sleep();
      expect(w.phase, WeekPhase.review);
      final int week = w.snapshot.weekNo;
      await pumpReview(tester, w);
      expect(
          find.byKey(const ValueKey<String>('review:ended')), findsOneWidget);

      // Счёт 550 при 400 своих — нехватка, «как есть» — поможет семья.
      await tap(tester, 'review:pay');
      expectNotNegative(w.snapshot);
      expect(find.byKey(const ValueKey<String>('review:bills_result')),
          findsOneWidget);
      expect(
          find.byKey(const ValueKey<String>('review:growth')), findsOneWidget);

      await tap(tester, 'review:new_week');
      await tester.pump();
      expect(w.snapshot.weekNo, week + 1);
      expect(w.phase, WeekPhase.planning);
      expect(find.text('room probe'), findsOneWidget);
    });

    testWidgets('из копилки — с подтверждением, баланс не в минусе',
        (WidgetTester tester) async {
      final FakeWorld w = livingWorld();
      w.sleep();
      final int saved = w.snapshot.goal;
      expect(saved, greaterThan(0));
      await pumpReview(tester, w);

      await tap(tester, 'review:pay_goal');
      await tap(tester, 'review:goal:yes');
      await tester.pump();
      expect(w.snapshot.goal, lessThan(saved));
      expectNotNegative(w.snapshot);
      expect(find.byKey(const ValueKey<String>('review:new_week')),
          findsOneWidget);
    });

    // Ловит: в альбомной (основной) раскладке итоги не доходят до новой
    // недели или «Новая неделя» уезжает с прокруткой.
    testWidgets('альбомная 640 × 360, шрифт 1,3: спать → счета → новая неделя',
        (WidgetTester tester) async {
      final FakeWorld w = livingWorld();
      w.sleep();
      final int week = w.snapshot.weekNo;
      await pumpReview(tester, w, size: landscape, textScale: 1.3);
      expect(tester.takeException(), isNull);
      // Кнопки оплаты прибиты — нажимаются без прокрутки; счёт начинается
      // на экране, «почему кончилась» — справа от него.
      for (final String k in <String>['review:pay', 'review:pay_goal']) {
        expect(find.byKey(ValueKey<String>(k)).hitTestable(), findsOneWidget,
            reason: k);
      }
      final Rect bills =
          tester.getRect(find.byKey(const ValueKey<String>('review:bills')));
      expect(bills.top, lessThan(landscape.height / 2));
      expect(
          tester
              .getRect(find.byKey(const ValueKey<String>('review:ended')))
              .left,
          greaterThan(bills.right));
      expect(
          find.byKey(const ValueKey<String>('review:new_week')), findsNothing,
          reason: 'до оплаты новой недели нет');

      await tap(tester, 'review:pay');
      expectNotNegative(w.snapshot);
      expect(tester.takeException(), isNull);
      // Две колонки: итог оплаты слева, рост справа — рядом.
      final Offset paid = tester
          .getCenter(find.byKey(const ValueKey<String>('review:bills_result')));
      final Offset growth =
          tester.getCenter(find.byKey(const ValueKey<String>('review:growth')));
      expect(growth.dx, greaterThan(paid.dx));
      // «Новая неделя» прибита — нажимается без прокрутки.
      final Finder next = find.byKey(const ValueKey<String>('review:new_week'));
      expect(next.hitTestable(), findsOneWidget);
      await tester.tap(next);
      await tester.pump();
      await tester.pump();
      expect(w.snapshot.weekNo, week + 1);
      expect(w.phase, WeekPhase.planning);
      expect(find.text('room probe'), findsOneWidget);
    });

    testWidgets('влезает в 360 × 640 при шрифте 1,3',
        (WidgetTester tester) async {
      final FakeWorld w = livingWorld();
      w.sleep();
      await pumpReview(tester, w, textScale: 1.3);
      await tap(tester, 'review:pay');
      await tester
          .ensureVisible(find.byKey(const ValueKey<String>('review:new_week')));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('S10 событие', () {
    testWidgets('выбор показывает последствие и снимает маркер «!»',
        (WidgetTester tester) async {
      final WorldState ws = WorldState(livingWorld())..setEventBuilding('park');
      final ResourceSnapshot before = ws.snapshot;
      await pumpWorldScreen(tester, const EventScreen(),
          state: ws, textScale: 1.3);
      expect(find.byKey(const ValueKey<String>('event:title')), findsOneWidget);

      await tap(tester, 'event:choice:simulate');

      expect(ws.eventBuildingId, isNull);
      expect(find.byKey(const ValueKey<String>('event:finni')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('event:consequence')),
          findsOneWidget);
      // Событий в контракте нет (A7): мир не тронут.
      expect(ws.snapshot.available, before.available);
    });

    // Ловит: в альбомной выбор уезжает под текст ситуации, а последствие —
    // под сгиб экрана.
    testWidgets('альбомная 640 × 360, шрифт 1,3: ситуация слева, выбор справа',
        (WidgetTester tester) async {
      final WorldState ws = WorldState(livingWorld())..setEventBuilding('park');
      await pumpWorldScreen(tester, const EventScreen(),
          state: ws, size: landscape, textScale: 1.3);
      expect(tester.takeException(), isNull);
      final double titleX = tester
          .getCenter(find.byKey(const ValueKey<String>('event:title')))
          .dx;
      final Finder choice =
          find.byKey(const ValueKey<String>('event:choice:simulate'));
      expect(choice.hitTestable(), findsOneWidget);
      expect(tester.getCenter(choice).dx, greaterThan(titleX));

      await tester.tap(choice);
      await tester.pump();
      expect(tester.takeException(), isNull);
      final Finder outcome =
          find.byKey(const ValueKey<String>('event:outcome'));
      expect(outcome, findsOneWidget);
      expect(tester.getTopLeft(outcome).dx, greaterThan(titleX));
      expect(ws.eventBuildingId, isNull);
    });
  });
}
