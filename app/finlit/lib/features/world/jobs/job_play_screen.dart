import 'package:flutter/material.dart';

import '../world_stub.dart';

/// Смена. Заглушка — карточка B6.
class JobPlayScreen extends StatelessWidget {
  const JobPlayScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const WorldStubScreen(title: 'Смена', card: 'B6');
}
