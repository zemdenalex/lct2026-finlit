import 'package:flutter/material.dart';

import '../world_stub.dart';

/// Копилка. Заглушка — карточка B4.
class PiggyScreen extends StatelessWidget {
  const PiggyScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const WorldStubScreen(title: 'Копилка', card: 'B4');
}
