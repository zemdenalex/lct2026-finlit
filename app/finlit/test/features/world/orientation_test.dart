import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/fake_world.dart';
import 'package:finlit/features/world/city/city_screen.dart';
import 'package:finlit/features/world/event/event_screen.dart';
import 'package:finlit/features/world/home/room_screen.dart';
import 'package:finlit/features/world/jobs/job_board_screen.dart';
import 'package:finlit/features/world/jobs/job_play_screen.dart';
import 'package:finlit/features/world/leisure/leisure_screen.dart';
import 'package:finlit/features/world/onboarding/world_onboarding_screen.dart';
import 'package:finlit/features/world/piggy/piggy_screen.dart';
import 'package:finlit/features/world/review/week_review_screen.dart';
import 'package:finlit/features/world/shop/pet_shop_screen.dart';
import 'package:finlit/features/world/shop/world_shop_screen.dart';
import 'package:finlit/features/world/world_routes.dart';
import 'package:finlit/features/world/adult/world_adult_screen.dart';
import 'package:finlit/features/world/demo/world_demo_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';

/// Ловит: экран S0–S11 переполняется в одной из ориентаций. Альбомная —
/// основная, портрет от 360 dp обязан работать (решение команды 27.09,
/// ТЗ §3.1 п. 2); масштаб шрифта 1,3 — ТЗ 3.6.4.
World _living() {
  final World w = FakeWorld()..startWeek();
  w.plan(needs: w.snapshot.unallocated, wants: 0, goal: 0);
  w.chooseGoal('pet_fish');
  return w;
}

World _review() => _living()..sleep();

final Map<String, (Widget, World Function())> _screens =
    <String, (Widget, World Function())>{
  'S0 онбординг': (const WorldOnboardingScreen(), FakeWorld.new),
  'S1 комната': (const RoomScreen(), _living),
  'S2 город': (const CityScreen(), _living),
  'S4 магазин': (const WorldShopScreen(), _living),
  'S5 зоомагазин': (const PetShopScreen(), _living),
  'S6 доска': (const JobBoardScreen(), _living),
  'S7 смена': (
    const JobPlayScreen(args: JobPlayArgs('cashier')),
    _living,
  ),
  'S8 досуг': (const LeisureScreen(place: 'cinema'), _living),
  'S9 копилка': (const PiggyScreen(), _living),
  'S10 событие': (const EventScreen(), _living),
  'S10 событие · нет события': (const EventScreen(), FakeWorld.new),
  'S11 итоги': (const WeekReviewScreen(), _review),
  'S14 взрослым': (const WorldAdultScreen(), _living),
  'S16 проверка': (const WorldDemoScreen(), _living),
};

void main() {
  for (final MapEntry<String, Size> o in bothOrientations.entries) {
    for (final double scale in <double>[1, 1.3]) {
      for (final MapEntry<String, (Widget, World Function())> s
          in _screens.entries) {
        testWidgets('${s.key} · ${o.key} · шрифт $scale',
            (WidgetTester tester) async {
          await tester.runAsync(() async {
            await pumpWorldScreen(tester, s.value.$1,
                world: s.value.$2(), size: o.value, textScale: scale);
            for (int i = 0; i < 6; i++) {
              await Future<void>.delayed(const Duration(milliseconds: 30));
              await tester.pump();
            }
          });
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
