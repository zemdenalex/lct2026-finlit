import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/icons.dart';
import '../../../core/theme.dart';
import '../../../domain/world/contract.dart';
import '../world_help.dart';
import '../world_routes.dart';
import '../world_layout.dart';
import '../world_state.dart';
import 'plan_sheet.dart';
import 'room_scene.dart';
import 'world_hud.dart';
import '../../../core/world_theme.dart';
import '../pic_text.dart';

/// S1 — комната Финни сбоку, HUD, карточки «Цель» и «Сейчас»
/// (`docs/game/screen-home-room.md`).
///
/// 🔴 Всё на 360 × 640 без прокрутки и при шрифте 1,3 без обрезки
/// (ТЗ 2.5.3.1): комната берёт остаток высоты и масштабируется целым шагом.
class RoomScreen extends StatefulWidget {
  const RoomScreen({super.key});

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

/// Ближайший шаг для карточки «Сейчас» (ТЗ 3.6.2).
class _NextStep {
  const _NextStep(this.text, this.action, this.onTap);

  final String text;
  final String action;
  final VoidCallback onTap;
}

class _RoomScreenState extends State<RoomScreen> {
  late final Future<RoomArt> _art = RoomArt.load();
  bool _petAwake = false;

  WorldState get _state => context.read<WorldState>();

  void _say(String text) {
    final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m.showSnackBar(SnackBar(content: Text(text)));
  }

  void _sayResult(WorldResult r) =>
      _say(r.nextStep == null ? r.reason : '${r.reason} ${r.nextStep}');

  Future<void> _go(String route) => Navigator.of(context).pushNamed(route);

  // ───────────────────────────── действия ─────────────────────────────

  Future<void> _plan() async {
    final WorldState s = _state;
    if (s.phase == WeekPhase.weekStart) {
      final WorldResult r = s.act((World w) => w.startWeek());
      if (!r.ok) return _sayResult(r);
    }
    if (s.phase != WeekPhase.planning) {
      final ResourceSnapshot snap = s.snapshot;
      return _say('План на эту неделю уже есть: нужно ${snap.need}, '
          'хочу ${snap.want}, в копилке ${snap.goal}.');
    }
    final WorldResult? r = await showPlanSheet(context, s);
    if (r != null && mounted) _sayResult(r);
  }

  Future<void> _startWeek() async {
    final WorldResult r = _state.act((World w) => w.startWeek());
    _sayResult(r);
    if (r.ok && _state.phase == WeekPhase.planning) await _plan();
  }

