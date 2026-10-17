import 'dart:convert';
import 'dart:io';

import 'package:finlit/data/world_config_from_content.dart';
import 'package:finlit/data/world_content.dart';
import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/world_config.dart';
import 'package:finlit/domain/world/world_entry.dart';
import 'package:finlit/domain/world/world_game.dart';
import 'package:finlit/features/world/jobs/job_play_screen.dart';
import 'package:finlit/features/world/world_explain.dart';
import 'package:finlit/features/world/world_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';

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

/// Мир дней сборки; [luck] — оставить в `day_cycle.shift_luck` только эти
/// сценарии и выпадать им всегда (chance 1): итог смены детерминирован.
WorldGame _dayWorld({List<String>? luck}) {
  final Map<String, Object?> eco =
      jsonDecode(_read('economy.json')) as Map<String, Object?>;
  final Map<String, Object?> dc = <String, Object?>{
    ...(eco['day_cycle']! as Map<String, Object?>),
  };
  if (luck != null) {
    final Map<String, Object?> sl = dc['shift_luck']! as Map<String, Object?>;
    dc['shift_luck'] = <String, Object?>{
      'chance': 1,
      'scenarios': <Object?>[
        for (final Object? s in sl['scenarios']! as List<Object?>)
          if (luck.contains((s! as Map<String, Object?>)['id'])) s,
      ],
    };
  }
  eco['day_cycle'] = dc;
  final WorldGame w = WorldGame(
      config: worldConfigFromContent(WorldContent.parse(
    economy: jsonEncode(eco),
    jobs: _read('jobs.json'),
    events: _read('events.json'),
  )));
  ok(w.startWeek());
  ok(w.plan(needs: 100, wants: 100, goal: 0));
  return w;
}

Future<void> _tap(WidgetTester tester, String key) async {
  final Finder f = find.byKey(ValueKey<String>(key));
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Кассир, смена 0, без ошибок: 10 − 7 = 3, затем 50 − 12 = 38.
Future<void> _playCashier(WidgetTester tester) async {
  await _tap(tester, 'job:start');
  for (final int c in <int>[2, 1]) {
    await _tap(tester, 'cashier:coin:$c');
  }
  await _tap(tester, 'cashier:give');
  await _tap(tester, 'cashier:next');
  for (final int c in <int>[10, 10, 10, 5, 2, 1]) {
    await _tap(tester, 'cashier:coin:$c');
  }
  await _tap(tester, 'cashier:give');
  await _tap(tester, 'cashier:next');
}

String _text(WidgetTester tester, String key) => tester
    .widgetList<Text>(find.descendant(
        of: find.byKey(ValueKey<String>(key)),
        matching: find.byType(Text),
        matchRoot: true))
    .map((Text t) => t.data ?? t.textSpan?.toPlainText() ?? '')
    .join(' ');

/// `luckPay` последней смены в журнале.
int _luckPay(WorldGame w) => w.journal
    .lastWhere((WorldEntry e) => e.kind == WorldLedgerKind.jobPayout)
    .args['luckPay']! as int;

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

  // Защищает: на итоге смены видно, что везение (домен: `job.payout.luck`)
  // изменило оплату, — строка «Сегодня повезло / Не повезло», подсказка
  // и монеты из журнала. Уронит: строка не выведена, перепутаны good/bad,
  // монеты не из `luckPay`, строка видна без флага, переполнение на 360 dp.
  group('итог смены: везение', () {
    for (final (String size, Size s) in <(String, Size)>[
      ('портрет 360×640', portrait),
      ('альбомная 640×360', landscape),
    ]) {
      testWidgets('повезло — строка, подсказка и +монеты · $size, шрифт 1,3',
          (WidgetTester tester) async {
        final WorldGame w = _dayWorld(luck: <String>['cashier_good_exact']);
        await pumpWorldScreen(
            tester, const JobPlayScreen(args: JobPlayArgs('cashier')),
            world: w, size: s, textScale: 1.3);
        await _playCashier(tester);
        final ShiftLuck sc = w.config.dayCycle.luck.single;
        expect(_text(tester, 'job:result:luck'),
            allOf(contains('Сегодня повезло: ${sc.text}'),
                contains('чуть больше за смену')));
        expect(_luckPay(w), greaterThan(0));
        expect(_text(tester, 'job:result:luck:pay'), '+${_luckPay(w)}');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('не повезло — «Не повезло: …» и −монеты',
        (WidgetTester tester) async {
      final WorldGame w = _dayWorld(luck: <String>['cashier_bad_till']);
      await pumpWorldScreen(
          tester, const JobPlayScreen(args: JobPlayArgs('cashier')),
          world: w, textScale: 1.3);
      await _playCashier(tester);
      expect(_text(tester, 'job:result:luck'),
          contains('Не повезло: Заедает касса'));
      expect(_luckPay(w), lessThan(0));
      expect(_text(tester, 'job:result:luck:pay'), '−${-_luckPay(w)}');
      expect(tester.takeException(), isNull);
    });

    testWidgets('флаг выключен — строки нет, хотя сценарий выпал',
        (WidgetTester tester) async {
      final WorldGame w = _dayWorld(luck: <String>['cashier_good_exact']);
      await pumpWorldScreen(
          tester, const JobPlayScreen(args: JobPlayArgs('cashier')),
          world: w, explain: WorldExplain.off);
      await _playCashier(tester);
      expect(_luckPay(w), greaterThan(0), reason: 'сценарий выпал');
      expect(find.byKey(const ValueKey<String>('job:result:luck')),
          findsNothing);
    });

    test('подсказка есть у каждого сценария домена и не врёт о знаке', () {
      final WorldExplain ex = explainFor(_dayWorld());
      final List<ShiftLuck> all = contentDayConfig.dayCycle.luck;
      expect(all, hasLength(35));
      for (final ShiftLuck l in all) {
        final String? h = ex.luckHints[l.id];
        expect(h, isNotNull, reason: 'нет подсказки для ${l.id}');
        if (l.payX > 1) expect(h, contains('больше'), reason: l.id);
        if (l.payX < 1) expect(h, contains('меньше'), reason: l.id);
        if (l.energyBack > 0) expect(h, contains('сил'), reason: l.id);
      }
      expect(ex.luckHints.keys.toSet(), all.map((ShiftLuck l) => l.id).toSet(),
          reason: 'лишних подсказок нет');
    });

    test('копия explain.json в сборке совпадает с content/', () {
      expect(_read('explain.json'),
          File('../../content/explain.json').readAsStringSync());
    });
  });
}
