import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/features/world/home/room_scene.dart';
import 'package:finlit/features/world/home/room_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/test_fonts.dart';
import '../../support/world_harness.dart';

World _living(WorldKind kind) {
  final World w = kind.make();
  ok(w.startWeek());
  ok(w.plan(needs: 250, wants: 100, goal: 50));
  return w;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (int i = 0; i < 10; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await tester.pump();
    }
  });
}

// Денис, 29.09 (вариант В): «нужно чтобы суммарно интерфейс по вертикали
// занимал процентов 20-30 максимум»; показатели — поверх комнаты, а не
// отдельной полосой. Ловит: непрозрачные полосы интерфейса снова отъели
// экран у комнаты — нижняя панель выше 30 % высоты в портрете, боковой
// столбец шире 30 % в альбомной, показатели снова полосой над сценой.
// Настоящий шрифт: подстановочный вдвое шире и раздул бы панель.
void main() {
  setUpAll(loadAppFonts);

  for (final double scale in <double>[1.0, 1.3]) {
    testWidgets('портрет 360×640 ×$scale: панель ≤ 30 %, сцена под HUD',
        (WidgetTester tester) async {
      await tester.runAsync(() async {
        await pumpWorldScreen(tester, const RoomScreen(),
            world: _living(worldKinds.last), textScale: scale);
      });
      await _settle(tester);
      final Rect dock =
          tester.getRect(find.byKey(const ValueKey<String>('room:dock')));
      final Rect scene = tester.getRect(find.byType(RoomScene));
      final Rect goal =
          tester.getRect(find.byKey(const ValueKey<String>('room:goal')));
      // Весь интерфейс по вертикали (ревью В2, 29.09): фишки и строка цели
      // сверху — от края до низа строки цели, плюс нижняя панель. ≤ 30 %.
      final double ui = goal.bottom + dock.height;
      expect(ui / portrait.height, lessThanOrEqualTo(0.30),
          reason: 'сверху ${goal.bottom}, снизу ${dock.height}');
      // Сверху полосы нет: сцена начинается у верхнего края, показатели
      // лежат на ней.
      expect(scene.top, lessThanOrEqualTo(0.5));
      expect(scene.bottom, closeTo(dock.top, 0.5));
      for (final String k in <String>[
        'hud:coins',
        'hud:saved',
        'hud:energy',
        'hud:happiness',
        'room:help',
        'room:menu',
      ]) {
        final Rect r = tester.getRect(find.byKey(ValueKey<String>(k)));
        expect(scene.contains(r.center), isTrue, reason: '$k поверх сцены');
        expect(r.height, greaterThanOrEqualTo(48), reason: k);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('альбомная 640×360 ×$scale: боковой столбец ≤ 30 %',
        (WidgetTester tester) async {
      await tester.runAsync(() async {
        await pumpWorldScreen(tester, const RoomScreen(),
            world: _living(worldKinds.last), textScale: scale, size: landscape);
      });
      await _settle(tester);
      final Rect side =
          tester.getRect(find.byKey(const ValueKey<String>('room:side')));
      expect(side.width / landscape.width, lessThanOrEqualTo(0.30));
      final Rect scene = tester.getRect(find.byType(RoomScene));
      expect(scene.top, lessThanOrEqualTo(0.5), reason: 'без полосы сверху');
      expect(
          scene.contains(tester
              .getRect(find.byKey(const ValueKey<String>('hud:coins')))
              .center),
          isTrue);
      expect(tester.takeException(), isNull);
    });
  }
}
