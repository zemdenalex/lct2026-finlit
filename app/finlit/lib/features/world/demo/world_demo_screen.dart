import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../domain/world/contract.dart';
import '../../../domain/world/fake_world.dart';
import '../shop/shop_kit.dart';
import '../world_layout.dart';
import '../world_routes.dart';
import '../world_state.dart';
import 'world_autopilot.dart';
import 'world_checklist.dart';

/// S16 — панель «Проверка» нового мира (`docs/game/demo-mode.md`, ТЗ 2.5.13.2).
///
/// Сброс тестового профиля, автопилот на 1 / 5 недель и «до 3-й стадии»
/// (только действия [World], [WorldAutopilot]), «Закончить неделю», переход
/// на любой экран нового мира и чек-лист Приложения А.
///
/// Событие недели — из мира (`World.pendingEvent`, A10): кнопка ведёт в S10,
/// когда событие ждёт выбора.
///
/// 🟡 Чего нет в контракте — кнопки видны, но выключены с объяснением:
/// «Полная ⚡», «Открыть все профессии», записи `demo.*` в журнале,
/// отдельный тестовый профиль рядом с профилем ребёнка.
class WorldDemoScreen extends StatefulWidget {
  const WorldDemoScreen({super.key});

  /// Экраны нового мира для перехода: маршрут → подпись.
  static const List<(String, String)> screens = <(String, String)>[
    (WorldRoutes.onboarding, 'S0 · Знакомство'),
    (WorldRoutes.room, 'S1 · Комната'),
    (WorldRoutes.city, 'S2 · Город'),
    (WorldRoutes.shop, 'S4 · Магазин'),
    (WorldRoutes.petShop, 'S5 · Зоомагазин'),
    (WorldRoutes.jobs, 'S6 · Требуется…'),
    (WorldRoutes.job, 'S7 · Смена (кассир)'),
    (WorldRoutes.leisure, 'S8 · Досуг'),
    (WorldRoutes.piggy, 'S9 · Копилка'),
    (WorldRoutes.event, 'S10 · Событие'),
    (WorldRoutes.review, 'S11 · Итоги недели'),
    (WorldRoutes.adult, 'S14 · Взрослым'),
    (WorldRoutes.sprites, 'Спрайты (разработка)'),
  ];

  @override
  State<WorldDemoScreen> createState() => _WorldDemoScreenState();
}

class _WorldDemoScreenState extends State<WorldDemoScreen> {
  /// Последний прогон автопилота — журнал по неделям.
  AutopilotReport? _report;
  WorldResult? _last;

  static const WorldAutopilot _autopilot = WorldAutopilot();

  WorldState get _state => context.read<WorldState>();

  void _runWeeks(int n) {
    AutopilotReport? report;
    final WorldResult r = _state.act((World w) {
      report = _autopilot.run(w, n);
      return _summary(report!, 'Сыграно недель: ${report!.weeks.length}.');
    });
    setState(() {
      _report = report;
      _last = r;
    });
  }

  void _toStage3() {
    AutopilotReport? report;
    final WorldResult r = _state.act((World w) {
      report = _autopilot.playToStage(w, WorldStage.moscow);
      return _summary(
          report!,
          report!.weeks.isEmpty
              ? 'Финни уже на 3-й стадии.'
              : 'До 3-й стадии — недель: ${report!.weeks.length}.');
    });
    setState(() {
      _report = report;
      _last = r;
    });
  }

  static WorldResult _summary(AutopilotReport r, String head) => WorldResult(
        ok: r.stoppedBecause == null,
        reasonCode: 'demo.autopilot',
        reason: '$head Стадия: ${stageTitle(r.stage)}, очков роста '
            '${r.growthPoints}.',
        nextStep: r.stoppedBecause,
      );

  void _endWeek() {
    final WorldResult r = _state.act((World w) => w.sleep());
    setState(() => _last = r);
  }

