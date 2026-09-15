import 'package:finlit/app_state.dart';
import 'package:finlit/core/theme.dart';
import 'package:finlit/data/storage.dart';
import 'package:finlit/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

Widget wrap(AppState app, Widget child) =>
    ChangeNotifierProvider<AppState>.value(
      value: app,
      child: MaterialApp(theme: buildAppTheme(), home: child),
    );

void tallScreen(WidgetTester tester, {double width = 400}) {
  tester.view.physicalSize = Size(width, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('§3.6.7 звуки и анимации выключаются и переживают перезапуск', (
    WidgetTester tester,
  ) async {
    tallScreen(tester);
    final MemoryStorage storage = MemoryStorage();
    final AppState app = AppState(storage);
    await app.boot();

    await tester.pumpWidget(wrap(app, const SettingsScreen()));
    await tester.pumpAndSettle();

    expect(app.game.profile.settings.soundOn, isTrue);
    await tester.tap(find.text('Звуки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Анимации'));
    await tester.pumpAndSettle();

    expect(app.game.profile.settings.soundOn, isFalse);
    expect(app.game.profile.settings.animationsOn, isFalse);

    // «Сохраняются» — значит, переживают перезапуск, а не только setState.
    final AppState again = AppState(storage);
    await again.boot();
    expect(again.game.profile.settings.soundOn, isFalse);
    expect(again.game.profile.settings.animationsOn, isFalse);
  });

  testWidgets('«Читать вслух» переключается и подписан честно', (
    WidgetTester tester,
  ) async {
    tallScreen(tester);
    final AppState app = AppState(MemoryStorage());
    await app.boot();

    await tester.pumpWidget(wrap(app, const SettingsScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Читать вслух'));
    await tester.pumpAndSettle();
    expect(app.game.profile.settings.readAloud, isTrue);

    expect(
      find.textContaining('Озвучиваются ключевые объяснения'),
      findsOneWidget,
      reason: 'подпись не должна обещать озвучку всего текста',
    );
  });

  testWidgets('§3.6 «Числа покрупнее» предупреждают диалогом', (
    WidgetTester tester,
  ) async {
    tallScreen(tester);
    final AppState app = AppState(MemoryStorage());
    await app.boot();
    final int pocketBefore = app.content.economy.pocketMoney;

    await tester.pumpWidget(wrap(app, const SettingsScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Числа покрупнее'));
    await tester.pumpAndSettle();
    expect(find.text('Включить крупные числа?'), findsOneWidget);

    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(app.game.profile.settings.bigNumbers, isFalse,
        reason: 'отмена не меняет масштаб экономики');

    await tester.tap(find.text('Числа покрупнее'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Продолжить'));
    await tester.pumpAndSettle();

    expect(app.game.profile.settings.bigNumbers, isTrue);
    expect(app.content.economy.pocketMoney, greaterThan(pocketBefore),
        reason: 'переключатель меняет scale и перезагружает игровые числа');
  });

  testWidgets('§3.5 возрастная маркировка и данные только на устройстве', (
    WidgetTester tester,
  ) async {
    tallScreen(tester);
    final AppState app = AppState(MemoryStorage());
    await app.boot();

    await tester.pumpWidget(wrap(app, const SettingsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Возрастная маркировка 0+'), findsOneWidget);
    expect(find.text('Данные только на устройстве'), findsOneWidget);
    expect(
        find.text('Финни, версия ${SettingsScreen.version}'), findsOneWidget);
  });

  testWidgets('§3.6.4 не переполняется при 360 dp и увеличенном шрифте', (
    WidgetTester tester,
  ) async {
    tallScreen(tester, width: 360);
    final AppState app = AppState(MemoryStorage());
    await app.boot();

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const SettingsScreen(),
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