  Future<void> _sleep() async {
    final WorldState s = _state;
    final ResourceSnapshot snap = s.snapshot;
    final int short = snap.weeklyBill - (snap.need + snap.want + snap.free);
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: const Text('Лечь спать?'),
        content: PicText(<String>[
          'Неделя закончится сейчас. '
              '⚡ осталось ${WorldHud.energyText(snap.energy)}.',
          if (short > 0)
            '${s.finniName}: «На счета не хватает $short. '
                'Может, сначала возьмём смену?»',
        ].join('\n\n')),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: const Text('Ещё нет')),
          TextButton(
              key: const ValueKey<String>('sleep:confirm'),
              onPressed: () => Navigator.of(c).pop(true),
              child: const Text('Спать')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final WorldResult r = s.act((World w) => w.sleep());
    if (!r.ok) return _sayResult(r);
    await showDialog<void>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: const Text('Спокойной ночи'),
        content: Text(
            r.nextStep == null ? r.reason : '${r.reason}\n\n${r.nextStep}'),
        actions: <Widget>[
          TextButton(
              key: const ValueKey<String>('sleep:next'),
              onPressed: () => Navigator.of(c).pop(),
              child: const Text('К итогам')),
        ],
      ),
    );
    if (mounted) await _go(WorldRoutes.review);
  }

  void _tapPet(String petId) {
    setState(() => _petAwake = true);
    _sayResult(_state.act((World w) => w.petTap(petId)));
  }

  /// Тап по Финни — причина настроения одной фразой от мира (ТЗ 2.5.10.3).
  void _tapFinni() => _say(_state.snapshot.moodReason.text);

  void _help() {
    showHelp(
        context,
        'Что здесь?',
        'Это дом Финни.\n\n'
            'Вверху: монеты, которые можно тратить, копилка на цель, '
            'силы на неделю и настроение. Нажми на любое — Финни '
            'объяснит.\n\n'
            '«Сейчас» подсказывает следующий шаг. «В город» — работа, '
            'покупки и отдых. «Спать» — закончить неделю пораньше и '
            'получить бонус.\n\n'
            'Нажми на Финни — он скажет, как себя чувствует.\n\n'
            'Ползунки вверху — звук и анимации. Замок — раздел для '
            'взрослого.');
  }

  /// Неделя идёт, и сил хватает хотя бы на одно дело (смену или досуг).
  ///
  /// Одно условие на подсказку «Сейчас» и на выбор золотой кнопки: пока
  /// можно действовать, главное действие — «В город», а «Спать» тихая;
  /// когда нельзя — золотой становится «Спать» (`docs/design-system.md`
  /// §1 п. 6: одна золотая кнопка — главное действие).
  static bool canAct(WorldState s) =>
      s.phase == WeekPhase.living &&
      s.snapshot.energy + 1e-9 >= s.world.cheapestActionEnergy;

  _NextStep _nextStep(WorldState s) {
    final ResourceSnapshot snap = s.snapshot;
    final int money = snap.need + snap.want + snap.free;
    return switch (s.phase) {
      WeekPhase.onboarding => _NextStep('Познакомься с Финни и выбери цель',
          'Начать', () => _go(WorldRoutes.onboarding)),
      WeekPhase.weekStart =>
        _NextStep('Новая неделя! Получи карманные', 'Начать', _startWeek),
      WeekPhase.planning => _NextStep(
          'Составь план недели: разложи ${snap.unallocated}', 'План', _plan),
      WeekPhase.review => _NextStep('Неделя кончилась — посмотри итоги',
          'Итоги', () => _go(WorldRoutes.review)),
      WeekPhase.living when !canAct(s) =>
        _NextStep('Сил на дела не осталось — пора спать', 'Спать', _sleep),
      WeekPhase.living when money < snap.weeklyBill => _NextStep(
          'На счета не хватает ${snap.weeklyBill - money} — возьми смену',
          'Задания',
          () => _go(WorldRoutes.jobs)),
      WeekPhase.living => _NextStep('Сходи в город: работа, покупки, отдых',
          'В город', () => _go(WorldRoutes.city)),
    };
  }

  // ─────────────────────────────── вид ───────────────────────────────

  @override
  Widget build(BuildContext context) {
    final WorldState s = context.watch<WorldState>();
    final ResourceSnapshot snap = s.snapshot;
    final WorldProfile profile = s.profile;
    final WeekPhase phase = s.phase;
    final _NextStep next = _nextStep(s);
    final List<String> decor = decorToShow(snap.owned);

    // Правая кнопка — действие фазы: начать, план, спать, итоги.
    final (String, VoidCallback) main = switch (phase) {
      WeekPhase.onboarding => ('Начать', () => _go(WorldRoutes.onboarding)),
      WeekPhase.weekStart => ('Неделя', _startWeek),
      WeekPhase.planning => ('План', _plan),
      WeekPhase.living => ('Спать', _sleep),
      WeekPhase.review => ('Итоги', () => _go(WorldRoutes.review)),
    };

    final Widget hud = WorldHud(
      snapshot: snap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // Раздел взрослого (S14, ТЗ 2.5.12) — за барьером на самом
          // экране; оттуда же режим проверки (S16).
          IconButton(
            key: const ValueKey<String>('room:adult'),
            tooltip: 'Взрослым',
            onPressed: () => _go(WorldRoutes.adult),
            icon: const Pictogram(Pic.lock, size: 26, color: WorldColors.text),
          ),
          // Звук и анимации (ТЗ 3.6.7) — ребёнку, без барьера: выключить
          // движение или щелчок должен уметь сам играющий.
          IconButton(
            key: const ValueKey<String>('room:settings'),
            tooltip: 'Настройки',
            constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
            onPressed: () => _go(WorldRoutes.settings),
            icon:
                const Pictogram(Pic.sliders, size: 26, color: WorldColors.text),
          ),
          HelpButton(
            key: const ValueKey<String>('room:help'),
            onPressed: _help,
          ),
        ],
      ),
    );
    final Widget scene = FutureBuilder<RoomArt>(
      future: _art,
      builder: (BuildContext context, AsyncSnapshot<RoomArt> a) => RoomScene(
        art: a.data,
        stage: snap.stage,
        species: profile.species,
        idleTag: profile.idleTag,
        finniName: profile.finniName,
        happiness: snap.happiness,
        petId: snap.activePetId,
        petAwake: _petAwake,
        decorIds: decor,
        onFinniTap: _tapFinni,
        onPetTap:
            snap.activePetId == null ? null : () => _tapPet(snap.activePetId!),
      ),
    );
    // Карточка цели: цена · накоплено · осталось (ТЗ 2.5.7.2).
    final String? goalId = snap.activeGoalId;
    final WorldCatalogItem? goal =
        goalId == null ? null : s.world.catalogItem(goalId);
    final int price = goal?.price ?? 0;
    final String goalTitle = goal?.title ?? goalId ?? '';
    final String goalText = goalId == null
        ? 'не выбрана · 🐷 ${snap.saved}'
        : price <= 0
            ? '$goalTitle · накоплено ${snap.saved}'
            : '$goalTitle · ${snap.saved} из $price'
                '${snap.saved >= price ? ' — хватает!' : ', осталось ${price - snap.saved}'}';
    Widget goalCard({bool bar = false}) => _InfoCard(
          key: const ValueKey<String>('room:goal'),
          label: 'Цель',
          text: goalText,
          progress: bar && price > 0
              ? (snap.saved / price).clamp(0.0, 1.0).toDouble()
              : null,
          onTap: () => _go(WorldRoutes.piggy),
        );
    final Widget nowCard = _InfoCard(
      key: const ValueKey<String>('room:now'),
      label: 'Сейчас',
      text: next.text,
      onTap: next.onTap,
    );
    // Золотая — одна: «В город», пока неделя идёт и есть силы на дело;
    // иначе действие фазы («Спать», «План», «Итоги»).
    final bool cityFirst = canAct(s);
    Widget button(
            {required Key key,
            required bool gold,
            required VoidCallback onPressed,
            required Widget child}) =>
        gold
            ? FilledButton(
                key: key,
                style: FilledButton.styleFrom(
                    minimumSize: const Size(0, TapSize.min)),
                onPressed: onPressed,
                child: child)
            : OutlinedButton(key: key, onPressed: onPressed, child: child);
    final Widget buttons = Row(
      children: <Widget>[
        Expanded(
          child: button(
            key: const ValueKey<String>('room:city'),
            gold: cityFirst,
            onPressed: () => _go(WorldRoutes.city),
            child: const _OneLine('В город', pic: Pic.city),
          ),
        ),
        const SizedBox(width: Gap.sm),
        Expanded(
          child: button(
            key: const ValueKey<String>('room:main'),
            gold: !cityFirst,
            onPressed: main.$2,
            child: _OneLine(main.$1, pic: main.$1 == 'Спать' ? Pic.moon : null),
          ),
        ),
      ],
    );
    Widget bottomBar({required bool compact}) => _BottomBar(
          compact: compact,
          onPlan: _plan,
          onJobs: () => _go(WorldRoutes.jobs),
          onShop: () => _go(WorldRoutes.shop),
          onPiggy: () => _go(WorldRoutes.piggy),
          onProgress: () => _go(WorldRoutes.history),
        );

    return Scaffold(
      backgroundColor: WorldColors.night,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            hud,
            Expanded(
              child: OrientationSplit(
                // Альбомная — основная: комната слева во всю высоту (целый
                // масштаб ×2 на 640×360), под ней компактная панель; справа
                // столбец с карточками и кнопками.
                landscape: (BuildContext context) => LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints box) {
                    final double side =
                        (box.maxWidth * 0.44).clamp(260.0, 380.0).toDouble();
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Expanded(child: scene),
                              bottomBar(compact: true),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: side,
                          child: Padding(
                            padding: const EdgeInsets.all(Gap.sm),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                goalCard(bar: true),
                                const SizedBox(height: Gap.sm),
                                nowCard,
                                const Spacer(),
                                const SizedBox(height: Gap.sm),
                                buttons,
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                portrait: (BuildContext context) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(child: scene),
                    Padding(
                      padding:
                          const EdgeInsets.fromLTRB(Gap.sm, Gap.sm, Gap.sm, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          goalCard(),
                          const SizedBox(height: Gap.xs),
                          nowCard,
                          const SizedBox(height: Gap.sm),
                          buttons,
                        ],
                      ),
                    ),
                    bottomBar(compact: false),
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

/// Одна строка, которая при крупном шрифте ужимается, а не режется.
///
/// [pic] — векторный значок перед словом цветом текста кнопки: эмодзи на
/// Android 8 и в браузере рисуются системным шрифтом по-разному, а на
/// скриншотах бывают пустыми.
class _OneLine extends StatelessWidget {
  const _OneLine(this.text, {this.pic});

  final String text;
  final Pic? pic;

  @override
  Widget build(BuildContext context) {
    final Widget label = Text(text, maxLines: 1, softWrap: false);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: pic == null
          ? label
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Pictogram(pic!,
                    size: 22,
                    color: IconTheme.of(context).color ?? WorldColors.text),
                const SizedBox(width: Gap.xs),
                label,
              ],
            ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    super.key,
    required this.label,
    required this.text,
    required this.onTap,
    this.progress,
  });

  final String label;
  final String text;
  final VoidCallback onTap;

  /// Полоса накопления под текстом (карточка цели в альбомной).
  final double? progress;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '$label: $text',
        excludeSemantics: true,
        onTap:
            onTap, // иначе excludeSemantics отсекает касание: TalkBack не нажмёт
        child: Material(
          color: WorldColors.panel,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.chip),
            side: const BorderSide(color: WorldColors.line, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: Gap.sm + 4, vertical: Gap.xs + 2),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Text.rich(
                          TextSpan(children: <InlineSpan>[
                            TextSpan(
                                text: '$label: ',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: WorldColors.text)),
                            TextSpan(text: text),
                          ]),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 16,
                              height: 1.25,
                              color: WorldColors.text),
                        ),
                        if (progress != null) ...<Widget>[
                          const SizedBox(height: Gap.xs + 2),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 8,
                              color: WorldColors.goal,
                              backgroundColor: WorldColors.raised,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right,
                      size: 20, color: WorldColors.textSoft),
                ],
              ),
            ),
          ),
        ),
      );
}

