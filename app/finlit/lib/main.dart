import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'app_state.dart';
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
}
