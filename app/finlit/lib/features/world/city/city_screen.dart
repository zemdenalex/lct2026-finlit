import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/art/asset_registry.dart';
import '../../../core/art/sprite_anim.dart';
import '../../../core/feel.dart';
import '../../../core/theme.dart';
import '../../../domain/world/contract.dart';
import '../finni_walker.dart';
import '../joystick.dart';
import '../onboarding/onboarding_script.dart';
import '../world_help.dart';
import '../world_layout.dart';
import '../world_routes.dart';
import '../home/hud_chips.dart';
import '../world_state.dart';
import '../../../core/world_theme.dart';

/// Куда ведёт здание города: id из `assets/art/registry.json → buildings`
/// → маршрут нового мира (`docs/game/screen-city-iso.md`, «Правила»).
///
/// `home` — возврат в комнату: экран города снимается со стека, если под
/// ним есть что-то, иначе заменяется комнатой.
const Map<String, String> cityBuildingRoutes = <String, String>{
  'home': WorldRoutes.room, // S1
  'grocery': WorldRoutes.shop, // S4
  'job-centre': WorldRoutes.jobs, // S6
  'pet-shop': WorldRoutes.petShop, // S5
  'park': WorldRoutes.leisure, // S8
  'cinema': WorldRoutes.leisure, // S8
  'piggy-bank': WorldRoutes.piggy, // S9
};

/// Здание на карте: подпись, значок запасной кнопки и клетка изометрии.
@immutable
class CityBuilding {
  const CityBuilding(this.id, this.name, this.icon, this.col, this.row);

  final String id;
  final String name;
  final IconData icon;

  /// Клетка на сетке 3 × 3 (без левого и правого углов).
  final int col;
  final int row;

  /// Глубина для painter's algorithm: больше — ближе к зрителю.
  int get depth => col + row;

  String get route => cityBuildingRoutes[id]!;
}

/// Семь зданий в порядке запасного списка.
const List<CityBuilding> cityBuildings = <CityBuilding>[
  CityBuilding('home', 'Дом', Icons.home_rounded, 1, 1),
  CityBuilding('grocery', 'Магазин', Icons.shopping_basket_rounded, 1, 2),
  CityBuilding('job-centre', 'Дом работы', Icons.work_rounded, 0, 1),
  CityBuilding('pet-shop', 'Зоомагазин', Icons.pets_rounded, 2, 1),
  CityBuilding('park', 'Парк', Icons.park_rounded, 0, 0),
  CityBuilding('cinema', 'Кино и кафе', Icons.local_movies_rounded, 1, 0),
  CityBuilding('piggy-bank', 'Копилка', Icons.savings_rounded, 2, 2),
];

/// Башни Москва-Сити за городом: декор стадии «В Москве», не место.
///
/// id в группе `buildings` реестра и низ-центр башни в пикселях карты при 1×.
/// Стоят в дальних углах — за «Домом работы» и «Кино»: рисуются раньше
/// зданий, поэтому ни одно здание не закрывают, и в [_CityMapState._hit]
/// их нет — тап по башне попадает в здание перед ней или никуда.
const List<(String, Offset)> citySkyline = <(String, Offset)>[
  ('moscow-city-a', Offset(80, 231)),
  ('moscow-city-b', Offset(240, 233)),
];

/// S2 · Город: 7 зданий в изометрии, тап по силуэту ведёт в экран здания,
/// «!» — над зданием, где ждёт событие. Под картой — те же здания кнопками
/// (доступность и слабые устройства).
///
/// Здание с «!» — `World.eventBuildingId` (A10): событие недели ждёт выбора.
///
/// Город растёт вместе с Финни: на стадии «В Москве» за домами встают башни
/// Москва-Сити ([citySkyline]). Деревня и город — те же семь зданий.
class CityScreen extends StatefulWidget {
  const CityScreen({super.key});

  /// Размер карты при 1× (масштаб — только целый): сетка, коробка здания,
  /// место над картой для значков и «!».
  static const Size mapBase = _CityMap.base;

  @override
  State<CityScreen> createState() => _CityScreenState();
}

class _CityScreenState extends State<CityScreen> {
  AssetRegistry? _reg;

  /// Куда отведена ручка джойстика — карта ведёт по нему Финни.
  final ValueNotifier<Offset> _stick = ValueNotifier<Offset>(Offset.zero);

  /// Здание, у которого Финни остановился джойстиком: кнопка «войти».
  CityBuilding? _near;

  @override
  void dispose() {
    _stick.dispose();
    super.dispose();
  }

