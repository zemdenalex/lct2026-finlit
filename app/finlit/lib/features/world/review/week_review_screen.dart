import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme.dart';
import '../../../domain/world/contract.dart';
import '../home/world_hud.dart';
import '../world_routes.dart';
import '../world_state.dart';

/// S11 · Итоги недели (`docs/game/screens-other.md`, `week-loop.md`).
///
/// Шаги: почему неделя кончилась → счета недели и «Оплатить» (при нехватке —
/// выбор: взять из копилки или как есть, тогда поможет семья) → было / стало
/// по конвертам, очки роста, стадия → «Новая неделя».
///
/// 🟡 Дыры контракта, которые экран обходит:
/// - нет плана недели в снимке — «план против факта» показан как «было на
///   начало итогов / стало после счетов» (снимок берётся при открытии);
/// - нет причин по каждому очку роста — показана фраза `payBills().reason`
///   целиком (в ней мир перечисляет причины);
/// - нет флага «счета уже оплачены» — отказ `bills.paid` считается оплатой.
class WeekReviewScreen extends StatefulWidget {
  const WeekReviewScreen({super.key});

  /// Очки, с которых начинается следующая стадия, или null — последняя.
  /// 🟡 Пороги 4 / 9 (open-questions T2) — те же, что в `FakeWorld`.
  static int? nextThreshold(WorldStage s) => switch (s) {
        WorldStage.village => 4,
        WorldStage.town => 9,
        WorldStage.moscow => null,
      };

  /// 🟡 Названия стадий ещё обсуждаются (контракт, T3).
  static String stageName(WorldStage s) => switch (s) {
        WorldStage.village => 'Деревня',
        WorldStage.town => 'Пригород',
        WorldStage.moscow => 'Москва',
      };

  /// Своих денег на счета: НУЖНО + ХОЧУ + заработок (копилка — нет).
  static int money(ResourceSnapshot s) => s.need + s.want + s.free;

  @override
  State<WeekReviewScreen> createState() => _WeekReviewScreenState();
}

class _WeekReviewScreenState extends State<WeekReviewScreen> {
  late final ResourceSnapshot _before;
  WorldResult? _bills;
  bool _paid = false;
  WorldResult? _startRefused;

  @override
  void initState() {
    super.initState();
    _before = context.read<WorldState>().snapshot;
  }

