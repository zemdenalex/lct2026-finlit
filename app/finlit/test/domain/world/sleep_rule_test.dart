import 'dart:convert';
import 'dart:io';

import 'package:finlit/data/world_config_from_content.dart';
import 'package:finlit/data/world_content.dart';
import 'package:finlit/domain/world/world_config.dart';
import 'package:finlit/domain/world/world_game.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart' show ok;

/// Сон по таблице Дениса (DEN-20 / DEN-26): после сна =
/// max(10, x + ⌈(20 − x)/5⌉), потолок 20. Защищает таблицу значений и то,
/// что мир берёт утро из неё (а не «до уровня + перенос»), когда в
/// `day_cycle` есть `sleep_rule`. Уронит: ⌈⌉ заменили на округление вниз,
/// потерян ε (15 → 17), пол не применился, мир игнорирует правило.
String _read(String f) =>
    File('${WorldContentLoader.base}/$f').readAsStringSync();

/// Мир дней с правилом сна; бонус сытости и голод выключены, чтобы утро
/// было ровно сном.
WorldGame _world() {
  final Map<String, Object?> eco =
      jsonDecode(_read('economy.json')) as Map<String, Object?>;
  eco['day_cycle'] = <String, Object?>{
    ...(eco['day_cycle']! as Map<String, Object?>),
    'days_per_week': 7,
    'energy_max': 20,
    'sleep_rule': <String, Object?>{'floor': 10, 'cap': 20, 'fraction': 0.2},
    'satiety_full_bonus': 0,
    'satiety_hungry_malus': 0,
  };
  final WorldConfig cfg = worldConfigFromContent(
    WorldContent.parse(
      economy: jsonEncode(eco),
      jobs: _read('jobs.json'),
      events: _read('events.json'),
    ),
  );
  return WorldGame(config: cfg);
}

void main() {
  test('таблица сна: до → после', () {
    const SleepRule r = SleepRule();
    final Map<double, double> table = <double, double>{
      0: 10,
      7: 10,
      8: 11,
      9: 12,
      9.5: 12.5,
      10: 12,
      14: 16,
      14.5: 16.5,
      15: 16,
      19: 20,
      20: 20,
    };
    table.forEach((double before, double after) {
      expect(r.after(before), after, reason: 'до сна $before');
    });
  });

  test('мир дней: первое утро 10, утро после сна — по таблице, предел 20', () {
    final WorldGame w = _world();
    expect(w.config.energyMax, 20);
    ok(w.startWeek());
    ok(w.plan(needs: 0, wants: 0, goal: 0));
    expect(w.snapshot.energy, 10, reason: 'первое утро: сон с нуля → 10');
    ok(w.sleep()); // день 1 → 2, вечером было 10
    expect(w.snapshot.dayInWeek, 2);
    expect(w.snapshot.energy, 12, reason: '10 → 12');
    ok(w.sleep()); // 12 → 12 + ⌈8/5⌉ = 14
    expect(w.snapshot.energy, 14);
    for (int d = 3; d < 7; d++) {
      ok(w.sleep()); // 14 → 16 → 17 → 18 → 19 (15–19: +1)
    }
    expect(w.snapshot.dayInWeek, 7);
    expect(w.snapshot.energy, 19, reason: 'копится, но всё медленнее');
  });
}