  void _setNear(CityBuilding? b) {
    if (!identical(b, _near) && mounted) setState(() => _near = b);
  }

  /// Полоса внизу под джойстик и кнопку «войти» (Денис, 1001): своё место,
  /// а не поверх карты и списка — ничего нажимаемого не закрывает (ревью
  /// 29.09). С выключенными «Анимациями» джойстика нет — ходьбы нет (ТЗ
  /// 3.6.7); здания, значки и список мест работают как раньше.
  Widget? _stickBar() {
    final bool on = context.motionOnListening;
    final CityBuilding? near = _near;
    if (!on && near == null) return null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.sm, Gap.xs, Gap.sm, Gap.xs),
      child: SizedBox(
        height: 96,
        child: Row(
          children: <Widget>[
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: near == null
                    ? const SizedBox.shrink()
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: _EnterButton(
                          key: const ValueKey<String>('city:near'),
                          building: near,
                          onTap: () => _open(near),
                        ),
                      ),
              ),
            ),
            if (on)
              Joystick(
                key: const ValueKey<String>('city:joystick'),
                size: 96,
                onChanged: (Offset d) => _stick.value = d,
              ),
          ],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    AssetRegistry.load().then((AssetRegistry r) {
      if (mounted) setState(() => _reg = r);
    }, onError: (Object _) {});
  }

  void _open(CityBuilding b) {
    final NavigatorState nav = Navigator.of(context);
    if (b.id == 'home') {
      if (nav.canPop()) {
        nav.pop();
      } else {
        nav.pushReplacementNamed(WorldRoutes.room);
      }
      return;
    }
    // Парк и кино ведут в один экран досуга — он узнаёт место по аргументу.
    nav.pushNamed(b.route, arguments: b.id);
  }

  void _openEvent(CityBuilding b) =>
      Navigator.of(context).pushNamed(WorldRoutes.event, arguments: b.id);

  void _back() {
    final NavigatorState nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacementNamed(WorldRoutes.room);
    }
  }

  /// Здание, где ждёт событие недели, — из мира; без [WorldState] — нет.
  String? get _eventId => maybeWorldState(context)?.world.eventBuildingId;

  /// Стадия роста — из мира; без [WorldState] — деревня.
  WorldStage get _stage =>
      maybeWorldState(context)?.snapshot.stage ?? WorldStage.village;

  CityBuilding? get _eventBuilding {
    final String? id = _eventId;
    for (final CityBuilding b in cityBuildings) {
      if (b.id == id) return b;
    }
    return null;
  }

  void _help() {
    showHelp(
        context,
        'Что здесь?',
        'Это город. Нажми на здание — и Финни дойдёт туда. Или веди '
            'Финни сам джойстиком внизу и жми кнопку у здания. Значок над '
            'зданием говорит, что там делают.\n\n'
            'Дом работы — смены и монеты. Магазин и Зоомагазин — покупки. '
            'Парк и Кино — отдых для 😊. Копилка — цель.\n\n'
            '«!» над зданием — там что-то ждёт. Здания есть и кнопками '
            'в списке мест.');
  }

  Widget _helpButton() => HelpButton(
        key: const ValueKey<String>('city:help'),
        onPressed: _help,
      );

  Widget _backButton() => IconButton(
        key: const ValueKey<String>('city:back'),
        icon: const Icon(Icons.arrow_back_rounded),
        tooltip: 'Назад',
        onPressed: _back,
      );

  /// Подсказка над картой — коротко, для 7–11 лет (корневая сессия, 1014):
  /// из `onboarding.json → city`; файла нет — запасная.
  String _hint(CityBuilding? ev) {
    final OnboardingScript? s = context.read<OnboardingScript?>();
    if (ev == null) return s?.cityHint ?? 'Куда пойдём? Нажми на здание.';
    return s?.cityEvent[ev.id] ?? '${ev.name}: там что-то ждёт!';
  }

  Widget _map(CityBuilding? ev) => _CityMap(
        registry: _reg,
        eventBuildingId: ev?.id,
        stage: _stage,
        profile: maybeWorldState(context)?.profile ?? const WorldProfile(),
        stick: _stick,
        onNear: _setNear,
        onOpen: _open,
        onEvent: _openEvent,
      );

  Widget _button(CityBuilding b, CityBuilding? ev) => _BuildingButton(
        building: b,
        hasEvent: b.id == ev?.id,
        onTap: () => _open(b),
      );

  @override
  Widget build(BuildContext context) {
    final CityBuilding? ev = _eventBuilding;
    return OrientationSplit(
      landscape: (BuildContext context) => _landscape(context, ev),
      portrait: (BuildContext context) => _portrait(context, ev),
    );
  }

  /// Альбомная — основная: карта во всю высоту слева (целый масштаб по
  /// высоте), «Назад» — в её пустом левом верхнем углу; справа «Город»,
  /// подсказка и здания кнопками (столбец прокручивается).
  Widget _landscape(BuildContext context, CityBuilding? ev) {
    final TextTheme text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Stack(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: Gap.sm, vertical: Gap.xs),
                  child: Center(child: _map(ev)),
                ),
                Positioned(left: 0, top: 0, child: _backButton()),
              ],
            ),
            const VerticalDivider(
                width: 1, thickness: 1, color: WorldColors.line),
            // Джойстик — справа внизу, над пустой правой частью кнопок
            // списка: на карте внизу везде здания.
            Expanded(
              child: Column(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        // Показатели — фишками, как в комнате (вариант В); не
                        // на карте: там здания, которые нажимают.
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                              Gap.sm, Gap.sm, Gap.sm, 0),
                          child: _chips(),
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                    Gap.md, Gap.sm, 0, Gap.xs),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    // Заголовок «Город» снят (вариант В): высота — списку мест под
                                    // показателями.
                                    Text(_hint(ev), style: text.bodyLarge),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            key: const ValueKey<String>('city:list'),
                            padding: const EdgeInsets.fromLTRB(
                                Gap.md, Gap.xs, Gap.md, Gap.md),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                for (final CityBuilding b in cityBuildings)
                                  Padding(
                                    padding:
                                        const EdgeInsets.only(bottom: Gap.sm),
                                    child: _button(b, ev),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_stickBar() case final Widget bar) bar,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Портрет: карта, под ней «Все места» столбиком — всё прокручивается.
  Widget _portrait(BuildContext context, CityBuilding? ev) {
    final TextTheme text = Theme.of(context).textTheme;
    // Вместо полосы заголовка (вариант В): «Назад», показатели и «?» —
    // фишками сверху, как в комнате. Не поверх прокрутки: под ними были бы
    // здания карты, которые нажимают.
    return Scaffold(
      body: SafeArea(
        // Джойстик — в своей полосе внизу, под прокруткой.
        child: Column(
          children: <Widget>[
            // «Назад» и «?» — всегда под пальцем (ТЗ 2.5.1.3); полоса не выше
            // прежнего заголовка, чтобы карта не мельчала. Показатели —
            // первыми в прокрутке, над картой.
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.sm, Gap.xs, Gap.sm, 0),
              child: Row(children: <Widget>[
                HudBacking(child: _backButton()),
                const Spacer(),
                HudBacking(child: _helpButton()),
              ]),
            ),
            Expanded(
              child: LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints box) {
                // Окно прокрутки минус подсказка и поля.
                final double fitHeight = box.maxHeight - 96;
                return SingleChildScrollView(
                  padding:
                      const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (maybeWorldState(context) case final WorldState ws)
                        Padding(
                          padding: const EdgeInsets.only(bottom: Gap.sm),
                          child: HudChips(snapshot: ws.snapshot),
                        ),
                      Text(_hint(ev), style: text.bodyLarge),
                      const SizedBox(height: Gap.sm),
                      // Карта целиком в окне, без прокрутки до Копилки (ревью
                      // 29.09); ниже — список мест.
                      ConstrainedBox(
                        constraints:
                            BoxConstraints(maxHeight: math.max(200, fitHeight)),
                        child: Center(child: _map(ev)),
                      ),
                      const SizedBox(height: Gap.md),
                      Text('Все места', style: text.titleMedium),
                      const SizedBox(height: Gap.sm),
                      for (final CityBuilding b in cityBuildings)
                        Padding(
                          padding: const EdgeInsets.only(bottom: Gap.sm),
                          child: _button(b, ev),
                        ),
                    ],
                  ),
                );
              }),
            ),
            if (_stickBar() case final Widget bar) bar,
          ],
        ),
      ),
    );
  }

  /// Показатели города (альбомная, над списком мест) — те же фишки, что в
  /// комнате, и «?»; без мира (отдельный тест экрана) — только «?».
  Widget _chips() {
    final WorldState? ws = maybeWorldState(context);
    if (ws == null) {
      return Align(
          alignment: Alignment.centerRight,
          child: HudBacking(child: _helpButton()));
    }
    return HudChips(snapshot: ws.snapshot, trailing: <Widget>[_helpButton()]);
  }
}

