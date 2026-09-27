import 'package:flutter/material.dart';

import '../world_stub.dart';

/// Финни переезжает. Заглушка — карточка B1.
class WorldOnboardingScreen extends StatelessWidget {
  const WorldOnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const WorldStubScreen(title: 'Финни переезжает', card: 'B1');
}
