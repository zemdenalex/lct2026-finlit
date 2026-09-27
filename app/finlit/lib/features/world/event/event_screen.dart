import 'package:flutter/material.dart';

import '../../../core/art/asset_registry.dart';
import '../../../core/theme.dart';
import '../home/world_hud.dart';
import '../world_layout.dart';
import '../world_routes.dart';
import '../world_state.dart';
import 'week_events.dart';

/// S10 · Событие недели (`docs/game/events.md`): ситуация, 2–3 варианта,
/// после выбора — объяснение Финни и что изменится.
///
/// 🔴 ЖДЁТ A7: в контракте нет событий. Событие берётся из UI-модели
/// [weekEvents] по зданию (аргумент маршрута из города или
/// [WorldState.eventBuildingId]); выбор **ничего не меняет в мире** —
/// последствия показаны текстом, а маркер «!» снимается
/// (`setEventBuilding(null)`). Когда A7 даст события в `World`, выбор
/// пойдёт через `ws.act(...)`, и на экране будут числа из `WorldResult`.
class EventScreen extends StatefulWidget {
  const EventScreen({super.key, this.buildingId});

  /// Здание с событием; null — аргумент маршрута или [WorldState].
  final String? buildingId;

  @override
  State<EventScreen> createState() => _EventScreenState();
}

class _EventScreenState extends State<EventScreen> {
  WeekEventChoice? _chosen;

  String? get _building {
    if (widget.buildingId != null) return widget.buildingId;
    final Object? a = ModalRoute.of(context)?.settings.arguments;
    if (a is String) return a;
    return maybeWorldState(context, listen: false)?.eventBuildingId;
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
          child: Text('Это событие недели — случай из жизни Финни.\n\n'
              'Правильного ответа нет: выбери, как поступил бы ты. После '
              'выбора Финни расскажет, что из этого вышло.'),
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(c).pop(),
              child: const Text('Понятно')),
        ],
      ),
    );
  }

  void _choose(WeekEventChoice c) {
    // 🔴 A7: здесь будет ws.act((w) => w.chooseEvent(event.id, c.id)).
    maybeWorldState(context, listen: false)?.setEventBuilding(null);
    setState(() => _chosen = c);
  }

  @override
  Widget build(BuildContext context) {
    final WorldState? ws = maybeWorldState(context);
    final WeekEvent ev = weekEventFor(_building);
    final String finni = ws?.profile.finniName ?? 'Финни';
    final WeekEventChoice? chosen = _chosen;
    final bool land = WorldLayout.isLandscape(context);

    /// Варианты выбора или, после выбора, что из этого вышло.
    List<Widget> side({required bool compact}) => chosen != null
        ? <Widget>[_Outcome(choice: chosen, finni: finni, onDone: _back)]
        : <Widget>[
            if (compact)
              const Padding(
                padding: EdgeInsets.only(bottom: Gap.sm),
                child: Text('Как поступит Финни?',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
            for (final WeekEventChoice c in ev.choices)
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.sm),
                child: OutlinedButton(
                  key: ValueKey<String>('event:choice:${c.id}'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(TapSize.min),
                    alignment: Alignment.centerLeft,
                    padding: EdgeInsets.symmetric(
                        horizontal: compact ? Gap.sm : Gap.md,
                        vertical: Gap.sm),
                  ),
                  onPressed: () => _choose(c),
                  child: Row(
                    children: <Widget>[
                      const Icon(Icons.chevron_right_rounded),
                      const SizedBox(width: Gap.xs),
                      Expanded(
                        child:
                            Text(c.label, style: const TextStyle(fontSize: 16)),
                      ),
                    ],
                  ),
                ),
              ),
          ];

    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(
        // Альбомная — основная: низкая шапка, высота нужна тексту.
        toolbarHeight: land ? 48 : null,
        leading: IconButton(
          key: const ValueKey<String>('event:back'),
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Назад',
          onPressed: _back,
        ),
        automaticallyImplyLeading: false,
        title: const Text('Событие'),
        actions: <Widget>[
          IconButton(
            key: const ValueKey<String>('event:help'),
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
            if (ws != null) WorldHud(snapshot: ws.snapshot),
            Expanded(
              child: land
                  // Альбомная: ситуация с картинкой здания слева, выбор
                  // (а после него — последствия) справа.
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Expanded(
                          flex: 11,
                          child: SingleChildScrollView(
                            key: const ValueKey<String>('event:situation'),
                            padding: const EdgeInsets.fromLTRB(
                                Gap.md, Gap.sm, Gap.sm, Gap.md),
                            child: _Situation(event: ev, art: true),
                          ),
                        ),
                        Expanded(
                          flex: 9,
                          child: SingleChildScrollView(
                            key: const ValueKey<String>('event:side'),
                            padding: const EdgeInsets.fromLTRB(
                                Gap.sm, Gap.sm, Gap.md, Gap.md),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: side(compact: true),
                            ),
                          ),
                        ),
                      ],
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                          Gap.md, Gap.sm, Gap.md, Gap.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          _Situation(event: ev, art: false),
                          const SizedBox(height: Gap.md),
                          ...side(compact: false),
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

/// Ситуация события: «!», заголовок, текст; в альбомной — ещё и здание.
class _Situation extends StatelessWidget {
  const _Situation({required this.event, required this.art});

  final WeekEvent event;
  final bool art;

  @override
  Widget build(BuildContext context) {
    final Widget title = Semantics(
      header: true,
      child: Text(event.title,
          key: const ValueKey<String>('event:title'),
          style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.primary)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment:
              art ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          children: <Widget>[
            if (art) ...<Widget>[
              _BuildingArt(event.buildingId),
              const SizedBox(width: Gap.sm),
            ] else ...<Widget>[
              const Icon(Icons.priority_high_rounded, color: AppColors.wants),
              const SizedBox(width: Gap.xs),
            ],
            Expanded(child: title),
          ],
        ),
        const SizedBox(height: Gap.sm),
        Text(event.situation, style: const TextStyle(fontSize: 18)),
      ],
    );
  }
}

/// Здание, где случилось событие, с «!» в углу. Арт — из реестра; пока он
/// читается или если его нет — значок «!».
class _BuildingArt extends StatelessWidget {
  const _BuildingArt(this.buildingId);

  final String buildingId;

  static const double size = 88;

  @override
  Widget build(BuildContext context) {
    const Widget mark = CircleAvatar(
      radius: 14,
      backgroundColor: AppColors.wants,
      child: Icon(Icons.priority_high_rounded, color: Colors.white, size: 20),
    );
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: FutureBuilder<AssetRegistry>(
                future: AssetRegistry.load(),
                builder: (BuildContext c, AsyncSnapshot<AssetRegistry> s) {
                  final String? path = s.data?.building(buildingId);
                  if (path == null) {
                    return const DecoratedBox(
                      decoration: BoxDecoration(
                          color: AppColors.wantsBg, shape: BoxShape.circle),
                    );
                  }
                  return Image.asset(path,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.none,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink());
                },
              ),
            ),
            const Positioned(top: 0, right: 0, child: mark),
          ],
        ),
      ),
    );
  }
}

