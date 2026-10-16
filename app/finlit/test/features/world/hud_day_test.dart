import 'dart:io';

import 'package:finlit/data/world_config_from_content.dart';
import 'package:finlit/data/world_content.dart';
import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/world_game.dart';
import 'package:finlit/features/world/home/room_screen.dart';
import 'package:finlit/features/world/world_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';

Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (int i = 0; i < 10; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await tester.pump();
    }
  });
  await tester.pump();
}

/// Мир на числах сборки как есть — с днями. Харнесс экранов держит режим
/// «неделя» (`weekMode`), поэтому здесь свой мир из тех же файлов.
WorldGame _dayWorld() {
  String read(String f) =>
      File('${WorldContentLoader.base}/$f').readAsStringSync();
  return WorldGame(
      config: worldConfigFromContent(WorldContent.parse(
          economy: read('economy.json'),
          jobs: read('jobs.json'),
          events: read('events.json'))));
}

String _label(WidgetTester tester, String key) => tester
    .getSemantics(find.byKey(ValueKey<String>(key)))
    .getSemanticsData()
    .label
    .trim();

// Ловит: HUD дня показывает моковые числа (рендер вариантов), а не снимок
// мира (контракт back §1): день недели, дней в неделе, сытость. И в прежней
// неделе без дней (флаг days_per_week: 1) HUD не меняется против сданного.
void main() {
  testWidgets('дни включены: «День N из M» и сытость — из снимка мира',
      (WidgetTester tester) async {
    final SemanticsHandle sem = tester.ensureSemantics();
    final World w = _dayWorld()..startWeek();
    ok(w.plan(needs: w.snapshot.unallocated, wants: 0, goal: 0));
    expect(w.snapshot.daysPerWeek, greaterThan(1), reason: 'контент: дни');
    late WorldState ws;
    await tester.runAsync(() async {
      ws = await pumpWorldScreen(tester, const RoomScreen(), world: w);
    });
    await _settle(tester);
    ResourceSnapshot s = w.snapshot;
    expect(_label(tester, 'hud:daytime'),
        'День ${s.dayInWeek} из ${s.daysPerWeek}');
    expect(
        _label(tester, 'finni:fed'), startsWith('Сытость ${s.satiety} из 100'));

    // Не последний день — утро той же недели; как в игре, через состояние.
    ok(ws.act((World x) => x.sleep()));
    await _settle(tester);
    s = w.snapshot;
    expect(s.dayInWeek, 2);
    expect(_label(tester, 'hud:daytime'), 'День 2 из ${s.daysPerWeek}');
    expect(
        _label(tester, 'finni:fed'), startsWith('Сытость ${s.satiety} из 100'));
    sem.dispose();
  });

  testWidgets('без дней (FakeWorld, прежняя неделя) — HUD как сдано',
      (WidgetTester tester) async {
    final World w = worldKinds.first.make();
    ok(w.startWeek());
    ok(w.plan(needs: 250, wants: 100, goal: 50));
    expect(w.snapshot.satiety, isNull);
    await tester.runAsync(() async {
      await pumpWorldScreen(tester, const RoomScreen(), world: w);
    });
    await _settle(tester);
    expect(find.byKey(const ValueKey<String>('hud:daytime')), findsNothing);
    expect(find.byKey(const ValueKey<String>('finni:fed')), findsNothing);
    expect(find.byKey(const ValueKey<String>('hud:happiness')), findsOneWidget);
  });
}
