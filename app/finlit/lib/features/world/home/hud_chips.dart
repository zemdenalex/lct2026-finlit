import 'package:flutter/material.dart';

import '../../../core/icons.dart';
import '../../../core/theme.dart';
import '../../../core/world_theme.dart';
import '../../../domain/world/contract.dart';
import 'world_hud.dart';

/// Показатели поверх сцены (комнаты, города): 💰 · 🐷 · ⚡ · 😊 — фишками на
/// сплошной подложке, а не отдельной полосой интерфейса. Денис, 29.09
/// (вариант В): «монеты, энергию и счастье лучше сделать поверх комнаты и
/// других фонов, просто более выделяющимися».
///
/// Те же ключи (`hud:coins` …), подписи для TalkBack и подсказки по тапу,
/// что у полосы [WorldHud]: у ребёнка один язык показателей на всех экранах.
/// Цвет не единственный сигнал (ТЗ 3.6.5): значок, число и подпись.
///
/// [trailing] — кнопки справа в первом ряду («?», ⋮); они тоже на подложке.
class HudChips extends StatelessWidget {
  const HudChips(
      {super.key,
      required this.snapshot,
      this.trailing,
      this.name,
      this.leading,
      this.dense = false});

  /// Узкий столбец (город в альбомной): без полосок у ⚡ и 😊, кнопки
  /// справа — во втором ряду, чтобы фишки вставали в два ряда.
  final bool dense;

  /// Кнопка слева в первом ряду («Назад» в городе) — на той же подложке.
  final Widget? leading;

  final ResourceSnapshot snapshot;
  final List<Widget>? trailing;

  /// Имя Финни табличкой во втором ряду (ТЗ 2.5.2.2) — в комнате, где
  /// табличка сцены легла бы под показатели. null — без таблички.
  final String? name;

  @override
  Widget build(BuildContext context) {
    final ResourceSnapshot s = snapshot;
    final String energy = WorldHud.energyText(s.energy);
    final List<Widget> chips = <Widget>[
      HudChip(
        key: const ValueKey<String>('hud:coins'),
        icon: Pic.coin,
        iconColor: WorldColors.gold,
        value: '${s.available}',
        semantic: 'Монет доступно: ${s.available}',
        onTap: () => WorldHud.hintCoins(context),
        dense: dense,
      ),
      HudChip(
        key: const ValueKey<String>('hud:saved'),
        icon: Pic.jar,
        iconColor: WorldColors.needs,
        value: '${s.saved}',
        semantic: 'Накоплено на цель: ${s.saved}',
        onTap: () => WorldHud.hintSaved(context),
        dense: dense,
      ),
      HudChip(
        key: const ValueKey<String>('hud:energy'),
        icon: Pic.spark,
        iconColor: WorldColors.energy,
        value: energy,
        fill: dense ? null : (s.energy / WorldHud.energyMax).clamp(0.0, 1.0),
        semantic: 'Энергия: $energy из 14',
        onTap: () => WorldHud.hintEnergy(context),
        dense: dense,
      ),
      HudChip(
        key: const ValueKey<String>('hud:happiness'),
        icon: Pic.smile,
        iconColor: WorldColors.mood,
        value: '${s.happiness}',
        fill: dense ? null : (s.happiness / 100).clamp(0.0, 1.0),
        semantic: 'Настроение: ${s.happiness} из 100',
        onTap: () => WorldHud.hintMood(context),
        dense: dense,
      ),
    ];
    // Два ряда: деньги и кнопки справа, под ними силы и настроение. Ряд
    // переносит фишки, только если не влезают (крупный шрифт, узкий экран).
    const double gap = Gap.xs + 2;
    // Без кнопок и имени (поверх карты города) — одним рядом, переносится
    // только при нехватке места.
    if (leading == null && trailing == null && name == null) {
      return Wrap(spacing: gap, runSpacing: gap, children: chips);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (leading case final Widget l) ...<Widget>[
              HudBacking(child: l),
              const SizedBox(width: gap),
            ],
            Expanded(
              child: Wrap(
                  spacing: gap, runSpacing: gap, children: chips.sublist(0, 2)),
            ),
            if (trailing != null && !dense)
              for (final Widget t in trailing!) ...<Widget>[
                const SizedBox(width: gap),
                HudBacking(child: t),
              ],
          ],
        ),
        const SizedBox(height: gap),
        Wrap(spacing: gap, runSpacing: gap, children: <Widget>[
          ...chips.sublist(2),
          if (dense && trailing != null)
            for (final Widget t in trailing!) HudBacking(child: t),
          if (name case final String n when n.isNotEmpty) HudNamePlate(name: n),
        ]),
      ],
    );
  }
}

/// Имя Финни табличкой на той же подложке (ТЗ 2.5.2.2). TalkBack его не
/// читает второй раз: имя уже в подписи самого Финни.
class HudNamePlate extends StatelessWidget {
  const HudNamePlate({super.key, required this.name, this.maxWidth});

  final String name;

  /// Не шире — длинное имя (до 16 знаков) ужимается, а не режется.
  final double? maxWidth;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: HudBacking(
          child: ConstrainedBox(
            key: const ValueKey<String>('room:name'),
            constraints: BoxConstraints(
                minHeight: 48, maxWidth: maxWidth ?? double.infinity),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(name,
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: WorldColors.text)),
              ),
            ),
          ),
        ),
      );
}

/// Сплошная подложка фишки: непрозрачная панель с контрастной рамкой и
/// тенью — читается на любом фоне сцены. Радиус из шкалы мира
/// ([WorldRadii.tile]), не «пилюля» (`design-bans.md`).
class HudBacking extends StatelessWidget {
  const HudBacking({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: WorldColors.panel,
        elevation: 3,
        shadowColor: Colors.black,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WorldRadii.tile),
          side: const BorderSide(color: WorldColors.line, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? child : InkWell(onTap: onTap, child: child),
      );
}

/// Одна фишка: значок · число · (для ⚡ и 😊) короткая полоса. Не ниже
/// 48 dp; число не режется и не ужимается.
class HudChip extends StatelessWidget {
  const HudChip({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.semantic,
    required this.onTap,
    this.fill,
    this.dense = false,
  });

  /// Узкий столбец: значок и число мельче, поля уже (не ниже 48 dp).
  final bool dense;

  final Pic icon;
  final Color iconColor;
  final String value;
  final String semantic;
  final VoidCallback onTap;

  /// Доля полосы 0..1 — у ⚡ и 😊; null — без полосы.
  final double? fill;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: semantic,
        excludeSemantics: true,
        onTap: onTap, // иначе excludeSemantics отсекает касание
        child: HudBacking(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding:
                  EdgeInsets.symmetric(horizontal: dense ? Gap.xs + 2 : Gap.sm),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Pictogram(icon, size: dense ? 20 : 24, color: iconColor),
                  SizedBox(width: dense ? Gap.xs : Gap.xs + 2),
                  Text(value,
                      maxLines: 1,
                      softWrap: false,
                      style: AppType.number(dense ? 18 : 20,
                          color: WorldColors.text)),
                  if (fill case final double f) ...<Widget>[
                    const SizedBox(width: Gap.xs + 2),
                    SizedBox(
                      width: 28,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(WorldRadii.tag),
                        child: LinearProgressIndicator(
                          value: f,
                          minHeight: 8,
                          color: iconColor,
                          backgroundColor: WorldColors.raised,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
}
