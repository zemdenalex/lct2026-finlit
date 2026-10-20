import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/features/world/shop/world_shop_screen.dart';
import 'package:finlit/domain/world/world_game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';

/// Настя 20.10: «почему бургер с картошкой нельзя съесть, хотя написано что
/// есть дома? И замени две кнопки "Съесть" и "Готовить дома" на "Купить и
/// съесть"». Числа сборки с днями. Уронит: снова две кнопки, кнопка после
/// сегодняшнего приёма выглядит живой (нажимается или без объяснения).
void main() {
  testWidgets('одна кнопка «Купить и съесть»; после приёма — серая с причиной',
      (WidgetTester tester) async {
    final WorldGame w = contentDayWorld();
    ok(w.startWeek());
    ok(w.plan(needs: w.snapshot.unallocated, wants: 0, goal: 0));
    await tester.runAsync(() async {
      await pumpWorldScreen(tester, const WorldShopScreen(), world: w);
    });
    await tester.pump();

    expect(find.text('Готовить дома'), findsNothing);
    final Finder burger =
        find.byKey(const ValueKey<String>('eat:food_burger'));
    await tester.ensureVisible(burger);
    expect(
        find.descendant(of: burger, matching: find.text('Купить и съесть')),
        findsOneWidget);
    expect(tester.widget<OutlinedButton>(burger).onPressed, isNotNull);

    // Сегодняшний приём съеден — кнопка другого блюда серая и говорит почему.
    ok(w.eat('food_soup'));
    await tester.runAsync(() async {
      await pumpWorldScreen(tester, const WorldShopScreen(), world: w);
    });
    await tester.pump();
    await tester.ensureVisible(burger);
    expect(tester.widget<OutlinedButton>(burger).onPressed, isNull);
    expect(
        find.descendant(of: burger, matching: find.text('Сегодня уже поели')),
        findsOneWidget);
    expect(find.text('Купить и съесть'), findsNothing);
  });
}
