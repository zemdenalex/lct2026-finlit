import 'package:flutter/material.dart';

import '../../../core/icons.dart';
import '../../../core/theme.dart';
import '../../../core/world_theme.dart';
import '../../../domain/world/contract.dart';
import '../home/world_hud.dart';
import 'board/job_offer_card.dart';
import 'mini_games.dart';

/// Карточка смены «проще для 7–11» (фидбек чата задачи [1540], 15.10):
/// варианты Денису, страница `docs/final/job-offer/`. После выбора остаётся
/// один вид, переключатель и остальные удаляются.
enum JobOfferLook {
  /// 0 — как сдано: четыре строки и абзац условий.
  asIs,

  /// A — две крупные цифры: сколько заработаешь и сколько сил уйдёт.
  twoNumbers,

  /// B — было → станет: монеты и силы до и после смены.
  beforeAfter,

  /// C — картинка работы и две цифры под ней.
  picture,
}

/// Вид для страницы вариантов (рендер `tool/render_world_screens_test.dart`,
/// `JOB_LOOK=…`). В приложении — как сдано, пока Денис не выбрал.
JobOfferLook jobOfferLook = JobOfferLook.asIs;

/// Левая часть карточки (числа) в выбранном виде; null — как сдано.
List<Widget>? jobOfferNumbers(
    BuildContext context, JobOffer offer, ResourceSnapshot snap) {
  final String energy = WorldHud.energyText(offer.energyCost);
  switch (jobOfferLook) {
    case JobOfferLook.asIs:
      return null;
    case JobOfferLook.twoNumbers:
      return <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _Tile(
                key: const ValueKey<String>('job:offer:pay'),
                icon: Pic.coin,
                iconColor: WorldColors.gold,
                value: '+${offer.pay}',
                caption: 'заработаешь',
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: _Tile(
                key: const ValueKey<String>('job:offer:energy'),
                icon: Pic.bolt,
                iconColor: WorldColors.energy,
                value: '−$energy',
                caption: 'сил уйдёт',
              ),
            ),
          ],
        ),
        ..._extra(context, offer),
      ];
    case JobOfferLook.beforeAfter:
      return <Widget>[
        Text('После смены', style: _caption(context)),
        const SizedBox(height: Gap.xs),
        _Change(
          key: const ValueKey<String>('job:offer:pay'),
          icon: Pic.coin,
          iconColor: WorldColors.gold,
          from: '${snap.available}',
          to: '${snap.available + offer.pay}',
          word: 'монет',
        ),
        _Change(
          key: const ValueKey<String>('job:offer:energy'),
          icon: Pic.bolt,
          iconColor: WorldColors.energy,
          from: WorldHud.energyText(snap.energy),
          to: WorldHud.energyText(
              (snap.energy - offer.energyCost).clamp(0, double.infinity)),
          word: 'сил',
        ),
        ..._extra(context, offer),
      ];
    case JobOfferLook.picture:
      return <Widget>[
        Center(child: JobPicture(jobId: offer.jobId, size: 112)),
        const SizedBox(height: Gap.sm),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            _Chip(
              key: const ValueKey<String>('job:offer:pay'),
              icon: Pic.coin,
              iconColor: WorldColors.gold,
              value: '+${offer.pay}',
            ),
            const SizedBox(width: Gap.md),
            _Chip(
              key: const ValueKey<String>('job:offer:energy'),
              icon: Pic.bolt,
              iconColor: WorldColors.energy,
              value: '−$energy',
            ),
          ],
        ),
        ..._extra(context, offer),
      ];
  }
}

/// Бонус и смены — одной-двумя короткими строками под числами; ставка,
/// опыт и прочее — в «?».
List<Widget> _extra(BuildContext context, JobOffer offer) => <Widget>[
      const SizedBox(height: Gap.md),
      if (offer.efficiencyBonusMax > 0)
        Row(
          children: <Widget>[
            const Pictogram(Pic.star, size: 24, color: WorldColors.gold),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Text(
                'Постараешься — до +${offer.efficiencyBonusMax} сверху',
                style: gameText(context),
              ),
            ),
          ],
        ),
      const SizedBox(height: Gap.xs),
      Text(
        'Ошибки не уменьшают оплату. Смен на неделе: ${offer.shiftsLeft}',
        style: _caption(context),
      ),
    ];

TextStyle _caption(BuildContext context) =>
    gameText(context).copyWith(fontSize: 15, color: WorldColors.textSoft);

class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.caption,
  });

  final Pic icon;
  final Color iconColor;
  final String value;
  final String caption;

  @override
  Widget build(BuildContext context) => Container(
        padding:
            const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: Gap.md),
        decoration: BoxDecoration(
          color: WorldColors.panel,
          borderRadius: BorderRadius.circular(Radii.chip),
          border: Border.all(color: WorldColors.line, width: 1.5),
        ),
        child: Column(
          children: <Widget>[
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Pictogram(icon, size: 30, color: iconColor),
                  const SizedBox(width: Gap.xs),
                  Text(value,
                      style: AppType.number(36, color: WorldColors.text)),
                ],
              ),
            ),
            const SizedBox(height: Gap.xs),
            Text(caption, style: _caption(context)),
          ],
        ),
      );
}

class _Change extends StatelessWidget {
  const _Change({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.from,
    required this.to,
    required this.word,
  });

  final Pic icon;
  final Color iconColor;
  final String from;
  final String to;
  final String word;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$word: было $from, станет $to',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Gap.xs),
          child: Row(
            children: <Widget>[
              Pictogram(icon, size: 30, color: iconColor),
              const SizedBox(width: Gap.sm),
              Text(from,
                  style: AppType.number(24, color: WorldColors.textSoft)),
              const SizedBox(width: Gap.sm),
              const Pictogram(Pic.arrowRight,
                  size: 24, color: WorldColors.textSoft),
              const SizedBox(width: Gap.sm),
              Text(to, style: AppType.number(34, color: WorldColors.text)),
            ],
          ),
        ),
      );
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.value,
  });

  final Pic icon;
  final Color iconColor;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
        padding:
            const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm),
        decoration: BoxDecoration(
          color: WorldColors.panel,
          borderRadius: BorderRadius.circular(Radii.chip),
          border: Border.all(color: WorldColors.line, width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Pictogram(icon, size: 28, color: iconColor),
            const SizedBox(width: Gap.xs),
            Text(value, style: AppType.number(30, color: WorldColors.text)),
          ],
        ),
      );
}
