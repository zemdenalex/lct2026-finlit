import 'dart:io';

import 'package:finlit/core/art/asset_registry.dart';
import 'package:finlit/core/art/sprite_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ловит: реестр в `assets/art/` разошёлся с файлами (забыли
/// `tools/sync_app_art.py` после правки арта) — в сборке была бы дыра на
/// месте здания или питомца; спрайт-лист с тегом за пределами кадров.
void main() {
  final AssetRegistry reg =
      AssetRegistry.parse(File('assets/art/registry.json').readAsStringSync());

  test('каждый файл из реестра лежит в assets/art/', () {
    final List<String> missing = <String>[
      for (final String p in reg.allPaths)
        if (!File(p).existsSync()) p,
    ];
    expect(missing, isEmpty);
  });

  test('копия реестра в сборке совпадает с assets/registry.json', () {
    expect(File('assets/art/registry.json').readAsStringSync(),
        File('../../assets/registry.json').readAsStringSync(),
        reason: 'запусти python tools/sync_app_art.py');
  }, skip: !File('../../assets/registry.json').existsSync());

  test('все спрайт-листы читаются, теги Финни и питомцев на месте', () {
    for (final String species in reg.ids('finni')) {
      final SpriteSheet s =
          SpriteSheet.parse(File(reg.finni(species)!.data).readAsStringSync());
      expect(s.tags.keys, contains('idle-1'), reason: species);
    }
    for (final String id in reg.ids('pets')) {
      final SpriteSheet s =
          SpriteSheet.parse(File(reg.pet(id)!.data).readAsStringSync());
      expect(s.tags.keys, containsAll(<String>['sleep', 'wake']), reason: id);
    }
  });

  test('семь зданий города есть в реестре', () {
    for (final String id in <String>[
      'home',
      'grocery',
      'job-centre',
      'pet-shop',
      'park',
      'cinema',
      'piggy-bank',
    ]) {
      expect(reg.building(id), isNotNull, reason: id);
    }
    expect(reg.building('nope'), isNull);
  });

  test('pingpong не повторяет крайние кадры', () {
    final SpriteSheet s = SpriteSheet.parse('''
{"frames":[
 {"frame":{"x":0,"y":0,"w":4,"h":4},"duration":100},
 {"frame":{"x":4,"y":0,"w":4,"h":4},"duration":100},
 {"frame":{"x":8,"y":0,"w":4,"h":4},"duration":100},
 {"frame":{"x":12,"y":0,"w":4,"h":4},"duration":100}],
 "meta":{"frameTags":[
  {"name":"a","from":0,"to":2,"direction":"pingpong"},
  {"name":"b","from":1,"to":3,"direction":"reverse"}]}}''');
    expect(s.sequence('a'), <int>[0, 1, 2, 1]);
    expect(s.sequence('b'), <int>[3, 2, 1]);
    expect(s.sequence('missing'), <int>[0, 1, 2, 3]);
  });

  test('тег вне кадров — понятная ошибка', () {
    expect(
      () => SpriteSheet.parse('{"frames":[{"frame":{"x":0,"y":0,"w":1,"h":1}}],'
          '"meta":{"frameTags":[{"name":"x","from":0,"to":5}]}}'),
      throwsA(isA<FormatException>()
          .having((FormatException e) => e.message, 'message', contains('x'))),
    );
  });
}
