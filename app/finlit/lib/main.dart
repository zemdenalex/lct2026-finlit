import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'app_state.dart';
import 'core/speaker.dart';
import 'data/storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final Storage storage = await FileStorage.open();
  // Проверяем наличие русского голоса один раз на старте. Если его нет,
  // приложение просто не предложит озвучку — ни один экран от этого
  // не ломается (§3.1.5: основной цикл работает без сети).
  await Speaker.instance.prepare();
  runApp(
    ChangeNotifierProvider<AppState>(
      create: (_) => AppState(storage),
      child: const FinniApp(),
    ),
  );
}