  void _back() {
    final NavigatorState nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacementNamed(WorldRoutes.room);
    }
  }

  void _help() {
    showDialog<void>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: const Text('Что здесь?'),
        content: const SingleChildScrollView(
          child: Text('Итоги недели.\n\n'
              '🧾 Сначала платим обязательные счета: еда, корм питомцам, '
              'жильё. Если своих монет не хватает, можно взять из копилки — '
              'или семья поможет, но Финни станет грустнее.\n'
              '📊 Потом смотрим, сколько было и сколько осталось.\n'
              '⭐ Очки роста дают за счета своими деньгами, неделю без '
              'нехватки и отложенные монеты. Наберёшь больше — Финни '
              'переедет дальше.'),
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(c).pop(),
              child: const Text('Понятно')),
        ],
      ),
    );
  }

  void _pay({required bool fromGoal}) {
    final WorldResult r = context
        .read<WorldState>()
        .act((World w) => w.payBills(takeFromGoal: fromGoal));
    setState(() {
      _bills = r;
      _paid = r.ok || r.reasonCode == 'bills.paid';
    });
  }

  Future<void> _payFromGoal(int short, int saved) async {
    final int take = short < saved ? short : saved;
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: const Text('Взять из копилки?'),
        content: Text('Из копилки уйдёт до $take 💰. Было $saved — станет '
            '${saved - take}. Цель отодвинется.'),
        actions: <Widget>[
          TextButton(
              key: const ValueKey<String>('review:goal:no'),
              onPressed: () => Navigator.of(c).pop(false),
              child: const Text('Нет')),
          FilledButton(
              key: const ValueKey<String>('review:goal:yes'),
              onPressed: () => Navigator.of(c).pop(true),
              child: const Text('Да, взять')),
        ],
      ),
    );
    if (yes == true && mounted) _pay(fromGoal: true);
  }

  void _newWeek() {
    final WorldResult r =
        context.read<WorldState>().act((World w) => w.startWeek());
    if (!r.ok) {
      setState(() => _startRefused = r);
      return;
    }
    Navigator.of(context)
        .pushNamedAndRemoveUntil(WorldRoutes.room, (Route<dynamic> _) => false);
  }

  @override
  Widget build(BuildContext context) {
    final WorldState ws = context.watch<WorldState>();
    final ResourceSnapshot now = ws.snapshot;
    final bool review = ws.phase == WeekPhase.review;

    final List<Widget> body = <Widget>[];
    if (!review && !_paid) {
      body.add(const _Box(
        key: ValueKey<String>('review:not_yet'),
        icon: Icons.event_note_rounded,
        tone: _Tone.info,
        title: 'Итоги пока рано',
        text: 'Итоги будут, когда неделя кончится: нажми «Спать» дома или '
            'потрать все ⚡.',
      ));
    } else {
      body
        ..add(_endedBox(_before.endedBy))
        ..add(const SizedBox(height: Gap.md))
        ..addAll(_billsStep(now))
        ..addAll(<Widget>[
          if (_paid) ...<Widget>[
            const SizedBox(height: Gap.md),
            _factBox(now),
            const SizedBox(height: Gap.md),
            _growthBox(now),
            const SizedBox(height: Gap.md),
            if (_startRefused != null) ...<Widget>[
              _Box(
                  icon: Icons.block_rounded,
                  tone: _Tone.warn,
                  title: 'Пока нельзя',
                  text: _startRefused!.reason),
              const SizedBox(height: Gap.sm),
            ],
            FilledButton.icon(
              key: const ValueKey<String>('review:new_week'),
              onPressed: _newWeek,
              icon: const Icon(Icons.wb_sunny_rounded),
              label: const Text('Новая неделя'),
            ),
          ],
        ]);
    }

    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(
        leading: IconButton(
          key: const ValueKey<String>('review:back'),
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Назад',
          onPressed: _back,
        ),
        automaticallyImplyLeading: false,
        title: Text(
            now.weekNo > 0 ? 'Итоги недели ${now.weekNo}' : 'Итоги недели'),
        actions: <Widget>[
          IconButton(
            key: const ValueKey<String>('review:help'),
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
            WorldHud(snapshot: now),
            Expanded(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: body,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _endedBox(WeekEnd? by) => switch (by) {
        WeekEnd.energyOut => const _Box(
            key: ValueKey<String>('review:ended'),
            icon: Icons.battery_alert_rounded,
            tone: _Tone.info,
            title: 'Кончилась ⚡',
            text: 'Сил не осталось ни на одно дело — неделя кончилась сама. '
                'Это не штраф, просто без бонуса сна.'),
        WeekEnd.sleep => const _Box(
            key: ValueKey<String>('review:ended'),
            icon: Icons.bedtime_rounded,
            tone: _Tone.info,
            title: 'Финни лёг спать',
            text: 'Ты сам закрыл неделю. Если ⚡ осталось, Финни выспался.'),
        null => const _Box(
            key: ValueKey<String>('review:ended'),
            icon: Icons.bedtime_rounded,
            tone: _Tone.info,
            title: 'Неделя кончилась',
            text: 'Подведём итоги.'),
      };

  List<Widget> _billsStep(ResourceSnapshot now) {
    final int bill = _before.weeklyBill;
    final int money = WeekReviewScreen.money(_before);
    final int short = bill - money;
    final WorldResult? r = _bills;
    return <Widget>[
      _Box(
        key: const ValueKey<String>('review:bills'),
        icon: Icons.receipt_long_rounded,
        tone: short > 0 && !_paid ? _Tone.warn : _Tone.info,
        title: 'Счета недели: $bill 💰',
        text: 'Еда, корм питомцам и жильё. Своих монет было $money 💰'
            '${short > 0 ? ' — не хватает $short.' : ' — хватает.'}',
      ),
      const SizedBox(height: Gap.sm),
      if (!_paid) ...<Widget>[
        if (r != null) ...<Widget>[
          _Box(
              icon: Icons.block_rounded,
              tone: _Tone.warn,
              title: 'Не получилось',
              text: r.reason),
          const SizedBox(height: Gap.sm),
        ],
        if (short > 0) ...<Widget>[
          if (_before.goal > 0) ...<Widget>[
            FilledButton.icon(
              key: const ValueKey<String>('review:pay_goal'),
              onPressed: () => _payFromGoal(short, _before.goal),
              icon: const Icon(Icons.savings_rounded),
              label: const Text('Взять из копилки'),
            ),
            const SizedBox(height: Gap.sm),
          ],
          OutlinedButton.icon(
            key: const ValueKey<String>('review:pay'),
            style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(TapSize.min)),
            onPressed: () => _pay(fromGoal: false),
            icon: const Icon(Icons.family_restroom_rounded),
            label: const Text('Оплатить как есть — семья поможет'),
          ),
          const SizedBox(height: Gap.xs),
          const Text(
              'Если семья поможет, Финни станет грустнее и без очка роста за '
              'счета.',
              style: TextStyle(fontSize: 16, color: AppColors.inkSoft)),
        ] else
          FilledButton.icon(
            key: const ValueKey<String>('review:pay'),
            onPressed: () => _pay(fromGoal: false),
            icon: const Icon(Icons.receipt_long_rounded),
            label: const Text('Оплатить счета'),
          ),
      ] else if (r != null)
        _Box(
          key: const ValueKey<String>('review:bills_result'),
          icon: Icons.check_circle_rounded,
          tone: _Tone.ok,
          title: 'Счета закрыты',
          text: r.reason,
        ),
    ];
  }

  Widget _factBox(ResourceSnapshot now) {
    String row(String icon, String name, num a, num b) =>
        '$icon $name: было $a → стало $b';
    return _Box(
      key: const ValueKey<String>('review:fact'),
      icon: Icons.bar_chart_rounded,
      tone: _Tone.info,
      title: 'Было и стало',
      lines: <String>[
        row('📦', 'НУЖНО', _before.need, now.need),
        row('🎈', 'ХОЧУ', _before.want, now.want),
        row('👛', 'Заработок', _before.free, now.free),
        row('🐷', 'Копилка', _before.goal, now.goal),
        row('😊', 'Настроение', _before.happiness, now.happiness),
      ],
    );
  }

  Widget _growthBox(ResourceSnapshot now) {
    final int gained = now.growthPoints - _before.growthPoints;
    final int? next = WeekReviewScreen.nextThreshold(now.stage);
    final bool moved = now.stage != _before.stage;
    return _Box(
      key: const ValueKey<String>('review:growth'),
      icon: Icons.star_rounded,
      tone: _Tone.ok,
      title: 'Очки роста: +$gained за неделю',
      lines: <String>[
        '⭐ Всего: ${now.growthPoints}',
        '🏠 Финни живёт: ${WeekReviewScreen.stageName(now.stage)}'
            '${moved ? ' — переезд!' : ''}',
        if (next != null)
          '➡️ До переезда: ещё ${next - now.growthPoints} (нужно $next)'
        else
          '🏁 Это последняя стадия.',
      ],
    );
  }
}

enum _Tone { info, ok, warn }

/// Блок итогов: иконка + заголовок + текст — не только цвет (ТЗ 3.6.5).
class _Box extends StatelessWidget {
  const _Box({
    super.key,
    required this.icon,
    required this.tone,
    required this.title,
    this.text,
    this.lines = const <String>[],
  });

  final IconData icon;
  final _Tone tone;
  final String title;
  final String? text;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final (Color fg, Color bg) = switch (tone) {
      _Tone.info => (AppColors.savings, AppColors.savingsBg),
      _Tone.ok => (AppColors.needs, AppColors.needsBg),
      _Tone.warn => (AppColors.wants, AppColors.wantsBg),
    };
    return Container(
      padding: const EdgeInsets.all(Gap.sm + Gap.xs),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Radii.chip),
        border: Border.all(color: fg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, color: fg),
              const SizedBox(width: Gap.sm),
              Expanded(
                child: Text(title,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          if (text != null) ...<Widget>[
            const SizedBox(height: Gap.xs),
            Text(text!, style: const TextStyle(fontSize: 16)),
          ],
          for (final String l in lines)
            Padding(
              padding: const EdgeInsets.only(top: Gap.xs),
              child: Text(l, style: const TextStyle(fontSize: 16)),
            ),
        ],
      ),
    );
  }
}
