import 'package:finlit/core/art/sprite_anim.dart';
import 'package:finlit/features/world/city/city_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';
import '../../support/world_screens.dart';

/// Финни в городе идёт кадрами ходьбы и смотрит, куда идёт (finni 20.10:
/// «ходьба кадрами, не скольжение; на повороте спрайт зеркалится»).
///
/// Защищает: джойстик ведёт — кадры ходьбы ([SpriteAnim]) и лицом по ходу
/// (влево — отражён, вправо — нет); упёрся в край поля — стоит, а не шагает
/// на месте.
/// Уронит: «идёт» по флагу отведённой ручки, а не по сдвигу; отражение не
/// по направлению. Почему не ловят city_walk*: они проверяют, где ноги, а не
/// какой кадр и куда смотрит.
void main() {
  setUp(rootBundle.clear);

  Future<void> pumpCity(WidgetTester tester) async {
    await tester.runAsync(() async {
      await pumpWorldScreen(tester, const CityScreen(),
          world: livingWorld(worldKinds.last), size: landscape);
      for (int i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
        await tester.pump();
      }
    });
    await tester.pump();
  }

  final Finder finni = find.byKey(const ValueKey<String>('city:finni'));
  final Finder stick = find.byKey(const ValueKey<String>('city:joystick'));

  bool walking(WidgetTester tester) => find
      .descendant(of: finni, matching: find.byType(SpriteAnim))
      .evaluate()
      .isNotEmpty;

  bool facesLeft(WidgetTester tester) => tester
      .widget<Transform>(find
          .descendant(of: finni, matching: find.byType(Transform))
          .first)
      .transform
      .storage[0] <
      0;

  testWidgets('джойстик: кадры ходьбы, лицом по ходу; упёрся — стоит',
      (WidgetTester tester) async {
    await pumpCity(tester);
    final TestGesture g = await tester.startGesture(tester.getCenter(stick));
    await g.moveBy(const Offset(20, 0));
    await g.moveBy(const Offset(28, 0));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 20));
    expect(walking(tester), isTrue, reason: 'идёт вправо — кадры ходьбы');
    expect(facesLeft(tester), isFalse, reason: 'вправо — не отражён');

    // Разворот влево и до упора в левый угол поля.
    await g.moveBy(const Offset(-96, 0));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 20));
    expect(walking(tester), isTrue);
    expect(facesLeft(tester), isTrue, reason: 'влево — отражён');
    for (int t = 0; t < 5000; t += 20) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(walking(tester), isFalse,
        reason: 'упёрся в край — стоит, а не шагает на месте');
    await g.up();
    await tester.pump();
  });
}
