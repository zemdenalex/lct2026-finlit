import 'dart:convert';
import 'dart:io';

import 'package:finlit/data/world_content.dart';
import 'package:finlit/domain/world/contract.dart';
import 'package:flutter_test/flutter_test.dart';

/// Контент нового мира: настоящие файлы грузятся, битые — падают с именем
/// поля, копия в assets совпадает с `content/` в корне репозитория.
void main() {
  const WorldContentLoader loader = WorldContentLoader(_readFile);

  Future<Map<String, String>> realTexts() async => <String, String>{
        for (final String f in _files)
          f: await _readFile('${WorldContentLoader.base}/$f'),
      };

  WorldContent parse(Map<String, String> t) => WorldContent.parse(
        economy: t['economy.json']!,
        jobs: t['jobs.json']!,
        events: t['events.json']!,
      );

  /// Портит поле по пути и ждёт ошибку, называющую это поле.
  Future<void> expectFieldError(
    String file,
    List<Object> path,
    Object? Function(Object? old) change,
    String expected,
  ) async {
    final Map<String, String> t = await realTexts();
    final Object? json = jsonDecode(t[file]!);
    Object? node = json;
    for (final Object step in path.sublist(0, path.length - 1)) {
      node = step is int
          ? (node! as List<Object?>)[step]
          : (node! as Map<String, Object?>)[step as String];
    }
    final Object last = path.last;
    if (last is int) {
      final List<Object?> list = node! as List<Object?>;
      list[last] = change(list[last]);
    } else {
      final Map<String, Object?> map = node! as Map<String, Object?>;
      final Object? v = change(map[last as String]);
      if (v == _remove) {
        map.remove(last);
      } else {
        map[last] = v;
      }
    }
    t[file] = jsonEncode(json);
    expect(
      () => parse(t),
      throwsA(
        isA<WorldContentError>().having(
          (WorldContentError e) => e.toString(),
          'message',
          contains('$file → $expected'),
        ),
      ),
    );
  }

  test('настоящие файлы из assets грузятся и несут числа Насти v13', () async {
    final WorldContent c = await loader.load();
    final EconomyContent e = c.economy;
    expect(e.pocketMoney, 400);
    expect(e.startGiftAmount, 200);
    expect(e.energyBasePerWeek, 10);
    expect(e.energyMaxPerWeek, 14);
    // В файле базовая ⚡ работы; +1 «на жизнь» добавляет домен.
    expect(e.jobs['consultant']!.tier(null)!.energy, 2);
    expect(e.jobs['courier']!.tier('far')!.pay, 520);
    expect(e.stages.map((StageRule s) => s.payStep), <double>[1, 1.25, 1.5]);
    expect(e.stageRule(WorldStage.moscow).minPoints, 9);
    expect(
      c.jobs.keys,
      containsAll(<String>[
        'consultant',
        'cashier',
        'gardener',
        'courier',
        'programmer',
      ]),
    );
    expect(c.events.length, greaterThanOrEqualTo(8));
  });

  test('копия в assets совпадает с content/ в корне репозитория', () async {
    // Правят content/, а в сборку едет assets/: забытая копия — это игра
    // на старых числах при зелёном симуляторе.
    for (final String f in _files) {
      final String root = await File('../../content/$f').readAsString();
      final String asset =
          await File('${WorldContentLoader.base}/$f').readAsString();
      expect(
        asset.replaceAll('\r\n', '\n'),
        root.replaceAll('\r\n', '\n'),
        reason: 'скопируй content/$f в ${WorldContentLoader.base}/',
      );
    }
  });

  test('пропущенное поле называется полным путём', () async {
    await expectFieldError(
      'economy.json',
      <Object>['jobs', 'courier', 'tiers', 1, 'pay'],
      (_) => _remove,
      'jobs.courier.tiers[1].pay: поле отсутствует',
    );
  });

  test('поле не того типа называется полным путём', () async {
    await expectFieldError(
      'economy.json',
      <Object>['pocket_money', 'base'],
      (_) => '400',
      'pocket_money.base: ожидалось целое число',
    );
  });

  test('ссылка на несуществующий id называется полем', () async {
    await expectFieldError(
      'jobs.json',
      <Object>['jobs', 'programmer', 'tasks', 0, 'tier'],
      (_) => 'expert',
      'jobs.programmer.tasks[0].tier: «expert» — такого id нет',
    );
  });

  test('не JSON — ошибка называет файл', () async {
    final Map<String, String> t = await realTexts();
    t['events.json'] = '{ "events": [ ';
    expect(
      () => parse(t),
      throwsA(
        isA<WorldContentError>().having(
          (WorldContentError e) => e.toString(),
          'message',
          contains('events.json: не JSON'),
        ),
      ),
    );
  });
}

const List<String> _files = <String>[
  'economy.json',
  'jobs.json',
  'events.json',
];

const Object _remove = Object();

Future<String> _readFile(String path) => File(path).readAsString();
