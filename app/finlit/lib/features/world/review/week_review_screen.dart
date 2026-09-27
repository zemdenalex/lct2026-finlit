import 'package:flutter/material.dart';

import '../world_stub.dart';

/// Итоги недели. Заглушка — карточка B8.
class WeekReviewScreen extends StatelessWidget {
  const WeekReviewScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const WorldStubScreen(title: 'Итоги недели', card: 'B8');
}
