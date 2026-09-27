import 'package:flutter/material.dart';

import '../world_stub.dart';

/// Магазин. Заглушка — карточка B4.
class WorldShopScreen extends StatelessWidget {
  const WorldShopScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const WorldStubScreen(title: 'Магазин', card: 'B4');
}
