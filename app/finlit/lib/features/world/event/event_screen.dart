import 'package:flutter/material.dart';

import '../world_stub.dart';

/// Событие. Заглушка — карточка B8.
class EventScreen extends StatelessWidget {
  const EventScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const WorldStubScreen(title: 'Событие', card: 'B8');
}
