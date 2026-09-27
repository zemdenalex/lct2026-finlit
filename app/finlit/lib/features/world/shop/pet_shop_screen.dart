import 'package:flutter/material.dart';

import '../world_stub.dart';

/// Зоомагазин. Заглушка — карточка B4.
class PetShopScreen extends StatelessWidget {
  const PetShopScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const WorldStubScreen(title: 'Зоомагазин', card: 'B4');
}
