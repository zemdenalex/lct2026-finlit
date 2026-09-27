import 'package:flutter/material.dart';

import '../world_stub.dart';

/// Город. Заглушка — карточка B3.
class CityScreen extends StatelessWidget {
  const CityScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const WorldStubScreen(title: 'Город', card: 'B3');
}