class _Outcome extends StatelessWidget {
  const _Outcome(
      {required this.choice, required this.finni, required this.onDone});

  final WeekEventChoice choice;
  final String finni;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => Column(
        key: const ValueKey<String>('event:outcome'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(Gap.sm + Gap.xs),
            decoration: BoxDecoration(
              color: AppColors.needsBg,
              borderRadius: BorderRadius.circular(Radii.chip),
              border: Border.all(color: AppColors.needs),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Icon(Icons.check_circle_rounded,
                        color: AppColors.needs),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: Text('Выбор: ${choice.label}',
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.sm),
                Text('$finni: «${choice.finni}»',
                    key: const ValueKey<String>('event:finni'),
                    style: const TextStyle(fontSize: 16)),
                const SizedBox(height: Gap.sm),
                Text('Последствия: ${choice.consequence}',
                    key: const ValueKey<String>('event:consequence'),
                    style: const TextStyle(
                        fontSize: 16, color: AppColors.inkSoft)),
                if (choice.nextStep != null) ...<Widget>[
                  const SizedBox(height: Gap.sm),
                  Text('Что дальше: ${choice.nextStep}',
                      style: const TextStyle(fontSize: 16)),
                ],
              ],
            ),
          ),
          const SizedBox(height: Gap.md),
          FilledButton(
            key: const ValueKey<String>('event:done'),
            onPressed: onDone,
            child: const Text('Дальше'),
          ),
        ],
      );
}