/// Карта: неподвижная картинка из спрайтов с зонами касания по силуэту.
class _CityMap extends StatefulWidget {
  const _CityMap({
    required this.registry,
    required this.eventBuildingId,
    required this.stage,
    required this.profile,
    required this.stick,
    required this.onNear,
    required this.onOpen,
    required this.onEvent,
  });

  final AssetRegistry? registry;
  final String? eventBuildingId;
  final WorldStage stage;

  /// Облик Финни, который ходит по карте.
  final WorldProfile profile;

  /// Ручка джойстика: пока отведена, Финни идёт по земле города.
  final ValueListenable<Offset> stick;

  /// Финни встал у здания (или отошёл — null).
  final ValueChanged<CityBuilding?> onNear;
  final ValueChanged<CityBuilding> onOpen;
  final ValueChanged<CityBuilding> onEvent;

  // Шаг сетки: по ширине — две клетки на карту (320, портрет 360 dp с
  // полями по 16), по высоте — полклетки не меньше самого высокого здания
  // (≈ 84): соседи по диагонали не накрывают друг друга (Денис, 938:
  // «город побольше и просторнее»; ревью 29.09 — «Дом касается Магазина»).
  // Было 136 × 68.
  static const double tileW = 160;
  static const double tileH = 170;

  /// Коробка под спрайт, пока арт не пришёл (и для нарезки зон касания).
  static const Size box = Size(122, 82);