  Future<void> _reset() async {
    final bool yes = await showDialog<bool>(
          context: context,
          builder: (BuildContext c) => AlertDialog(
            title: const Text('Сбросить тестовый профиль?'),
            content: const SingleChildScrollView(
              child: Text(
                'Недели, монеты, копилка, покупки и очки роста вернутся к '
                'первому запуску. Отменить нельзя.',
                style: kitText,
              ),
            ),
            actions: <Widget>[
              TextButton(
                key: const ValueKey<String>('demo:confirm:no'),
                style: TextButton.styleFrom(minimumSize: kitButton),
                onPressed: () => Navigator.of(c).pop(false),
                child: const Text('Отмена'),
              ),
              FilledButton(
                key: const ValueKey<String>('demo:confirm:yes'),
                style: FilledButton.styleFrom(minimumSize: kitButton),
                onPressed: () => Navigator.of(c).pop(true),
                child: const Text('Сбросить'),
              ),
            ],
          ),
        ) ??
        false;
    if (!yes || !mounted) return;
    final WorldState st = _state;
    await st.reset();
    // Тестовый ник, а онбординг — с первого шага.
    await st.setNickname('Тест');
    await st.setOnboardingStep(OnboardingProgress.stepIntro);
    if (!mounted) return;
    WorldDemoSession.resetDone = true;
    setState(() {
      _report = null;
      _last = const WorldResult(
        ok: true,
        reasonCode: 'demo.reset',
        reason: 'Тестовый профиль сброшен к первому запуску.',
        nextStep: 'Знакомство (S0) или автопилот',
      );
    });
  }

  void _go(String route) {
    Navigator.of(context).pushNamed(route,
        arguments:
            route == WorldRoutes.job ? const JobPlayArgs('cashier') : null);
  }

