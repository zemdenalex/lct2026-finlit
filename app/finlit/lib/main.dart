import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'app_state.dart';
import 'core/speaker.dart';
import 'data/storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final Storage storage = await FileStorage.open();
  runApp(
    ChangeNotifierProvider<AppState>(
      create: (_) => AppState(storage),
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
