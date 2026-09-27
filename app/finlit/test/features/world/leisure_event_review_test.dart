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

    testWidgets('кино без денег: причина мира на экране, ничего не списано',
        (WidgetTester tester) async {
      final FakeWorld w = livingWorld();
      final ResourceSnapshot before = w.snapshot;
      await pumpWorldScreen(tester, const LeisureScreen(place: 'cinema'),
          world: w, textScale: 1.3);

      await tap(tester, 'leisure:go:cinema');

      final ResourceSnapshot after = w.snapshot;
      expect(after.available, before.available);
      expect(after.energy, before.energy);
      expect(after.happiness, before.happiness);
      final String reason = tester
          .widget<Text>(find.byKey(const ValueKey<String>('leisure:reason')))
          .data!;
      expect(reason, contains('Не хватает'));
      expect(find.byKey(const ValueKey<String>('leisure:delta')), findsNothing);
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
        {double textScale = 1}) async {
      final WorldState ws = WorldState(w);
      tester.view.physicalSize = const Size(360, 640);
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
  });
}
