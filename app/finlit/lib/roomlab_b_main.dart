import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/world_theme.dart';
import 'data/storage.dart';
import 'roomlab_b/room_lab_screen.dart';

/// Entry point of the room-lab B demo (not the game):
/// `flutter build web -t lib/roomlab_b_main.dart`.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final Storage storage = await openDefaultStorage();
  runApp(MaterialApp(
    title: 'Финни — комната B',
    debugShowCheckedModeBanner: false,
    theme: buildWorldTheme(),
    locale: const Locale('ru'),
    supportedLocales: const <Locale>[Locale('ru')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: RoomLabScreen(storage: storage),
  ));
}