  /// Поле над верхней клеткой. Значок роли и «!» над Парком — внутри его
  /// клетки: клетка выше здания.
  static const double topPad = 8;

  /// Размер карты при 1×.
  static const Size base = Size(2 * tileW, topPad + 3 * tileH + 8);

  /// Значок роли над зданием: диаметр в логических px.
  static const double badge = 32;

  /// Высота Финни на карте при 1×.
  static const double finniHeight = 40;

  @override
  State<_CityMap> createState() => _CityMapState();
}

class _CityMapState extends State<_CityMap>
    with SingleTickerProviderStateMixin {
  /// Реальные размеры спрайтов и их альфа — для попадания в силуэт.
  final Map<String, _Alpha> _alpha = <String, _Alpha>{};
  AssetRegistry? _loadedFor;

  /// У какого здания стоит Финни: выходит из дома, потом — где был.
  CityBuilding _at = cityBuildings.first;

  /// Финни идёт — второе касание ждёт.
  bool _walking = false;

  /// Сколько длится текущий путь (для [FinniWalker]).
  Duration _walk = Duration.zero;

  /// Где Финни, если его водят джойстиком (ноги, px карты при 1×).
  Offset? _free;

  /// Ручка отведена — кадры ходьбы.
  bool _moving = false;

  /// Двигатель джойстика — создаётся при первом касании ручки. 🔴 Не
  /// `late final`: иначе dispose() создавал бы тикер уже после
  /// деактивации (TickerMode ищет предка — падение на Flutter 3.41.7, CI
  /// 29.09), если ручку ни разу не трогали.
  JoystickDriver? _driveOrNull;
  JoystickDriver get _drive =>
      _driveOrNull ??= JoystickDriver(this, onStep: _step);

  /// Скорость хода джойстиком, px карты в секунду: через весь город за ~3 с.
  static const double _speed = 150;

  @override
  void initState() {
    super.initState();
    widget.stick.addListener(_onStick);
  }

  @override
  void didUpdateWidget(_CityMap old) {
    super.didUpdateWidget(old);
    if (!identical(old.stick, widget.stick)) {
      old.stick.removeListener(_onStick);
      widget.stick.addListener(_onStick);
    }
    _loadAlpha();
  }

  @override
  void dispose() {
    widget.stick.removeListener(_onStick);
    _driveOrNull?.dispose();
    super.dispose();
  }

  void _onStick() {
    _drive.set(widget.stick.value);
    if (!_drive.moving && _moving) setState(() => _moving = false);
  }

  /// Точка на земле города: внутри одного из ромбов клеток.
  static bool _onGround(Offset p) {
    for (final CityBuilding b in cityBuildings) {
      final Offset c = _anchorOf(b) - const Offset(0, _CityMap.tileH / 2);
      if ((p.dx - c.dx).abs() / (_CityMap.tileW / 2) +
              (p.dy - c.dy).abs() / (_CityMap.tileH / 2) <=
          1) {
        return true;
      }
    }
    return false;
  }

  /// Шаг от джойстика: по земле; упёрся — скользит вдоль края.
  void _step(double seconds, Offset dir) {
    if (!mounted || _walking) return;
    final Offset from = _free ?? _stand(_at);
    final Offset d = dir * (_speed * seconds);
    Offset to = from + d;
    // Стоит у края земли (у крайнего здания) — ходить можно, лишь бы шаг
    // вёл на землю или вдоль неё; вне земли шаг не делается.
    if (_onGround(from)) {
      if (!_onGround(to)) to = from + Offset(d.dx, 0);
      if (!_onGround(to)) to = from + Offset(0, d.dy);
      if (!_onGround(to)) to = from;
    }
    CityBuilding? near;
    double best = _CityMap.tileW * 0.3;
    for (final CityBuilding b in cityBuildings) {
      final double dist = (_stand(b) - to).distance;
      if (dist <= best) {
        best = dist;
        near = b;
      }
    }
    setState(() {
      _free = to;
      _moving = true;
      _walk = Duration.zero;
      if (near != null) _at = near;
    });
    widget.onNear(near);
  }

  /// Путь по карте: в пределах секунды (ТЗ §3.4 — отклик ≤ 1 с).
  static const int _walkMinMs = 350;
  static const int _walkMaxMs = 850;

  Duration _walkTime(CityBuilding from, CityBuilding to) {
    final double t = (_stand(to) - _stand(from)).distance / _CityMap.base.width;
    return Duration(
        milliseconds:
            (_walkMinMs + (_walkMaxMs - _walkMinMs) * t.clamp(0.0, 1.0))
                .round());
  }

  /// Где Финни стоит у здания (ноги, px карты при 1×): на улице справа от
  /// его переднего угла, чуть ближе к зрителю — перед зданием, не за ним.
  Offset _stand(CityBuilding b) =>
      _anchor(b) + const Offset(_CityMap.tileW * 0.26, 2);

  /// Тап по зданию на карте: Финни идёт туда, потом экран здания.
  /// «Анимации» выкл. или Финни уже там — сразу.
  Future<void> _walkTo(CityBuilding b) async {
    if (_walking) return;
    final Duration walk = context.motion(_walkTime(_at, b));
    if (_free != null) {
      // Водили джойстиком — от этой точки Финни идёт к зданию.
      setState(() => _free = null);
      widget.onNear(null);
    }
    if (identical(b, _at) || walk == Duration.zero) {
      setState(() {
        _at = b;
        _walk = Duration.zero;
      });
      return widget.onOpen(b);
    }
    setState(() {
      _at = b;
      _walk = walk;
      _walking = true;
    });
    await Future<void>.delayed(walk);
    if (!mounted) return;
    setState(() {
      _walking = false;
      _walk = Duration.zero;
    });
    // Пока Финни шёл, ребёнок открыл место кнопкой списка — город уже
    // закрыт другим экраном, второй переход не нужен.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    widget.onOpen(b);
  }

  /// Финни на карте: облик ребёнка; кадры ходьбы нарисованы для первого
  /// облика — остальные идут своим обликом, покачиваясь.
  Widget _finni(AssetRegistry? reg, bool walking, double k) {
    final WorldProfile p = widget.profile;
    final SpriteRef? sheet = reg?.finni(p.species);
    // Кадры ходьбы своего облика (`finni_walk`, ветка арта), если есть.
    final SpriteRef? walkSheet = reg?.finniWalk(p.species);
    if (walking && walkSheet != null) {
      return SpriteAnim(
          sprite: walkSheet,
          tag: 'walk-${p.look}',
          height: _CityMap.finniHeight * k);
    }
    if (walking &&
        sheet != null &&
        p.look == 1 &&
        (reg?.finniHasTag(p.species, 'walk') ?? false)) {
      return SpriteAnim(
          sprite: sheet, tag: 'walk', height: _CityMap.finniHeight * k);
    }
    final List<String> looks = reg?.finniLooks(p.species) ?? const <String>[];
    final String? still =
        looks.length >= p.look ? looks[p.look - 1] : looks.firstOrNull;
    return SizedBox(
      height: _CityMap.finniHeight * k,
      child: Image.asset(
        still ?? '',
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) =>
            SizedBox.square(dimension: _CityMap.finniHeight * k),
      ),
    );
  }

  /// Дальние первыми: так они и рисуются (painter's algorithm).
  static final List<CityBuilding> _backToFront =
      List<CityBuilding>.of(cityBuildings)
        ..sort((CityBuilding a, CityBuilding b) => a.depth != b.depth
            ? a.depth.compareTo(b.depth)
            : a.col.compareTo(b.col));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadAlpha();
  }

  void _loadAlpha() {
    final AssetRegistry? reg = widget.registry;
    if (reg == null || identical(reg, _loadedFor)) return;
    _loadedFor = reg;
    for (final String id in <String>[
      for (final CityBuilding b in cityBuildings) b.id,
      for (final (String id, Offset _) in citySkyline) id,
    ]) {
      final String? path = reg.building(id);
      if (path == null) continue;
      _Alpha.load(path).then((_Alpha a) {
        if (mounted) setState(() => _alpha[id] = a);
      }, onError: (Object _) {});
    }
  }

  /// Целый масштаб, при котором карта влезает по ширине и — если высота
  /// ограничена (альбомная) — по высоте. 1×…3×, дробного зума нет.
  ///
  /// Не влезает и в 1× (альбомная: карта выше экрана) — дробный масштаб по
  /// высоте: арт зданий высокого разрешения, мельче он не плывёт.
  double _scale(BoxConstraints c, Size base) {
    final double fw = c.maxWidth.isFinite ? c.maxWidth / base.width : 3;
    final double fh = c.maxHeight.isFinite ? c.maxHeight / base.height : 3;
    final double fit = fw < fh ? fw : fh;
    if (fit < 1) return fit;
    final int k = fit.floor();
    return (k > 3 ? 3 : k).toDouble();
  }

  /// Нижний центр клетки (якорь спрайта) в пикселях карты при 1×.
  ///
  /// Сетка 3 × 3 ромбов шириной [_CityMap.tileW] занимает по ширине ровно
  /// две клетки — вся земля внутри карты, края ромбов не вылезают.
  Offset _anchor(CityBuilding b) => _anchorOf(b);

  static Offset _anchorOf(CityBuilding b) => Offset(
        _CityMap.tileW + (b.col - b.row) * _CityMap.tileW / 2,
        _CityMap.topPad + _CityMap.tileH + (b.col + b.row) * _CityMap.tileH / 2,
      );

  Size _spriteSize(CityBuilding b) {
    final _Alpha? a = _alpha[b.id];
    return a == null ? _CityMap.box : a.size;
  }

  /// Прямоугольник спрайта при 1×: якорь — низ-центр.
  Rect _rect(CityBuilding b) {
    final Offset a = _anchor(b);
    final Size s = _spriteSize(b);
    return Rect.fromLTWH(
        a.dx - s.width / 2, a.dy - s.height, s.width, s.height);
  }

  /// От ближнего к дальнему: сперва попадание в непрозрачный пиксель, затем —
  /// в прямоугольник спрайта (альфа ещё не прочитана или тап мимо силуэта).
  CityBuilding? _hit(Offset p) {
    final List<CityBuilding> front = _backToFront.reversed.toList();
    for (final CityBuilding b in front) {
      final _Alpha? a = _alpha[b.id];
      final Rect r = _rect(b);
      if (a != null && r.contains(p) && a.opaqueAt(p - r.topLeft)) return b;
    }
    for (final CityBuilding b in front) {
      if (_rect(b).contains(p)) return b;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints c) {
          const Size base = _CityMap.base;
          final double k = _scale(c, base);
          final AssetRegistry? reg = widget.registry;
          final List<Widget> layers = <Widget>[
            Positioned.fill(
              child: CustomPaint(
                painter: _GroundPainter(
                  k: k,
                  anchors: <Offset>[
                    for (final CityBuilding b in cityBuildings) _anchor(b),
                  ],
                ),
              ),
            ),
          ];
          // Башни — за зданиями, без подписи и касания: это вид, не место.
          // Размер известен только после чтения картинки — до того башни нет.
          if (widget.stage == WorldStage.moscow) {
            for (final (String id, Offset bottom) in citySkyline) {
              final Size? s = _alpha[id]?.size;
              if (s == null) continue;
              layers.add(Positioned(
                key: ValueKey<String>('city:skyline:$id'),
                left: (bottom.dx - s.width / 2) * k,
                top: (bottom.dy - s.height) * k,
                width: s.width * k,
                height: s.height * k,
                // Верх картинки срезан по кадру — растворяем его в небе,
                // чтобы башня уходила вверх, а не обрывалась.
                child: IgnorePointer(
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (Rect r) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[Color(0x00000000), Color(0xFF000000)],
                      stops: <double>[0, 0.3],
                    ).createShader(r),
                    child: PixelImage(reg?.building(id), scale: k),
                  ),
                ),
              ));
            }
          }
          // Финни: у здания, где он сейчас, или там, куда довёл джойстик.
          // Простое 2.5D: здание, чей низ ниже ног Финни, стоит перед ним.
          // Сменился масштаб (поворот) — Финни встаёт на место сразу.
          final Offset feet = _free ?? _stand(_at);
          final Widget finniLayer = KeyedSubtree(
            key: ValueKey<String>('city:finni:frame:$k'),
            child: FinniWalker(
              key: const ValueKey<String>('city:finni'),
              at: feet * k,
              duration: _free != null ? Duration.zero : _walk,
              bob: 2.0 * k,
              builder: (bool walking) => IgnorePointer(
                child: ExcludeSemantics(
                  child: _finni(reg, walking || _moving, k),
                ),
              ),
            ),
          );
          bool finniPlaced = false;
          for (final CityBuilding b in _backToFront) {
            if (!finniPlaced && _anchor(b).dy > feet.dy) {
              layers.add(finniLayer);
              finniPlaced = true;
            }
            final Rect r = _rect(b);
            layers.add(Positioned(
              key: ValueKey<String>('city:layer:${b.id}'),
              left: r.left * k,
              top: r.top * k,
              width: r.width * k,
              height: r.height * k,
              child: Semantics(
                button: true,
                label: b.name,
                onTap: () => widget.onOpen(b),
                excludeSemantics: true,
                child: KeyedSubtree(
                  key: ValueKey<String>('city:building:${b.id}'),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: PixelImage(
                      reg?.building(b.id),
                      scale: k,
                      fallback: _NoArt(b),
                    ),
                  ),
                ),
              ),
            ));
          }
          if (!finniPlaced) layers.add(finniLayer);
          // Значок роли над каждым зданием: что там делают (разведка 29.09,
          // §3). Касание — то же, что по зданию; для TalkBack здание уже
          // кнопка со словом.
          for (final CityBuilding b in cityBuildings) {
            final Rect r = _rect(b);
            const double d = _CityMap.badge;
            layers.add(Positioned(
              key: ValueKey<String>('city:icon:${b.id}'),
              left: r.center.dx * k - d / 2,
              top: r.top * k - d / 2,
              width: d,
              height: d,
              child: ExcludeSemantics(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _walkTo(b),
                  child: _RoleBadge(b),
                ),
              ),
            ));
          }
          final String? evId = widget.eventBuildingId;
          for (final CityBuilding b in cityBuildings) {
            if (b.id != evId) continue;
            final Rect r = _rect(b);
            const double side = 48;
            layers.add(Positioned(
              left: r.center.dx * k - side / 2,
              top: r.top * k - _CityMap.badge / 2 - side + 4,
              width: side,
              height: side,
              child: _EventMarker(
                key: ValueKey<String>('city:event:${b.id}'),
                label: 'Событие: ${b.name}',
                onTap: () => widget.onEvent(b),
              ),
            ));
          }
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (TapUpDetails d) {
              final CityBuilding? b = _hit(d.localPosition / k);
              if (b != null) _walkTo(b);
            },
            child: SizedBox(
              key: const ValueKey<String>('city:map'),
              width: base.width * k,
              height: base.height * k,
              child: Stack(clipBehavior: Clip.none, children: layers),
            ),
          );
        },
      );
}

