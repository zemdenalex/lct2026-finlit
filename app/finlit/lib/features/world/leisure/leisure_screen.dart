import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme.dart';
import '../../../domain/world/contract.dart';
import '../home/world_hud.dart';
import '../world_catalog.dart';
import '../world_layout.dart';
import '../world_routes.dart';
import '../world_state.dart';

/// S8 · Парк / Кино и кафе (`docs/game/leisure.md`).
///
/// Место приходит аргументом маршрута из города: `'park'` или `'cinema'`
/// (кино и кафе — одно здание). Его варианты — первыми, остальные ниже.
///
/// 🟡 Контракт не отдаёт цену досуга до действия — превью берётся из
/// [leisureCatalog] и помечено «≈» (⚡ зависит от 😊, 😊 — от недельного
/// колпака). Точные числа и «почему» — из [WorldResult] после выбора.
/// Кнопка не гаснет от примерной проверки: решает мир, отказ объясняется.
class LeisureScreen extends StatefulWidget {
  const LeisureScreen({super.key, this.place});

  /// `'park'` / `'cinema'`; null — из аргумента маршрута.
  final String? place;

  /// Порядок вариантов для места: сначала то, что есть в этом здании.
  static List<String> orderFor(String? place) => switch (place) {
        'cinema' => const <String>['cinema', 'cafe', 'park', 'pet_play'],
        _ => const <String>['park', 'pet_play', 'cafe', 'cinema'],
      };

  static String titleFor(String? place) => switch (place) {
        'park' => 'Парк',
        'cinema' => 'Кино и кафе',
        _ => 'Отдых',
      };

  /// Где проходит досуг — подпись на карточке.
  static String whereOf(String kind) => switch (kind) {
        'park' => 'в парке',
        'cafe' || 'cinema' => 'в «Кино и кафе»',
        _ => 'дома, в комнате',
      };

  static String iconOf(String kind) => switch (kind) {
        'park' => '🌳',
        'cafe' => '🧁',
        'cinema' => '🎬',
        _ => '🐾',
      };

  /// Есть ли у Финни хоть один питомец.
  static bool hasPet(ResourceSnapshot s) => s.owned
      .any((String id) => catalogEntry(id)?.section == CatalogSection.pet);

  @override
  State<LeisureScreen> createState() => _LeisureScreenState();
}

class _LeisureScreenState extends State<LeisureScreen> {
  WorldResult? _result;
  String? _resultKind;

  String? get _place {
    if (widget.place != null) return widget.place;
    final Object? a = ModalRoute.of(context)?.settings.arguments;
    return a is String ? a : null;
  }