  @override
  Widget build(BuildContext context) {
    final WorldState st = context.watch<WorldState>();
    final ResourceSnapshot s = st.snapshot;
    final World w = st.world;
    final PendingEvent? event = w.pendingEvent;
    final Set<String>? kinds = w is FakeWorld
        ? w.log.map((({String kind, String reason}) e) => e.kind).toSet()
        : null;
    final List<WorldCheckStep> steps = WorldChecklist.of(
      snapshot: s,
      phase: st.phase,
      finniName: st.finniName,
      kinds: kinds,
      resetDone: WorldDemoSession.resetDone,
      adultOpened: WorldDemoSession.adultOpened,
    );

    final bool land = WorldLayout.isLandscape(context);
    // Порядок: 0 профиль, 1 автопилот, 2 неделя, 3 экраны, 4 чек-лист.
    final List<Widget> sections = <Widget>[
      _Section(
        title: 'Тестовый профиль',
        children: <Widget>[
          Text(
              'Неделя ${s.weekNo} · ${_phaseTitle(st.phase)} · стадия '
              '${stageTitle(s.stage)} · очков роста ${s.growthPoints}',
              key: const ValueKey<String>('demo:status'),
              style: kitText),
          _Action(
            id: 'reset',
            icon: Icons.restart_alt_rounded,
            title: 'Сбросить тестовый профиль',
            text: 'Назад к первому запуску, с подтверждением.',
            onPressed: _reset,
          ),
        ],
      ),
      _Section(
        title: 'Автопилот',
        children: <Widget>[
          const Text(
              'Действия ребёнка подряд: план → смена → в копилку → '
              '«Спать» → счета.',
              style: kitSoft),
          _Action(
            id: 'auto1',
            icon: Icons.skip_next_rounded,
            title: 'Сыграть 1 неделю',
            onPressed: () => _runWeeks(1),
          ),
          _Action(
            id: 'auto5',
            icon: Icons.fast_forward_rounded,
            title: 'Сыграть 5 недель',
            onPressed: () => _runWeeks(5),
          ),
          _Action(
            id: 'stage3',
            icon: Icons.trending_up_rounded,
            title: 'Дойти до 3-й стадии',
            text: 'Играет недели, пока Финни не переедет в Москву.',
            onPressed: _toStage3,
          ),
          if (!land && _report != null) _ReportView(report: _report!),
        ],
      ),
      _Section(
        title: 'Неделя',
        children: <Widget>[
          _Action(
            id: 'sleep',
            icon: Icons.bedtime_rounded,
            title: 'Закончить неделю',
            text: st.phase == WeekPhase.living
                ? 'Как «Спать»: дальше счета и итоги.'
                : 'Доступно, когда неделя идёт.',
            onPressed: st.phase == WeekPhase.living ? _endWeek : null,
          ),
          const _Action(
            id: 'energy',
            icon: Icons.bolt_rounded,
            title: 'Полная ⚡',
            text: 'Пока нет: в мире нет действия «демо» с записью в '
                'журнал.',
          ),
          const _Action(
            id: 'jobs',
            icon: Icons.work_rounded,
            title: 'Открыть все профессии',
            text: 'Пока нет: курьер без транспорта — только в домене.',
          ),
          _Action(
            id: 'events',
            icon: Icons.priority_high_rounded,
            title: event == null
                ? 'Событие недели'
                : 'Событие недели: ${event.title}',
            text: event == null
                ? 'Сейчас нет: событие приходит после плана недели, одно '
                    'на неделю, и уходит после выбора.'
                : 'Ждёт выбора — в городе над зданием «!».',
            onPressed: event == null ? null : () => _go(WorldRoutes.event),
          ),
        ],
      ),
      _Section(
        title: 'Экраны',
        children: <Widget>[
          for (final (String route, String name) in WorldDemoScreen.screens)
            _Action(
              id: 'go:$route',
              icon: Icons.open_in_new_rounded,
              title: name,
              onPressed: () => _go(route),
            ),
        ],
      ),
      _Checklist(steps: steps, onGo: _go),
    ];

    const String help =
        'Панель для эксперта (ТЗ 2.5.13.2): обязательные этапы подряд '
        'без ожидания.\n\n'
        'Автопилот играет недели теми же действиями, что ребёнок: план, '
        'одна самая дешёвая смена, остальное в копилку, «Спать», счета. '
        'Под ним — что случилось каждую неделю.\n\n'
        'Чек-лист отмечает шаги Приложения А сам, по журналу и ресурсам.';

    if (!land) {
      return WorldPage(
        id: 'demo',
        title: 'Проверка',
        snapshot: s,
        helpTitle: 'Режим проверки',
        result: _last,
        help: help,
        body: ListView(
          key: const ValueKey<String>('demo:list'),
          padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.lg),
          children: sections,
        ),
      );
    }
    // Альбомная: слева кнопки (автопилот — первым, он нужен чаще всего;
    // профиль, неделя, экраны), справа итог последнего действия, журнал
    // автопилота и чек-лист. Итог не отдаётся каркасу — иначе он занял бы
    // третью колонку.
    return WorldPage(
      id: 'demo',
      title: 'Проверка',
      snapshot: s,
      helpTitle: 'Режим проверки',
      help: help,
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: ListView(
              key: const ValueKey<String>('demo:list'),
              padding:
                  const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.sm, Gap.md),
              children: <Widget>[
                sections[1],
                sections[0],
                sections[2],
                sections[3],
              ],
            ),
          ),
          Expanded(
            child: ListView(
              key: const ValueKey<String>('demo:log'),
              padding:
                  const EdgeInsets.fromLTRB(Gap.sm, Gap.sm, Gap.md, Gap.md),
              children: <Widget>[
                if (_last != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Gap.md),
                    child: ResultCard(_last!),
                  ),
                if (_report != null)
                  _Section(
                    title: 'Журнал автопилота',
                    children: <Widget>[_ReportView(report: _report!)],
                  ),
                sections[4],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _phaseTitle(WeekPhase p) => switch (p) {
        WeekPhase.onboarding => 'до первой недели',
        WeekPhase.weekStart => 'начало недели',
        WeekPhase.planning => 'план',
        WeekPhase.living => 'неделя идёт',
        WeekPhase.review => 'итоги',
      };
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Gap.md),
        child: Panel(
          padding: const EdgeInsets.all(Gap.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Semantics(header: true, child: Text(title, style: kitTitle)),
              const SizedBox(height: Gap.sm),
              ...children,
            ],
          ),
        ),
      );
}

