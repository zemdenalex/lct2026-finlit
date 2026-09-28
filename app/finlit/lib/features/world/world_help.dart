import 'package:flutter/material.dart';

import '../../core/world_theme.dart';

/// Подсказка «Что здесь?» (ТЗ 2.5.1.3) — одна на все экраны мира.
void showHelp(BuildContext context, String title, String text) {
  showDialog<void>(
    context: context,
    builder: (BuildContext c) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Text(text,
            style: const TextStyle(
                fontSize: 18, height: 1.3, color: WorldColors.text)),
      ),
      actions: <Widget>[
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.of(c).pop(),
          child: const Text('Понятно'),
        ),
      ],
    ),
  );
}

/// Кнопка «?» в шапке экрана мира. Ключ — `<id>:help`.
class HelpButton extends StatelessWidget {
  const HelpButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Что здесь?',
        onPressed: onPressed,
        icon: const Text('?',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      );
}
