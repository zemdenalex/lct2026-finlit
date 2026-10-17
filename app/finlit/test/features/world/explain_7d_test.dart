import 'dart:convert';
import 'dart:io';

import 'package:finlit/data/world_content.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart' show contentDayConfig;

/// Объяснения модели «7 дней» (Денис 17.10, `ekonomika-7-dnej-raskladka.md`
/// п. 3, 5, 6, 8): везение на смене, почему меняется настроение, как
/// считается опыт и сон. Всё — за флагом `day_cycle.explain_ui`.
String _read(String f) =>
    File('${WorldContentLoader.base}/$f').readAsStringSync();

/// `economy.json` сборки с подменённым `day_cycle.explain_ui`; `null` —
/// ключа нет вовсе.
WorldContent _economyWith({required bool? explainUi}) {
  final Map<String, Object?> eco =
      jsonDecode(_read('economy.json')) as Map<String, Object?>;
  final Map<String, Object?> dc = <String, Object?>{
    ...(eco['day_cycle']! as Map<String, Object?>),
  };
  dc.remove('explain_ui');
  if (explainUi != null) dc['explain_ui'] = explainUi;
  eco['day_cycle'] = dc;
  return WorldContent.parse(
    economy: jsonEncode(eco),
    jobs: _read('jobs.json'),
    events: _read('events.json'),
  );
}

void main() {
  // Защищает: флаг объяснений читается из json и в сборке включён; без
  // ключа — выключен (старые сохранения и ветки без флага не меняются).
  // Уронит: ключ не разобран (всегда по умолчанию), не тот ключ, флаг
  // выключен в сборке.
  group('флаг day_cycle.explain_ui', () {
    test('в сборке включён', () {
      expect(contentDayConfig.dayCycle.explainUi, isTrue);
    });

    test('читается из json: false и нет ключа — выключен, true — включён', () {
      expect(_economyWith(explainUi: true).economy.dayCycle.explainUi, isTrue);
      expect(
          _economyWith(explainUi: false).economy.dayCycle.explainUi, isFalse);
      expect(_economyWith(explainUi: null).economy.dayCycle.explainUi, isFalse);
    });
  });
}
