import 'package:flutter/material.dart';

import '../../../core/icons.dart';
import '../../../core/theme.dart';
import '../../../core/world_theme.dart';
import '../../../domain/world/contract.dart';
import '../world_layout.dart';

/// Верхняя строка ресурсов нового мира: 💰 доступно · 🐷 накоплено ·
/// ⚡ полоса + число · 😊 полоса + число + лицо.
///
/// 🔴 Цвет не единственный сигнал (ТЗ 3.6.5): у каждого ресурса иконка,
/// число и подпись для озвучки. Иконки векторные (`Pic`), не эмодзи: эмодзи
/// на Android 8 и в браузере рисуются системным шрифтом по-разному
/// (`docs/design-system.md` §5). Шрифт HUD — обычный, не пиксельный
/// (`docs/game/screen-home-room.md`, «Не делать»).
///
/// Переиспользуется экранами потока B: `WorldHud(snapshot: …)`.
/// Тап по ресурсу — короткая подсказка, что это такое.
class WorldHud extends StatelessWidget {
  const WorldHud({super.key, required this.snapshot, this.trailing});

  final ResourceSnapshot snapshot;

  /// Что поставить справа от денег (например, кнопку «?»).
  final Widget? trailing;

  /// Высота HUD в альбомной — как прежние 48 dp ячеек с полями по 4.
  static const double landscapeHeight = 56;

  /// Верх шкалы ⚡ (контракт: 0..14).
  static const double energyMax = 14;

  /// ⚡ дробная с шагом 0,5 — «7» или «7,5».
  static String energyText(double e) {
    final double r = (e * 2).round() / 2;
    return r == r.roundToDouble()
        ? r.toInt().toString()
        : r.toStringAsFixed(1).replaceAll('.', ',');
  }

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
      icon: Pic.coin,
      iconColor: WorldColors.gold,
      value: '${s.available}',
      caption: 'есть',
      semantic: 'Монет доступно: ${s.available}',
      onTap: () => _hint(
          context,
          'Монеты',
          'Сколько можно тратить сейчас: НУЖНО, ХОЧУ, заработок '
              'и неразложенные карманные. Копилка сюда не входит.'),
    );
    final Widget saved = _Cell(
      key: const ValueKey<String>('hud:saved'),
      icon: Pic.jar,
      iconColor: WorldColors.needs,
      value: '${s.saved}',
      caption: 'в копилке',
      semantic: 'Накоплено на цель: ${s.saved}',
      onTap: () => _hint(
          context,
          'Копилка',
          'Сколько накоплено на цель. Эти монеты не тратятся '
              'на покупки — только на цель.'),
    );
    final Widget energyMeter = _Meter(
      key: const ValueKey<String>('hud:energy'),
      icon: Pic.spark,
      iconColor: WorldColors.energy,
      fill: (s.energy / energyMax).clamp(0.0, 1.0),
      color: WorldColors.energy,
      value: energy,
      semantic: 'Энергия: $energy из 14',
      onTap: () => _hint(
          context,
          'Энергия',
          'Силы на неделю. Работа и отдых тратят энергию. '
              'Кончилась — неделя закончилась. Лечь спать '
              'пораньше — бонус к настроению.'),
    );
    final Widget happinessMeter = _Meter(
      key: const ValueKey<String>('hud:happiness'),
      icon: Pic.smile,
      iconColor: WorldColors.mood,
      fill: (s.happiness / 100).clamp(0.0, 1.0),
      color: WorldColors.mood,
      value: '${s.happiness}',
      semantic: 'Настроение: ${s.happiness} из 100',
      onTap: () => _hint(
          context,
          'Настроение',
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
    // Альбомная: высота строки — ровно 56 dp с любым [trailing] (кнопка ⚙
    // в комнате — 56 dp), без вертикальных полей: иначе HUD растёт, и
    // комнате под ним не хватает высоты на масштаб ×2.
    return Material(
      color: WorldColors.panel,
      child: Padding(
        padding: WorldLayout.isLandscape(context)
            ? const EdgeInsets.symmetric(horizontal: Gap.sm)
            : const EdgeInsets.fromLTRB(Gap.sm, Gap.xs, Gap.sm, Gap.xs),
        child: WorldLayout.isLandscape(context)
            ? ConstrainedBox(
                constraints: const BoxConstraints(minHeight: landscapeHeight),
                child: content)
            : content,
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.caption,
    required this.semantic,
    required this.onTap,
  });

  final Pic icon;
  final Color iconColor;
  final String value;
  final String caption;
  final String semantic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: semantic,
        excludeSemantics: true,
        onTap:
            onTap, // иначе excludeSemantics отсекает касание: TalkBack не нажмёт
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(Radii.chip),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Container(
              alignment: Alignment.centerLeft,
              // Зазор до соседней ячейки: подпись «есть» не упирается
              // в значок копилки.
              padding: const EdgeInsets.only(right: Gap.sm),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: <Widget>[
                    Pictogram(icon, size: 20, color: iconColor),
                    const SizedBox(width: Gap.xs),
                    Text(value,
                        style: AppType.number(18, color: WorldColors.text)),
                    const SizedBox(width: Gap.xs),
                    Text(caption,
                        style: const TextStyle(
                            fontSize: 15, color: WorldColors.textSoft)),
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
    required this.iconColor,
    required this.fill,
    required this.color,
    required this.value,
    required this.semantic,
    required this.onTap,
  });

  final Pic icon;
  final Color iconColor;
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
        onTap:
            onTap, // иначе excludeSemantics отсекает касание: TalkBack не нажмёт
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(Radii.chip),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: <Widget>[
                Pictogram(icon, size: 18, color: iconColor),
                const SizedBox(width: Gap.xs),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: fill,
                      minHeight: 8,
                      color: color,
                      backgroundColor: WorldColors.raised,
                    ),
                  ),
                ),
                const SizedBox(width: Gap.xs),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 76),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(value,
                        style: AppType.number(15, color: WorldColors.text)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
