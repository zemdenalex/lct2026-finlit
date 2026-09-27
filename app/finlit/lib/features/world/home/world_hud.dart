import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../domain/world/contract.dart';
import '../world_layout.dart';

/// Верхняя строка ресурсов нового мира: 💰 доступно · 🐷 накоплено ·
/// ⚡ полоса + число · 😊 полоса + число + лицо.
///
/// 🔴 Цвет не единственный сигнал (ТЗ 3.6.5): у каждого ресурса иконка,
/// число и подпись для озвучки. Шрифт HUD — обычный, не пиксельный
/// (`docs/game/screen-home-room.md`, «Не делать»).
///
/// Переиспользуется экранами потока B: `WorldHud(snapshot: …)`.
/// Тап по ресурсу — короткая подсказка, что это такое.
class WorldHud extends StatelessWidget {
  const WorldHud({super.key, required this.snapshot, this.trailing});

  final ResourceSnapshot snapshot;

  /// Что поставить справа от денег (например, кнопку «?»).
  final Widget? trailing;

  /// Верх шкалы ⚡ (контракт: 0..14).
  static const double energyMax = 14;

  /// ⚡ дробная с шагом 0,5 — «7» или «7,5».
  static String energyText(double e) {
    final double r = (e * 2).round() / 2;
    return r == r.roundToDouble()
        ? r.toInt().toString()
        : r.toStringAsFixed(1).replaceAll('.', ',');
  }

  /// Лицо 😊 — третий сигнал рядом с числом и полосой.
  static String faceOf(int happiness) => happiness < 35
      ? '😟'
      : happiness < 65
          ? '🙂'
          : '😄';

  static void _hint(BuildContext context, String title, String text) {
    showDialog<void>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(c).pop(),
              child: const Text('Понятно')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ResourceSnapshot s = snapshot;
    final String energy = energyText(s.energy);
    final Widget coins = _Cell(
      key: const ValueKey<String>('hud:coins'),
      icon: '💰',
      value: '${s.available}',
      caption: 'есть',
      semantic: 'Монет доступно: ${s.available}',
      onTap: () => _hint(
          context,
          '💰 Монеты',
          'Сколько можно тратить сейчас: НУЖНО, ХОЧУ, заработок '
              'и неразложенные карманные. Копилка сюда не входит.'),
    );
    final Widget saved = _Cell(
      key: const ValueKey<String>('hud:saved'),
      icon: '🐷',
      value: '${s.saved}',
      caption: 'в копилке',
      semantic: 'Накоплено на цель: ${s.saved}',
      onTap: () => _hint(
          context,
          '🐷 Копилка',
          'Сколько накоплено на цель. Эти монеты не тратятся '
              'на покупки — только на цель.'),
    );
    final Widget energyMeter = _Meter(
      key: const ValueKey<String>('hud:energy'),
      icon: '⚡',
      fill: (s.energy / energyMax).clamp(0.0, 1.0),
      color: AppColors.coinDeep,
      value: energy,
      semantic: 'Энергия: $energy из 14',
      onTap: () => _hint(
          context,
          '⚡ Энергия',
          'Силы на неделю. Работа и отдых тратят энергию. '
              'Кончилась — неделя закончилась. Лечь спать '
              'пораньше — бонус к настроению.'),
    );
    final Widget happinessMeter = _Meter(
      key: const ValueKey<String>('hud:happiness'),
      icon: '😊',
      fill: (s.happiness / 100).clamp(0.0, 1.0),
      color: AppColors.needs,
      value: '${s.happiness} ${faceOf(s.happiness)}',
      semantic: 'Настроение: ${s.happiness} из 100',
      onTap: () => _hint(
          context,
          '😊 Настроение',
          'Как чувствует себя Финни, от 0 до 100. Отдых, '
              'питомцы, вкусная еда и новые вещи радуют. '
              'С хорошим настроением работа даётся легче.'),
    );
    // Альбомная — основная (world_layout.dart): одна строка, чтобы сцене
    // осталась высота. Портрет — две строки, как раньше.
    final Widget content = WorldLayout.isLandscape(context)
        ? Row(
            children: <Widget>[
              Expanded(flex: 3, child: coins),
              Expanded(flex: 3, child: saved),
              Expanded(flex: 4, child: energyMeter),
              const SizedBox(width: Gap.sm),
              Expanded(flex: 4, child: happinessMeter),
              if (trailing != null) trailing!,
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(child: coins),
                  Expanded(child: saved),
                  if (trailing != null) trailing!,
                ],
              ),
              Row(
                children: <Widget>[
                  Expanded(child: energyMeter),
                  const SizedBox(width: Gap.sm),
                  Expanded(child: happinessMeter),
                ],
              ),
            ],
          );
    return Material(
      color: AppColors.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.sm, Gap.xs, Gap.sm, Gap.xs),
        child: content,
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    super.key,
    required this.icon,
    required this.value,
    required this.caption,
    required this.semantic,
    required this.onTap,
  });

  final String icon;
  final String value;
  final String caption;
  final String semantic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: semantic,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(Radii.chip),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: <Widget>[
                    Text(icon, style: const TextStyle(fontSize: 18)),
                    const SizedBox(width: Gap.xs),
                    Text(value, style: AppType.number(18)),
                    const SizedBox(width: Gap.xs),
                    Text(caption,
                        style: const TextStyle(
                            fontSize: 13, color: AppColors.inkSoft)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

class _Meter extends StatelessWidget {
  const _Meter({
    super.key,
    required this.icon,
    required this.fill,
    required this.color,
    required this.value,
    required this.semantic,
    required this.onTap,
  });

  final String icon;
  final double fill;
  final Color color;
  final String value;
  final String semantic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: semantic,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(Radii.chip),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: <Widget>[
                Text(icon, style: const TextStyle(fontSize: 16)),
                const SizedBox(width: Gap.xs),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: fill,
                      minHeight: 8,
                      color: color,
                      backgroundColor: AppColors.grid,
                    ),
                  ),
                ),
                const SizedBox(width: Gap.xs),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 76),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(value, style: AppType.number(15)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