  void _back() {
    final NavigatorState nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacementNamed(WorldRoutes.city);
    }
  }

  void _help() {
    showDialog<void>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: const Text('Что здесь?'),
        content: const SingleChildScrollView(
          child: Text('Здесь Финни отдыхает. Отдых тратит силы, но поднимает '
              'настроение.\n\n'
              '💰 — сколько монет стоит. Платим из ХОЧУ, потом из заработка. '
              'Парк — бесплатно.\n'
              '⚡ — сколько сил уйдёт, вместе с 1 «на жизнь».\n'
              '😊 — насколько станет веселее.\n\n'
              '«≈» значит «примерно»: с плохим настроением сил уходит больше, '
              'а пятый поход за неделю радует меньше первого. Точные числа '
              'появятся после выбора.'),
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(c).pop(),
              child: const Text('Понятно')),
        ],
      ),
    );
  }

  void _go(String kind) {
    final WorldResult r =
        context.read<WorldState>().act((World w) => w.leisure(kind));
    setState(() {
      _result = r;
      _resultKind = kind;
    });
  }

  @override
  Widget build(BuildContext context) {
    final WorldState ws = context.watch<WorldState>();
    final ResourceSnapshot snap = ws.snapshot;
    final WeekPhase phase = ws.phase;
    final String? place = _place;
    final bool pet = LeisureScreen.hasPet(snap);
    final List<LeisureEntry> options = <LeisureEntry>[
      for (final String k in LeisureScreen.orderFor(place))
        if (k != 'pet_play' || pet) leisureEntry(k)!,
    ];
    final String? banner = switch (phase) {
      WeekPhase.living => null,
      WeekPhase.review =>
        'Неделя кончилась. Отдохнём на следующей — сначала итоги дома.',
      _ => 'Отдых — после плана недели. Вернись домой и нажми «План».',
    };

    final bool land = WorldLayout.isLandscape(context);
    final Widget? result = _result == null
        ? null
        : _ResultCard(
            result: _result!, title: leisureEntry(_resultKind!)?.title ?? '');
    final Widget? bannerNote = banner == null
        ? null
        : _Note(
            key: const ValueKey<String>('leisure:banner'),
            icon: Icons.event_note_rounded,
            text: banner);
    const Widget intro = Text(
        'Работать или отдохнуть — решаешь ты. '
        'Цена и радость видны заранее.',
        key: ValueKey<String>('leisure:intro'),
        style: TextStyle(fontSize: 16, color: AppColors.ink));
    const Widget petNote = _Note(
        key: ValueKey<String>('leisure:pet_note'),
        icon: Icons.pets_rounded,
        text: 'Когда появится питомец, с ним можно будет '
            'играть — бесплатно.');
    Widget card(LeisureEntry e) => _OptionCard(
          entry: e,
          snap: snap,
          compact: land,
          enabled: phase == WeekPhase.living,
          onGo: () => _go(e.kind),
        );

    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(
        // Альбомная — основная: низкая шапка, высота нужна карточкам.
        toolbarHeight: land ? 48 : null,
        leading: IconButton(
          key: const ValueKey<String>('leisure:back'),
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Назад',
          onPressed: _back,
        ),
        automaticallyImplyLeading: false,
        title: Text(LeisureScreen.titleFor(place)),
        actions: <Widget>[
          IconButton(
            key: const ValueKey<String>('leisure:help'),
            tooltip: 'Что здесь?',
            onPressed: _help,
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
              child: land
                  ? _landscape(<Widget>[
                      for (final LeisureEntry e in options) card(e),
                      // Клетка питомца, пока его нет, — короткая записка.
                      if (!pet)
                        const _Note(
                            key: ValueKey<String>('leisure:pet_note'),
                            icon: Icons.pets_rounded,
                            text: 'Будет питомец — играть с ним '
                                'бесплатно.'),
                    ], side: <Widget>[
                      if (result != null) result,
                      if (bannerNote != null) bannerNote,
                      if (result == null && bannerNote == null) intro,
                    ])
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                          Gap.md, Gap.sm, Gap.md, Gap.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          if (result != null) ...<Widget>[
                            result,
                            const SizedBox(height: Gap.md),
                          ],
                          if (bannerNote != null) ...<Widget>[
                            bannerNote,
                            const SizedBox(height: Gap.md),
                          ] else if (result == null) ...<Widget>[
                            intro,
                            const SizedBox(height: Gap.sm),
                          ],
                          for (final LeisureEntry e in options)
                            Padding(
                              padding: const EdgeInsets.only(bottom: Gap.sm),
                              child: card(e),
                            ),
                          if (!pet) petNote,
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// Альбомная: варианты слева сеткой 2 × 2 — все четыре видны сразу;
  /// справа колонка «что происходит»: подсказка, баннер или итог выбора.
  Widget _landscape(List<Widget> tiles, {required List<Widget> side}) {
    const int perRow = 2;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: SingleChildScrollView(
            key: const ValueKey<String>('leisure:grid'),
            padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.sm, Gap.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (int i = 0; i < tiles.length; i += perRow)
                  Padding(
                    padding: EdgeInsets.only(
                        bottom: i + perRow < tiles.length ? Gap.sm : 0),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          for (int j = i; j < i + perRow; j++) ...<Widget>[
                            if (j > i) const SizedBox(width: Gap.sm),
                            Expanded(
                                child: j < tiles.length
                                    ? tiles[j]
                                    : const SizedBox.shrink()),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        SizedBox(
          width: 184,
          child: SingleChildScrollView(
            key: const ValueKey<String>('leisure:side'),
            padding: const EdgeInsets.fromLTRB(0, Gap.sm, Gap.md, Gap.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (int i = 0; i < side.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(height: Gap.sm),
                  side[i],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Карточка варианта: 💰 / ⚡ / 😊 до выбора и кнопка.
class _OptionCard extends StatelessWidget {
  const _OptionCard({
    required this.entry,
    required this.snap,
    required this.enabled,
    required this.onGo,
    this.compact = false,
  });

  final LeisureEntry entry;
  final ResourceSnapshot snap;
  final bool enabled;
  final VoidCallback onGo;

  /// Альбомная сетка: без строки «где», кнопка 48 dp прижата к низу,
  /// предупреждения короче — четыре карточки влезают на 640 × 360.
  final bool compact;

  /// Предупреждение: значок + текст (не только цвет).
  static Widget _warnLine(String w, {double top = Gap.xs}) => Padding(
        padding: EdgeInsets.only(top: top),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Icon(Icons.info_outline_rounded,
                size: 20, color: AppColors.wants),
            const SizedBox(width: Gap.xs),
            Expanded(
                child: Text(w,
                    style:
                        const TextStyle(fontSize: 16, color: AppColors.ink))),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final LeisureEntry e = entry;
    final double energy = e.baseEnergy + leisureLivingDrain;
    final int spendable = snap.want + snap.free;
    final int shortMoney = e.price - spendable;
    final double shortEnergy = energy - snap.energy;
    final List<String> warn = <String>[
      if (shortMoney > 0)
        compact ? 'мало 💰' : 'не хватает $shortMoney 💰 (в ХОЧУ и заработке)',
      if (shortEnergy > 0)
        compact
            ? 'мало ⚡'
            : 'может не хватить ⚡: нужно ≈${WorldHud.energyText(energy)}',
    ];
    final List<Widget> stats = <Widget>[
      Text(
          key: ValueKey<String>('leisure:price:${e.kind}'),
          e.price == 0 ? '💰 бесплатно' : '💰 ${e.price}',
          style: const TextStyle(fontSize: 16)),
      Text('⚡ ≈${WorldHud.energyText(energy)}',
          style: const TextStyle(fontSize: 16)),
      Text('😊 ≈+${e.happiness}', style: const TextStyle(fontSize: 16)),
    ];
    // Карточка сетки 2 × 2: предупреждение слева от кнопки, а не над ней,
    // иначе две строки карточек не влезают в 640 × 360.
    final Widget go = FilledButton(
      key: ValueKey<String>('leisure:go:${e.kind}'),
      style: compact
          ? FilledButton.styleFrom(
              minimumSize: warn.isNotEmpty
                  ? const Size(72, 48)
                  : const Size.fromHeight(48),
              padding: const EdgeInsets.symmetric(horizontal: Gap.sm + Gap.xs))
          : null,
      onPressed: enabled ? onGo : null,
      child: Text(e.kind == 'pet_play' ? 'Поиграть' : 'Пойти'),
    );
    return Container(
      key: ValueKey<String>('leisure:card:${e.kind}'),
      padding: EdgeInsets.all(compact ? Gap.sm : Gap.sm + Gap.xs),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(Radii.chip),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(LeisureScreen.iconOf(e.kind),
                  style: TextStyle(
                      fontSize: compact ? 20 : 28, height: compact ? 1 : null)),
              const SizedBox(width: Gap.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(e.title,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800)),
                    if (!compact)
                      Text(LeisureScreen.whereOf(e.kind),
                          style: const TextStyle(
                              fontSize: 16, color: AppColors.inkSoft)),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 2 : Gap.sm),
          Wrap(
            spacing: compact ? Gap.sm + Gap.xs : Gap.md,
            runSpacing: Gap.xs,
            children: stats,
          ),
          if (!compact) ...<Widget>[
            for (final String w in warn) _warnLine(w),
            const SizedBox(height: Gap.sm),
            go,
          ] else ...<Widget>[
            const Spacer(),
            const SizedBox(height: Gap.xs),
            if (warn.isEmpty)
              go
            else
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        for (final String w in warn) _warnLine(w, top: 0),
                      ],
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  go,
                ],
              ),
          ],
        ],
      ),
    );
  }
}

/// Итог выбора: что изменилось и почему — числа мира, не превью.
class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result, required this.title});

  final WorldResult result;
  final String title;

  static String _signed(num v, String Function(num) f) =>
      v > 0 ? '+${f(v)}' : (v < 0 ? '−${f(-v)}' : '0');

  @override
  Widget build(BuildContext context) {
    final WorldResult r = result;
    return Container(
      key: const ValueKey<String>('leisure:result'),
      padding: const EdgeInsets.all(Gap.sm + Gap.xs),
      decoration: BoxDecoration(
        color: r.ok ? AppColors.needsBg : AppColors.wantsBg,
        borderRadius: BorderRadius.circular(Radii.chip),
        border: Border.all(color: r.ok ? AppColors.needs : AppColors.wants),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(r.ok ? Icons.check_circle_rounded : Icons.block_rounded,
                  color: r.ok ? AppColors.needs : AppColors.wants),
              const SizedBox(width: Gap.sm),
              Expanded(
                child: Text(r.ok ? 'Готово: $title' : 'Не получилось: $title',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: Gap.xs),
          Text(r.reason,
              key: const ValueKey<String>('leisure:reason'),
              style: const TextStyle(fontSize: 16)),
          if (r.ok) ...<Widget>[
            const SizedBox(height: Gap.xs),
            Text(
              key: const ValueKey<String>('leisure:delta'),
              '💰 ${_signed(r.coins, (num v) => '$v')} · '
              '⚡ ${_signed(r.energy, (num v) => WorldHud.energyText(v.toDouble()))} · '
              '😊 ${_signed(r.happiness, (num v) => '$v')}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ],
          if (r.nextStep != null) ...<Widget>[
            const SizedBox(height: Gap.xs),
            Text('Что дальше: ${r.nextStep}',
                key: const ValueKey<String>('leisure:next'),
                style: const TextStyle(fontSize: 16)),
          ],
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(Gap.sm + Gap.xs),
        decoration: BoxDecoration(
          color: AppColors.savingsBg,
          borderRadius: BorderRadius.circular(Radii.chip),
          border: Border.all(color: AppColors.savings),
        ),
        child: Row(
          children: <Widget>[
            Icon(icon, color: AppColors.savings),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Text(text,
                  style: const TextStyle(fontSize: 16, color: AppColors.ink)),
            ),
          ],
        ),
      );
}