/// Земля под зданиями: клетки-ромбы и тропинки между ними.
class _GroundPainter extends CustomPainter {
  _GroundPainter({required this.k, required this.anchors});

  final double k;
  final List<Offset> anchors;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint grass = Paint()
      ..color = SceneColors.leaf.withValues(alpha: 0.35)
      ..isAntiAlias = false;
    final Paint path = Paint()
      ..color = SceneColors.wallLine
      ..isAntiAlias = false;
    const double w = _CityMap.tileW, h = _CityMap.tileH;
    Path diamond(Offset bottom, double shrink) {
      final Offset c = bottom.translate(0, -h / 2);
      final double hw = w / 2 - shrink, hh = h / 2 - shrink / 2;
      return Path()
        ..moveTo(c.dx * k, (c.dy - hh) * k)
        ..lineTo((c.dx + hw) * k, c.dy * k)
        ..lineTo(c.dx * k, (c.dy + hh) * k)
        ..lineTo((c.dx - hw) * k, c.dy * k)
        ..close();
    }

    for (final Offset a in anchors) {
      canvas.drawPath(diamond(a, 0), path);
    }
    // Трава внутри клетки, по краям — дорожки, по ним ходит Финни.
    for (final Offset a in anchors) {
      canvas.drawPath(diamond(a, 18), grass);
    }
  }

  @override
  bool shouldRepaint(_GroundPainter old) => old.k != k;
}

