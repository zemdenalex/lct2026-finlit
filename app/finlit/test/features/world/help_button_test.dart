import 'package:finlit/domain/world/contract.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';
import '../../support/world_screens.dart';

bool _isHelp(Widget w) =>
    w.key is ValueKey<String> &&
    (w.key! as ValueKey<String>).value.endsWith(':help');

/// ТЗ 2.5.1.3: на каждом экране мира есть «?», и он открывает подсказку.
///
/// Ловит: новый экран без «?» — так было с S15 «Настройки», добавленным
/// 28.09 без подсказки (на старом коде тест падал на S15 и на S0, где
/// кнопка была значком Material без ключа).
void main() {
  setUp(rootBundle.clear);

  forEachWorld((WorldKind kind) {
    for (final MapEntry<String, (Widget, World Function())> s
        in worldScreens(kind).entries) {
      testWidgets('${s.key}: «?» есть и открывает подсказку',
          (WidgetTester tester) async {
        await pumpListedScreen(tester, s.key, s.value, size: landscape);
        final Finder help = find.byWidgetPredicate(_isHelp);
        expect(help, findsOneWidget);
        await tester.tap(help);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        // S0 — лист с подсказкой к текущему шагу, остальные — диалог.
        expect(
            find.byType(AlertDialog).evaluate().length +
                find.byType(BottomSheet).evaluate().length,
            1);
      });
    }
  });
}
