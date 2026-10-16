import 'dart:convert';
import 'dart:io';

import 'package:finlit/data/world_config_from_content.dart';
import 'package:finlit/data/world_content.dart';
import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/world_config.dart';
import 'package:finlit/domain/world/world_game.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';

/// День по энергии (решения Дениса D1, D2 и D7, 15.10): неделя делится на дни,
/// у дня своя ⚡ от сна «до уровня», рядом отдельная шкала сытости.
///
/// Защищает:
/// - «Спать» не в последний день недели заканчивает день, а не неделю;
/// - утро даёт уровень сна плюс ограниченный перенос остатка;
/// - еда наполняет сытость, дела и ночь её тратят, голод отнимает ⚡ и 😊;
/// - перезапуск из журнала даёт тот же день и ту же сытость;
/// - флаг `day_cycle.days_per_week = 1` возвращает прежнюю неделю.
/// Уронит: день кончается неделей (`sleep` по-старому), сытость только в
/// памяти, или флаг перестал выключать дни.
void main() {
  WorldConfig configWith(Map<String, Object?> dayCycle) {
    final Map<String, Object?> eco = jsonDecode(
            File('${WorldContentLoader.base}/economy.json').readAsStringSync())
        as Map<String, Object?>;
    eco['day_cycle'] = <String, Object?>{
      ...(eco['day_cycle'] as Map<String, Object?>? ?? <String, Object?>{}),
      ...dayCycle,
    };
    String read(String f) =>
        File('${WorldContentLoader.base}/$f').readAsStringSync();
    return worldConfigFromContent(WorldContent.parse(
        economy: jsonEncode(eco),
        jobs: read('jobs.json'),
        events: read('events.json')));
  }

  /// Числа сборки как есть: `day_cycle` включён (харнесс тестов экранов держит
  /// режим «неделя», поэтому здесь свой конфиг из тех же файлов).
  final WorldConfig shipped = configWith(const <String, Object?>{});

  /// Мир, где неделя началась и план подтверждён: можно действовать.
  WorldGame living(WorldConfig c) {
    final WorldGame w = WorldGame(config: c);
    ok(w.startWeek());
    ok(w.plan(needs: 0, wants: 0, goal: 0));
    return w;
  }

  test('по умолчанию день включён: в неделе больше одного дня', () {
    expect(shipped.daysPerWeek, greaterThan(1));
    final WorldGame w = living(shipped);
    expect(w.snapshot.dayInWeek, 1);
    expect(w.snapshot.daysPerWeek, shipped.daysPerWeek);
    expect(w.snapshot.satiety, shipped.satietyStart);
  });

  test('«Спать» в первый день — новое утро той же недели, не итоги', () {
    final WorldGame w = living(shipped);
    final int week = w.snapshot.weekNo;
    final WorldResult r = w.sleep();
    expect(r.ok, isTrue);
    expect(r.reasonCode, 'day.next');
    expect(w.phase, WeekPhase.living, reason: 'неделя идёт дальше');
    expect(w.snapshot.weekNo, week);
    expect(w.snapshot.dayInWeek, 2);
  });

  test('утро: уровень сна + перенос остатка не больше предела', () {
    final WorldConfig c = configWith(<String, Object?>{
      'sleep_level': 4,
      'carry_max': 1,
      'satiety_full_bonus': 0,
      'satiety_hungry_malus': 0,
    });
    final WorldGame w = living(c);
    // Неделя началась с полной ⚡: остаток больше предела переноса.
    expect(w.snapshot.energy, greaterThan(1));
    ok(w.sleep());
    expect(w.snapshot.energy, closeTo(4 + 1, 1e-9),
        reason: 'сон «до уровня» 4 и перенос не больше 1');
  });

  test('сытость: еда поднимает, дела и ночь тратят, голод — −⚡ и −😊', () {
    final WorldConfig c = configWith(<String, Object?>{
      'satiety_start': 30,
      'satiety_per_action': 10,
      'satiety_night': 20,
      'satiety_hungry_at': 25,
      'satiety_hungry_malus': 1,
      'satiety_hungry_happiness': -2,
      'satiety_full_bonus': 0,
      'sleep_level': 4,
      'carry_max': 0,
    });
    final WorldGame w = living(c);
    expect(w.snapshot.satiety, 30);
    ok(w.leisure('park'));
    expect(w.snapshot.satiety, 20, reason: 'дело тратит сытость');
    final int happy = w.snapshot.happiness;
    ok(w.sleep());
    expect(w.snapshot.satiety, 0, reason: 'ночь тратит сытость, не ниже 0');
    expect(w.snapshot.energy, closeTo(4 - 1, 1e-9), reason: 'голод: −1 ⚡');
    expect(w.snapshot.happiness, lessThan(happy), reason: 'голод: −😊');
    final int before = w.snapshot.satiety!;
    final WorldResult meal = w.eat(c.foods.first.id);
    expect(meal.ok, isTrue);
    expect(w.snapshot.satiety, greaterThan(before), reason: 'еда насыщает');
  });

  test('последний день недели: «Спать» заканчивает неделю, как раньше', () {
    final WorldGame w = living(shipped);
    for (int d = 1; d < shipped.daysPerWeek; d++) {
      expect(w.sleep().reasonCode, 'day.next');
    }
    final WorldResult r = w.sleep();
    expect(r.reasonCode, startsWith('sleep.'));
    expect(w.phase, WeekPhase.review);
    ok(w.payBills());
    ok(w.startWeek());
    expect(w.snapshot.dayInWeek, 1, reason: 'новая неделя — снова день 1');
  });

  test('перезапуск из журнала: тот же день и та же сытость', () {
    final WorldGame w = living(shipped);
    ok(w.leisure('park'));
    ok(w.sleep());
    final WorldGame r = WorldGame.fromJson(
        jsonDecode(jsonEncode(w.toJson())) as List<Object?>,
        config: w.config);
    expect(r.unreadable, 0);
    expect(r.snapshot.dayInWeek, w.snapshot.dayInWeek);
    expect(r.snapshot.satiety, w.snapshot.satiety);
    expect(r.snapshot.energy, closeTo(w.snapshot.energy, 1e-9));
  });

  test('флаг days_per_week = 1: прежняя неделя, «Спать» — итоги', () {
    final WorldConfig c = configWith(<String, Object?>{'days_per_week': 1});
    expect(c.daysPerWeek, 1);
    final WorldGame w = living(c);
    final WorldResult r = w.sleep();
    expect(r.reasonCode, startsWith('sleep.'));
    expect(w.phase, WeekPhase.review);
  });
}