/// «!» над зданием с событием: отдельная цель касания 48 × 48.
class _EventMarker extends StatelessWidget {
  const _EventMarker({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap:
            onTap, // иначе excludeSemantics отсекает касание: TalkBack не нажмёт
        child: Material(
          type: MaterialType.transparency,
          child: InkResponse(
            onTap: onTap,
            radius: 24,
            child: Center(
              child: Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: WorldColors.gold,
                  shape: BoxShape.circle,
                  border: Border.all(color: WorldColors.goldEdge, width: 2),
                ),
                child: const Text(
                  '!',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    color: WorldColors.onGold,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    height: 1,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Значок роли над зданием: круг панели с золотой каймой и значком того, что
/// там делают (тот же, что у кнопки в списке).
class _RoleBadge extends StatelessWidget {
  const _RoleBadge(this.building);

  final CityBuilding building;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: WorldColors.panel,
          shape: BoxShape.circle,
          border: Border.all(color: WorldColors.gold, width: 2),
        ),
        child: Center(
          child: Icon(building.icon, size: 18, color: WorldColors.text),
        ),
      );
}

/// Кнопка «войти» у здания, где Финни остановился джойстиком: значок и
/// название здания, не ниже 48 dp.
class _EnterButton extends StatelessWidget {
  const _EnterButton({super.key, required this.building, required this.onTap});

  final CityBuilding building;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: WorldColors.raised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.chip),
          side: const BorderSide(color: WorldColors.gold, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
                minHeight: TapSize.min, minWidth: TapSize.min),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(building.icon, size: 20, color: WorldColors.text),
                  const SizedBox(width: Gap.xs),
                  Text(building.name,
                      maxLines: 1,
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: WorldColors.text)),
                ],
              ),
            ),
          ),
        ),
      );
}