/// Кнопка панели: иконка + подпись, под ней строка о том, что она делает.
class _Action extends StatelessWidget {
  const _Action({
    required this.id,
    required this.icon,
    required this.title,
    this.text,
    this.onPressed,
  });

  final String id;
  final IconData icon;
  final String title;
  final String? text;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: Gap.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            OutlinedButton.icon(
              key: ValueKey<String>('demo:$id'),
              onPressed: onPressed,
              icon: Icon(icon),
              label: Align(
                alignment: Alignment.centerLeft,
                child: Text(title, style: const TextStyle(fontSize: 16)),
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                alignment: Alignment.centerLeft,
              ),
            ),
            if (text != null)
              Padding(
                padding: const EdgeInsets.only(top: 2, left: Gap.xs),
                child: Text(text!, style: kitSoft),
              ),
          ],
        ),
      );
}

/// Журнал автопилота: что случилось каждую неделю.
class _ReportView extends StatelessWidget {
  const _ReportView({required this.report});

  final AutopilotReport report;

  @override
  Widget build(BuildContext context) => Column(
        key: const ValueKey<String>('demo:report'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SizedBox(height: Gap.md),
          Text(
            'Итог: стадия ${stageTitle(report.stage)}, очков роста '
            '${report.growthPoints}. '
            '${report.balanceNeverNegative ? 'Баланс ни разу не ушёл в минус.' : 'Баланс уходил в минус!'}',
            key: const ValueKey<String>('demo:report:total'),
            style: kitText,
          ),
          for (final AutopilotWeek wk in report.weeks)
            Padding(
              padding: const EdgeInsets.only(top: Gap.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                      'Неделя ${wk.weekNo}: +${wk.pointsGained} очк., всего '
                      '${wk.growthPoints}, ${stageTitle(wk.stage)}',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800)),
                  for (final String line in wk.lines)
                    Text('• $line', style: kitSoft),
                ],
              ),
            ),
        ],
      );
}

class _Checklist extends StatelessWidget {
  const _Checklist({required this.steps, required this.onGo});

  final List<WorldCheckStep> steps;
  final void Function(String route) onGo;

  @override
  Widget build(BuildContext context) => _Section(
        title: 'Приложение А: '
            '${WorldChecklist.doneCount(steps)} из ${steps.length}',
        children: <Widget>[
          const Text(
              'Отметки ставит приложение по журналу и ресурсам; шаги '
              '«подтверждает эксперт» — смотрите глазами.',
              style: kitSoft),
          for (final WorldCheckStep st in steps)
            Padding(
              key: ValueKey<String>('demo:step:${st.no}'),
              padding: const EdgeInsets.only(top: Gap.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(
                          st.done
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          color: st.done ? AppColors.needs : AppColors.inkSoft),
                      const SizedBox(width: Gap.sm),
                      Expanded(
                        child: Text('${st.no}. ${st.title}',
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                  Text('${st.statusLabel} · ${st.sourceLabel}', style: kitSoft),
                  for (final WorldCheckPart p in st.parts)
                    Text('${p.done ? '✓' : '–'} ${p.title}', style: kitSoft),
                  Text(st.evidence, style: kitSoft),
                  if (st.route != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(minimumSize: kitButton),
                        onPressed: () => onGo(st.route!),
                        icon: const Icon(Icons.open_in_new_rounded),
                        label: const Text('Открыть экран',
                            style: TextStyle(fontSize: 16)),
                      ),
                    ),
                ],
              ),
            ),
        ],
      );
}