/// Нижняя панель: один тап до плана, заданий, покупок, копилки и прогресса
/// (S12, ТЗ 2.5.3.2). «Взрослым» — значок-замок в HUD.
///
/// [compact] — альбомная: высота ровно 48 dp, чтобы комнате над панелью
/// хватило высоты на масштаб ×2.
///
/// Подписи — одного кегля: каждая стоит в коробке ширины самой длинной,
/// и `FittedBox` ужимает все пять одинаково. Раньше каждая ужималась сама,
/// и «Прогресс» выходил мельче «Плана».
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.compact,
    required this.onPlan,
    required this.onJobs,
    required this.onShop,
    required this.onPiggy,
    required this.onProgress,
  });

  final bool compact;
  final VoidCallback onPlan;
  final VoidCallback onJobs;
  final VoidCallback onShop;
  final VoidCallback onPiggy;
  final VoidCallback onProgress;

  /// Высота компактной панели.
  static const double compactHeight = 48;

  static const TextStyle _label = TextStyle(
      fontSize: 14,
      height: 1.15,
      fontWeight: FontWeight.w700,
      color: WorldColors.text);

  /// Ширина самой длинной подписи в [_label] — как её нарисует `Text`.
  static double _widest(BuildContext context, Iterable<String> labels) {
    final TextStyle style = DefaultTextStyle.of(context).style.merge(_label);
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    double widest = 0;
    for (final String l in labels) {
      final TextPainter tp = TextPainter(
        text: TextSpan(text: l, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      if (tp.width > widest) widest = tp.width;
      tp.dispose();
    }
    return widest.ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final List<(String, Pic, String, VoidCallback)> items =
        <(String, Pic, String, VoidCallback)>[
      ('plan', Pic.envelope, 'План', onPlan),
      ('jobs', Pic.task, 'Задания', onJobs),
      ('shop', Pic.shop, 'Покупки', onShop),
      ('piggy', Pic.jar, 'Копилка', onPiggy),
      ('progress', Pic.chart, 'Прогресс', onProgress),
    ];
    final double widest = _widest(
        context, items.map(((String, Pic, String, VoidCallback) i) => i.$3));

    Widget item(String key, Pic icon, String label, VoidCallback onTap) {
      final Widget content = FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Pictogram(icon, size: compact ? 18 : 22, color: WorldColors.text),
            SizedBox(height: compact ? 1 : 2),
            SizedBox(
              width: widest,
              child: Text(label,
                  maxLines: 1,
                  softWrap: false,
                  textAlign: TextAlign.center,
                  style: _label),
            ),
          ],
        ),
      );
      return Expanded(
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          onTap:
              onTap, // иначе excludeSemantics отсекает касание: TalkBack не нажмёт
          child: InkWell(
            key: ValueKey<String>('room:nav:$key'),
            onTap: onTap,
            child: compact
                ? SizedBox(height: compactHeight, child: Center(child: content))
                : ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: TapSize.min),
                    child: Center(child: content),
                  ),
          ),
        ),
      );
    }

    return Material(
      color: WorldColors.panel,
      child: Row(
        children: <Widget>[
          for (final (String key, Pic icon, String label, VoidCallback onTap)
              in items)
            item(key, icon, label, onTap),
        ],
      ),
    );
  }
}
