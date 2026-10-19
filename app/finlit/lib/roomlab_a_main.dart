import 'package:flutter/material.dart';

import 'data/storage.dart';
import 'roomlab/roomlab_screen.dart';

/// Entry point of room-lab A (isometric room demo). Not the game:
/// `flutter build web -t lib/roomlab_a_main.dart`.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final Storage storage = await openDefaultStorage();
  runApp(RoomLabApp(storage: storage));
}

class RoomLabApp extends StatelessWidget {
  const RoomLabApp({super.key, required this.storage});

  final Storage storage;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Комната (демо A)',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Onest', brightness: Brightness.dark, useMaterial3: true),
        home: RoomLabScreen(storage: storage),
      );
}
