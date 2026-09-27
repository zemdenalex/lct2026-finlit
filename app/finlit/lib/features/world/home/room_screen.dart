import 'package:flutter/material.dart';

import '../world_stub.dart';

/// Комната. Заглушка — карточка B2.
class RoomScreen extends StatelessWidget {
  const RoomScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const WorldStubScreen(title: 'Комната', card: 'B2');
}
