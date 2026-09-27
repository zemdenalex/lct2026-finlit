import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'app_state.dart';
import 'core/speaker.dart';
import 'data/onboarding_store.dart';
import 'data/storage.dart';
import 'domain/world/contract.dart';
import 'domain/world/fake_world.dart';
import 'features/world/world_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(fontLicenses);
  final Storage storage = await openDefaultStorage();
  // Новый мир (поток B): пока FakeWorld. Онбординг продолжается после
  // перезапуска (A14); сброс стирает сохранённый прогресс.
  final OnboardingSave saveOnboarding = saveOnboardingTo(storage);
  final World world = FakeWorld(
    onboarding: await loadOnboarding(storage),
    saveOnboarding: saveOnboarding,
  );
  runApp(
    MultiProvider(
      providers: <ChangeNotifierProvider<ChangeNotifier>>[
        ChangeNotifierProvider<AppState>(create: (_) => AppState(storage)),
        ChangeNotifierProvider<WorldState>(
          create: (_) => WorldState.persistent(
            world,
            freshWorld: () => FakeWorld(saveOnboarding: saveOnboarding),
            onReset: () => clearOnboarding(storage),
          ),
        ),
      ],
      child: const FinniApp(),
    ),
  );

  // 🔴 Проверка голоса идёт ПОСЛЕ первого кадра и без ожидания.
  //
  // Раньше здесь стоял `await Speaker.instance.prepare()` до `runApp`, то есть
  // до четырёх последовательных обращений к системному синтезатору Android
  // через канал платформы — и всё это время на экране не было вообще ничего.
  // §3.4.5 отводит на холодный старт пять секунд, и тратить их на
  // необязательную подсистему нельзя: если русского голоса на устройстве нет,
  // приложение просто не предложит озвучку, и ни один экран от этого
  // не ломается (§3.1.5 — основной цикл работает без сети).
  //
  // Доступность наблюдаемая, поэтому экран настроек покажет озвучку сам,
  // как только ответ придёт.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(Speaker.instance.prepare());
  });
}

/// Лицензии шрифтов для экрана «Настройки → Лицензии».
///
/// Пакеты Dart Flutter регистрирует сам, а шрифты — это ассеты, о которых он
/// не знает. OFL 1.1 требует, чтобы текст лицензии шёл вместе со шрифтом,
/// поэтому оба файла лежат в сборке и читаются только когда экран открыт.
Stream<LicenseEntry> fontLicenses() async* {
  for (final (String family, String file) in <(String, String)>[
    ('Onest', 'assets/fonts/OFL-Onest.txt'),
    ('Unbounded', 'assets/fonts/OFL-Unbounded.txt'),
  ]) {
    yield LicenseEntryWithLineBreaks(
        <String>[family], await rootBundle.loadString(file));
  }
}
