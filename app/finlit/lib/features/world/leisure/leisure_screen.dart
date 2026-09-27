import 'package:flutter/material.dart';

import '../world_stub.dart';

/// Досуг. Заглушка — карточка B8.
class LeisureScreen extends StatelessWidget {
  const LeisureScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const WorldStubScreen(title: 'Досуг', card: 'B8');
}