/// Заглушка, пока арт не загружен или его нет в реестре.
class _NoArt extends StatelessWidget {
  const _NoArt(this.building);

  final CityBuilding building;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: WorldColors.panel.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(Radii.chip),
        ),
        child: Center(child: Icon(building.icon, color: WorldColors.text)),
      );
}

/// Запасной вход: здание кнопкой со значком и подписью.
class _BuildingButton extends StatelessWidget {
  const _BuildingButton({
    required this.building,
    required this.hasEvent,
    required this.onTap,
  });

  final CityBuilding building;
  final bool hasEvent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton(
        key: ValueKey<String>('city:button:${building.id}'),
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(TapSize.min),
          alignment: Alignment.centerLeft,
          padding:
              const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm),
        ),
        child: Row(
          children: <Widget>[
            Icon(building.icon),
            const SizedBox(width: Gap.sm),
            Expanded(child: Text(building.name)),
            if (hasEvent)
              Semantics(
                label: 'есть событие',
                child: Container(
                  key: ValueKey<String>('city:button-event:${building.id}'),
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: WorldColors.gold,
                    shape: BoxShape.circle,
                  ),
                  child: const ExcludeSemantics(
                    child: Text(
                      '!',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        color: WorldColors.onGold,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}

/// Альфа-канал спрайта здания: попадание тапа в силуэт, а не в коробку.
class _Alpha {
  _Alpha(this.width, this.height, this._rgba, this.density);

  final int width;
  final int height;
  final Uint8List _rgba;

  /// Пикселей картинки на логический пиксель (`@4x` в имени файла).
  final double density;

  /// Размер на карте при 1×, в логических пикселях.
  Size get size => Size(width / density, height / density);

  static final Map<String, Future<_Alpha>> _cache = <String, Future<_Alpha>>{};

  static Future<_Alpha> load(String path) => _cache[path] ??= () async {
        final ByteData data = await rootBundle.load(path);
        final ui.Codec codec =
            await ui.instantiateImageCodec(data.buffer.asUint8List());
        final ui.Image img = (await codec.getNextFrame()).image;
        final ByteData? px =
            await img.toByteData(format: ui.ImageByteFormat.rawRgba);
        final _Alpha a = _Alpha(
          img.width,
          img.height,
          px?.buffer.asUint8List() ?? Uint8List(0),
          artDensity(path),
        );
        img.dispose();
        return a;
      }();

  /// Непрозрачен ли пиксель в точке [p] (в логических пикселях спрайта).
  bool opaqueAt(Offset p) {
    final int x = (p.dx * density).floor(), y = (p.dy * density).floor();
    if (x < 0 || y < 0 || x >= width || y >= height) return false;
    final int i = (y * width + x) * 4 + 3;
    return i < _rgba.length && _rgba[i] > 16;
  }
}
