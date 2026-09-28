import 'package:finlit/app_state.dart';
import 'package:finlit/data/storage.dart';
import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/features/world/city/city_screen.dart';
import 'package:finlit/features/world/event/event_screen.dart';
import 'package:finlit/features/world/history/history_screen.dart';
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
import 'package:finlit/features/world/settings/world_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';

/// Ловит: экран S0–S11 переполняется в одной из ориентаций. Альбомная —
/// основная, портрет от 360 dp обязан работать (решение команды 27.09,
/// ТЗ §3.1 п. 2); масштаб шрифта 1,3 — ТЗ 3.6.4.
World _living(WorldKind kind) {
  final World w = kind.make();
  ok(w.startWeek());
  ok(w.plan(needs: w.snapshot.unallocated, wants: 0, goal: 0));
  ok(w.chooseGoal('pet_fish'));
  return w;
}

World _review(WorldKind kind) {
  final World w = _living(kind);
  ok(w.sleep());
  return w;
}

/// Счета недели 1 оплачены: итоги с планом против факта, история из двух
/// недель (вторая идёт).
World _paid(WorldKind kind) {
  final World w = _review(kind);
  ok(w.payBills());
  return w;
}

World _twoWeeks(WorldKind kind) {
  final World w = _paid(kind);
  ok(w.startWeek());
  ok(w.plan(needs: w.snapshot.unallocated, wants: 0, goal: 0));
  return w;
}

Map<String, (Widget, World Function())> _screens(WorldKind kind) {
  World living() => _living(kind);
  return <String, (Widget, World Function())>{
    'S0 онбординг': (const WorldOnboardingScreen(), kind.make),
    'S1 комната': (const RoomScreen(), living),
    'S2 город': (const CityScreen(), living),
    'S4 магазин': (const WorldShopScreen(), living),
    'S5 зоомагазин': (const PetShopScreen(), living),
    'S6 доска': (const JobBoardScreen(), living),
    'S7 смена': (
      const JobPlayScreen(args: JobPlayArgs('cashier')),
      living,
    ),
    'S8 досуг': (const LeisureScreen(place: 'cinema'), living),
    'S9 копилка': (const PiggyScreen(), living),
    'S10 событие': (const EventScreen(), living),
    'S10 событие · нет события': (const EventScreen(), kind.make),
    'S11 итоги': (const WeekReviewScreen(), () => _review(kind)),
    'S11 итоги · оплачено': (const WeekReviewScreen(), () => _paid(kind)),
    'S12 прогресс': (const HistoryScreen(), () => _twoWeeks(kind)),
    'S12 прогресс · пусто': (const HistoryScreen(), kind.make),
    'S14 взрослым': (const WorldAdultScreen(), living),
    'S15 настройки': (const WorldSettingsScreen(), living),
    'S16 проверка': (const WorldDemoScreen(), living),
  };
}

/// Экраны, которым нужен профиль с настройками (AppState).
const Set<String> _withProfile = <String>{'S15 настройки'};

void main() {
  // AppState.boot() читает контент через rootBundle: без очистки кеша второй
  // boot() в файле ждёт Future из зоны первого теста вечно.
  setUp(rootBundle.clear);

  forEachWorld((WorldKind kind) {
    for (final MapEntry<String, Size> o in bothOrientations.entries) {
      for (final double scale in <double>[1, 1.3]) {
        for (final MapEntry<String, (Widget, World Function())> s
            in _screens(kind).entries) {
          testWidgets('${s.key} · ${o.key} · шрифт $scale',
              (WidgetTester tester) async {
            await tester.runAsync(() async {
              final AppState? app = _withProfile.contains(s.key)
                  ? AppState(MemoryStorage())
                  : null;
              await app?.boot();
              await pumpWorldScreen(tester, s.value.$1,
                  world: s.value.$2(),
                  size: o.value,
                  textScale: scale,
                  app: app);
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
  });
}
