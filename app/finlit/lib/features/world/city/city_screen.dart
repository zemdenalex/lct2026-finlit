import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/art/asset_registry.dart';
import '../../../core/art/sprite_anim.dart';
import '../../../core/theme.dart';
import '../../../domain/world/contract.dart';
import '../world_help.dart';
import '../world_layout.dart';
import '../world_routes.dart';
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
  ('moscow-city-a', Offset(62, 124)),
  ('moscow-city-b', Offset(198, 126)),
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

  @override
  State<CityScreen> createState() => _CityScreenState();
}

class _CityScreenState extends State<CityScreen> {
  AssetRegistry? _reg;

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
        'Это город. Нажми на здание — и Финни пойдёт туда.\n\n'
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

  String _hint(CityBuilding? ev) => ev == null
      ? 'Куда пойдём? Нажми на здание.'
      : 'Куда пойдём? В месте «${ev.name}» что-то ждёт — там «!».';

  Widget _map(CityBuilding? ev) => _CityMap(
        registry: _reg,
        eventBuildingId: ev?.id,
        stage: _stage,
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
  /// высоте), справа подсказка и здания кнопками (столбец прокручивается).
  Widget _landscape(BuildContext context, CityBuilding? ev) {
    final TextTheme text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _backButton(),
                    Text('Город',
                        style: AppType.title(20, color: WorldColors.text)),
                  ],
                ),
                Expanded(
                  child: Padding(
                    padding:
                        const EdgeInsets.fromLTRB(Gap.sm, 0, Gap.sm, Gap.xs),
                    child: Center(child: _map(ev)),
                  ),
                ),
              ],
            ),
            const VerticalDivider(
                width: 1, thickness: 1, color: WorldColors.line),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                              Gap.md, Gap.sm + 4, 0, Gap.xs),
                          child: Text(_hint(ev), style: text.bodyLarge),
                        ),
                      ),
                      _helpButton(),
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
                              padding: const EdgeInsets.only(bottom: Gap.sm),
                              child: _button(b, ev),
                            ),
                        ],
                      ),
                    ),
                  ),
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
    return Scaffold(
      appBar: AppBar(
        leading: _backButton(),
        automaticallyImplyLeading: false,
        title: const Text('Город'),
        actions: <Widget>[_helpButton()],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(_hint(ev), style: text.bodyLarge),
              const SizedBox(height: Gap.sm),
              Center(child: _map(ev)),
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
        ),
      ),
    );
  }
}

/// Карта: неподвижная картинка из спрайтов с зонами касания по силуэту.
class _CityMap extends StatefulWidget {
  const _CityMap({
    required this.registry,
    required this.eventBuildingId,
    required this.stage,
    required this.onOpen,
    required this.onEvent,
  });

  final AssetRegistry? registry;
  final String? eventBuildingId;
  final WorldStage stage;
  final ValueChanged<CityBuilding> onOpen;
  final ValueChanged<CityBuilding> onEvent;

  // Шаг сетки 2:1 чуть шире спрайтов (≈ 106–122 px): между зданиями улицы.
  static const double tileW = 136;
  static const double tileH = 68;

  /// Коробка под спрайт, пока арт не пришёл (и для нарезки зон касания).
  static const Size box = Size(122, 82);

  /// Место над картой для «!».
  static const double topPad = 40;

  @override
  State<_CityMap> createState() => _CityMapState();
}

class _CityMapState extends State<_CityMap> {
  /// Реальные размеры спрайтов и их альфа — для попадания в силуэт.
  final Map<String, _Alpha> _alpha = <String, _Alpha>{};
  AssetRegistry? _loadedFor;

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

  @override
  void didUpdateWidget(_CityMap old) {
    super.didUpdateWidget(old);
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
  int _scale(BoxConstraints c, Size base) {
    int k = c.maxWidth.isFinite ? (c.maxWidth / base.width).floor() : 3;
    if (c.maxHeight.isFinite) {
      final int kh = (c.maxHeight / base.height).floor();
      if (kh < k) k = kh;
    }
    return k < 1 ? 1 : (k > 3 ? 3 : k);
  }

  /// Нижний центр клетки (якорь спрайта) в пикселях карты при 1×.
  Offset _anchor(CityBuilding b) => Offset(
        _CityMap.box.width / 2 +
            _CityMap.tileW / 2 +
            (b.col - b.row) * _CityMap.tileW / 2,
        _CityMap.topPad +
            _CityMap.box.height +
            (b.col + b.row) * _CityMap.tileH / 2,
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
          final Size base = Size(
            _CityMap.tileW + _CityMap.box.width,
            _CityMap.topPad + _CityMap.box.height + 2 * _CityMap.tileH + 8,
          );
          final int k = _scale(c, base);
          final AssetRegistry? reg = widget.registry;
          final List<Widget> layers = <Widget>[
            Positioned.fill(
              child: CustomPaint(
                painter: _GroundPainter(
                  k: k.toDouble(),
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
                    child: PixelImage(reg?.building(id), scale: k.toDouble()),
                  ),
                ),
              ));
            }
          }
          for (final CityBuilding b in _backToFront) {
            final Rect r = _rect(b);
            layers.add(Positioned(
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
                      scale: k.toDouble(),
                      fallback: _NoArt(b),
                    ),
                  ),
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
              top: r.top * k - side + 6,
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
              final CityBuilding? b = _hit(d.localPosition / k.toDouble());
              if (b != null) widget.onOpen(b);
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
    for (final Offset a in anchors) {
      canvas.drawPath(diamond(a, 10), grass);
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
