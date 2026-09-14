import 'package:finlit/features/shell/home_shell.dart';
import 'package:finlit/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Smoke test for the app shell.
///
/// Deliberately tests only what the ТЗ cannot overturn: that the app builds its
/// widget tree, that onboarding leads to the shell, and that the tabs switch.
/// No assertions about content, wording or mechanics — those are hostage to the
/// ТЗ and a test that pins them would have to be deleted on 15.09.
///
/// The point of having it at all: CI needs something that fails when the shell
/// breaks. `flutter analyze` does not catch a widget tree that throws on build.
void main() {
  testWidgets('onboarding leads to the shell and tabs switch', (tester) async {
    await tester.pumpWidget(const FinlitApp());

    expect(find.text('Финансовая грамотность'), findsOneWidget);
    expect(find.byType(HomeShell), findsNothing);

    await tester.tap(find.widgetWithText(FilledButton, 'Дальше'));
    await tester.pumpAndSettle();

    expect(find.byType(HomeShell), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(3));
    // The first tab's title is in the AppBar.
    expect(find.widgetWithText(AppBar, 'Цель'), findsOneWidget);

    await tester.tap(find.text('Прогресс').last);
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Прогресс'), findsOneWidget);
  });
}
