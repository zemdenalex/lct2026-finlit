import 'package:flutter/material.dart';

import '../../theme.dart';

/// Bottom-navigation shell — three PLACEHOLDER destinations.
///
/// The tab names come from the loop the call settled on
/// (цель → план → события → прогресс → рефлексия) and are provisional: the ТЗ
/// may rename or reshape them. Each destination is an empty placeholder on
/// purpose — real screens are hostage to the ТЗ, the shell is not.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _destinations = <_Destination>[
    _Destination(
      label: 'Цель',
      icon: Icons.flag_outlined,
      selectedIcon: Icons.flag,
      note:
          'Что копим и насколько близко. Карта цели с «туманом» вместо шагов.',
    ),
    _Destination(
      label: 'Город',
      icon: Icons.map_outlined,
      selectedIcon: Icons.map,
      note: 'Куда пойти: магазин, дом, развлечения. Выбор, а не автоматика.',
    ),
    _Destination(
      label: 'Прогресс',
      icon: Icons.insights_outlined,
      selectedIcon: Icons.insights,
      note: 'Что получилось, что сбило. Здесь же считается «скор успеха».',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final destination = _destinations[_index];

    return Scaffold(
      appBar: AppBar(title: Text(destination.label)),
      body: _Placeholder(note: destination.note),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (int i) => setState(() => _index = i),
        destinations: <Widget>[
          for (final d in _destinations)
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selectedIcon),
              label: d.label,
            ),
        ],
      ),
    );
  }
}

class _Destination {
  const _Destination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.note,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String note;
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.note});

  final String note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              Icons.construction_outlined,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              note,
              style: theme.textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Экран появится после ТЗ',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
