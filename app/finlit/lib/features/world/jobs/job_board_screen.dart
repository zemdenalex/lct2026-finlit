import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme.dart';
import '../../../domain/world/contract.dart';
import '../home/world_hud.dart';
import '../shop/shop_kit.dart';
import '../world_layout.dart';
import '../world_routes.dart';
import '../world_state.dart';
import 'board/job_offer_card.dart';

/// S6 · «Требуется…»: доска смен (`docs/game/jobs-board.md`).
///
/// 🔴 Оплата, ⚡, опыт, ступень, бонус и остаток смен — поля [JobOffer] из
/// `world.jobBoard` как есть; экран ничего не пересчитывает (P4).
///
/// Смену нельзя взять — карточка не гаснет молча, а говорит почему:
/// закрыта, нет плана недели, неделя кончилась, лимит смен или мало ⚡.
class JobBoardScreen extends StatelessWidget {
  const JobBoardScreen({super.key});

  static const double _eps = 1e-9;

  /// Карточка смены не уже этого: в альбомной 640 dp — две колонки.
  static const double _minCard = 260;

  /// Почему смену сейчас не взять, или null — можно.
  static String? blockedReason(JobOffer o, WeekPhase phase, double energy) {
    if (o.locked) return o.lockedReason;
    switch (phase) {
      case WeekPhase.onboarding:
        return 'Сначала начнём первую неделю — это дома.';
      case WeekPhase.weekStart:
      case WeekPhase.planning:
        return 'Сначала план недели: разложи карманные по конвертам дома.';
      case WeekPhase.review:
        return 'Неделя кончилась — новые смены будут на следующей.';
      case WeekPhase.living:
        break;
    }
    if (o.shiftsLeft <= 0) return 'На этой неделе смен здесь больше нет.';
    if (energy + _eps < o.energyCost) {
      return 'Не хватает ⚡: нужно ${energyCostText(o.energyCost)}, '
          'есть ${energyCostText(energy)}. Отдохни или перекуси.';
    }
    return null;
  }

  /// Подпись над доской, если сейчас не работается совсем.
  static String? _phaseBanner(WeekPhase phase) => switch (phase) {
        WeekPhase.onboarding => 'Работа откроется, когда начнётся неделя.',
        WeekPhase.weekStart ||
        WeekPhase.planning =>
          'Работа — после плана недели. Вернись домой и нажми «План».',
        WeekPhase.review =>
          'Неделя кончилась. Посмотри итоги дома — и начнём новую.',
        WeekPhase.living => null,
      };

  /// Группы по работе в порядке доски: у курьера и программиста — уровни.
  static List<List<JobOffer>> _groups(List<JobOffer> board) {
    final Map<String, List<JobOffer>> by = <String, List<JobOffer>>{};
    for (final JobOffer o in board) {
      (by[o.jobId] ??= <JobOffer>[]).add(o);
    }
    return by.values.toList();
  }

  /// Название работы без уровня: «Курьер · близко» → «Курьер».
  static String _groupTitle(List<JobOffer> g) =>
      g.first.title.split(' · ').first;

  void _back(BuildContext context) {
    final NavigatorState nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacementNamed(WorldRoutes.city);
    }
  }

  void _help(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: const Text('Что здесь?'),
        content: const SingleChildScrollView(
          child: Text('Это доска «Требуется…» — здесь берут смены.\n\n'
              '«Заплатят» — сколько монет дадут за смену. Число известно '
              'заранее и не уменьшится от ошибок или времени.\n'
              '⭐ — можно получить ещё немного сверху, если сделать хорошо.\n'
              '⚡ — сколько сил уйдёт. Силы тратятся только в конце смены: '
              'вышел раньше — ничего не потрачено.\n'
              '📈 — чем больше смен сделано, тем выше оплата.\n'
              '📅 — сколько раз эту работу ещё можно взять на неделе.\n\n'
              'Если смену сейчас не взять, на карточке написано почему.'),
        ),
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
    final WorldState ws = context.watch<WorldState>();
    final World world = ws.world;
    final WeekPhase phase = world.phase;
    final ResourceSnapshot snap = world.snapshot;
    final List<List<JobOffer>> groups = _groups(world.jobBoard);
    final String? banner = _phaseBanner(phase);

    final bool land = WorldLayout.isLandscape(context);
    Widget card(JobOffer o) => Padding(
          padding: const EdgeInsets.only(bottom: Gap.sm),
          child: JobOfferCard(
            offer: o,
            blockedReason: blockedReason(o, phase, snap.energy),
            onTake: () => Navigator.of(context).pushNamed(WorldRoutes.job,
                arguments: JobPlayArgs(o.jobId, variant: o.variant)),
          ),
        );
    // Одиночные работы подряд — одной сеткой, уровни одной работы — своей
    // сеткой под заголовком: в альбомной уровни не разъезжаются.
    final List<Widget> sections = <Widget>[];
    final List<Widget> singles = <Widget>[];
    void flushSingles() {
      if (singles.isEmpty) return;
      sections.add(CardGrid(
          minCard: _minCard,
          maxColumns: 2,
          children: List<Widget>.of(singles)));
      singles.clear();
    }

    for (final List<JobOffer> g in groups) {
      if (g.length == 1) {
        singles.add(card(g.single));
        continue;
      }
      flushSingles();
      sections
        ..add(Padding(
          padding: const EdgeInsets.only(top: Gap.xs, bottom: Gap.sm),
          child: Semantics(
            header: true,
            child: Text('${_groupTitle(g)}: выбери уровень',
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary)),
          ),
        ))
        ..add(CardGrid(
            minCard: _minCard,
            maxColumns: 2,
            children: <Widget>[for (final JobOffer o in g) card(o)]));
    }
    flushSingles();

    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(
        toolbarHeight: land ? 48 : null,
        leading: IconButton(
          key: const ValueKey<String>('jobs:back'),
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Назад',
          onPressed: () => _back(context),
        ),
        automaticallyImplyLeading: false,
        title: const Text('Требуется…'),
        actions: <Widget>[
          IconButton(
            key: const ValueKey<String>('jobs:help'),
            tooltip: 'Что здесь?',
            onPressed: () => _help(context),
            icon: const Text('?',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            WorldHud(snapshot: snap),
            Expanded(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (banner != null) ...<Widget>[
                      _Banner(text: banner),
                      const SizedBox(height: Gap.md),
                    ] else ...<Widget>[
                      const Text(
                          'Выбери смену. Сколько заплатят — видно сразу.',
                          style: TextStyle(fontSize: 16, color: AppColors.ink)),
                      const SizedBox(height: Gap.sm),
                    ],
                    ...sections,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        key: const ValueKey<String>('jobs:banner'),
        padding: const EdgeInsets.all(Gap.sm + Gap.xs),
        decoration: BoxDecoration(
          color: AppColors.savingsBg,
          borderRadius: BorderRadius.circular(Radii.chip),
          border: Border.all(color: AppColors.savings),
        ),
        child: Row(
          children: <Widget>[
            const Icon(Icons.event_note_rounded, color: AppColors.savings),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Text(text,
                  style: const TextStyle(fontSize: 16, color: AppColors.ink)),
            ),
          ],
        ),
      );
}
