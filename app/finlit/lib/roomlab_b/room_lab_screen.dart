import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../core/world_theme.dart';
import '../data/storage.dart';
import 'art.dart';
import 'camera.dart';
import 'iso.dart';
import 'model.dart';
import 'path.dart';
import 'room_painter.dart';

/// Room-lab B: a big iso room (12×10, tile 48×24) with a live camera, free
/// placement on the grid and Finni walking. Demo only, not part of the
/// release.
class RoomLabScreen extends StatefulWidget {
  const RoomLabScreen({super.key, required this.storage, this.loadArt = true});

  final Storage storage;

  /// Off in widget tests (image decoding needs a real engine).
  final bool loadArt;

  static const String saveKey = 'roomlab_b_layout';

  @override
  State<RoomLabScreen> createState() => _RoomLabScreenState();
}

class _Drag {
  _Drag(this.origin, this.ghost, this.grabX, this.grabY);
  final Placed origin;
  Placed ghost;
  final double grabX;
  final double grabY;
  bool ok = true;
}

class _RoomLabScreenState extends State<RoomLabScreen>
    with SingleTickerProviderStateMixin {
  final RoomFrame frame = RoomFrame(cols: 12, rows: 10, wallH: 120);
  RoomModel model = RoomModel.initial();
  final LabArt art = LabArt();
  RoomCamera? camera;
  int artVersion = 0;
  Size viewport = Size.zero;

  bool editing = true;
  bool night = false;
  int? selectedUid;
  _Drag? drag;

  // Finni.
  double hx = 1.5;
  double hy = 7.5;
  bool facingLeft = false;
  double phase = 0;
  List<Cell> route = <Cell>[];
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;

  Offset _lastFocal = Offset.zero;
  double _lastScale = 1;

  @override
  void initState() {
    super.initState();
    unawaited(_restore());
    if (widget.loadArt) unawaited(_loadArt());
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final Map<String, Object?>? saved =
        await widget.storage.read(RoomLabScreen.saveKey);
    if (saved == null || !mounted) return;
    setState(() => model = RoomModel.fromJson(saved));
  }

  Future<void> _save() =>
      widget.storage.write(RoomLabScreen.saveKey, model.toJson());

  Future<ui.Image?> _image(String path) async {
    try {
      final ByteData data = await rootBundle.load(path);
      final ui.Codec codec =
          await ui.instantiateImageCodec(data.buffer.asUint8List());
      return (await codec.getNextFrame()).image;
    } on Object {
      return null;
    }
  }

  Future<void> _loadArt() async {
    // Only paths that are in the bundle: no 404s in the browser console.
    final Set<String> have;
    try {
      have = (await AssetManifest.loadFromAssetBundle(rootBundle))
          .listAssets()
          .toSet();
    } on Object {
      return;
    }
    for (final ItemDef d in catalog) {
      // Denis's new iso art wins over the game's sprites.
      final String custom = 'assets/art/roomlab_b/${d.id}@3x.png';
      final String? sprite = d.sprite;
      final String? path = have.contains(custom)
          ? custom
          : (sprite != null && have.contains(sprite) ? sprite : null);
      if (path == null) continue;
      final ui.Image? img = await _image(path);
      if (img != null) art.items[d.id] = img;
    }
    const String hero = 'assets/art/hires/finni/finni-a1-1@4x.png';
    if (have.contains(hero)) art.hero = await _image(hero);
    if (mounted) setState(() => artVersion++);
  }

  // ── camera ──

  void _ensureCamera(Size vp) {
    if (vp == viewport && camera != null) return;
    final bool first = camera == null;
    viewport = vp;
    camera = first ? _fit(vp) : camera!.clamp(vp, frame.size);
  }

  /// Whole room clear of the hint (top) and camera buttons (right); narrow
  /// portrait phones start closer — the room is panned with a finger.
  RoomCamera _fit(Size vp) => RoomCamera.fit(vp, frame.size,
      insets: const EdgeInsets.fromLTRB(8, 30, 64, 8),
      zoom: vp.width < vp.height ? 1.3 : 1);

  void _center() => setState(() => camera = _fit(viewport));

  void _zoom(double f, [Offset? focal]) => setState(() =>
      camera = camera!.move(viewport, frame.size, factor: f, focal: focal));

  // ── Finni ──

  (double, double) get _heroPos => (hx, hy);

  void _walkTo(Cell target) {
    final List<List<bool>> blocked = model.blockedGrid();
    final Cell start = (hx.floor(), hy.floor());
    final Cell? goal = walkTarget(blocked, start, target);
    if (goal == null) return _say('Финни некуда идти');
    final List<Cell>? path = findPath(blocked, start, goal);
    if (path == null) return _say('Туда не пройти');
    // The path starts with Finni's own cell: he first returns to its
    // centre, so a re-route mid-step never cuts a furniture corner.
    setState(() => route = path);
    if (!_ticker.isActive) {
      _last = Duration.zero;
      unawaited(_ticker.start());
    }
  }

  void _tick(Duration t) {
    final double dt =
        _last == Duration.zero ? 1 / 60 : (t - _last).inMicroseconds / 1e6;
    _last = t;
    if (route.isEmpty) {
      _ticker.stop();
      setState(() => phase = 0);
      return;
    }
    const double speed = 3.2; // cells per second
    // Real elapsed time (capped): a slow device walks as fast, in bigger
    // steps, possibly through several cells in one frame.
    double left = speed * math.min(dt, 0.25);
    setState(() {
      phase += left * 4;
      while (left > 0 && route.isNotEmpty) {
        final Cell next = route.first;
        final double tx = next.$1 + 0.5, ty = next.$2 + 0.5;
        final double dx = tx - hx, dy = ty - hy;
        final double dist = math.sqrt(dx * dx + dy * dy);
        if ((dx - dy).abs() > 1e-6) facingLeft = (dx - dy) < 0;
        if (dist <= left) {
          hx = tx;
          hy = ty;
          left -= dist;
          route.removeAt(0);
        } else {
          hx += dx / dist * left;
          hy += dy / dist * left;
          left = 0;
        }
      }
    });
  }

  // ── placement ──

  Placed? get _selected =>
      model.items.where((Placed i) => i.uid == selectedUid).firstOrNull;

  void _changed() {
    unawaited(_save());
    // Furniture dropped on Finni: he steps off to the nearest free cell.
    final List<List<bool>> b = model.blockedGrid();
    final int cx = hx.floor(), cy = hy.floor();
    if (route.isEmpty && b[cx][cy]) {
      final Cell? free = walkTarget(b, (cx, cy), (cx, cy + 1));
      if (free != null && free != (cx, cy)) _walkTo(free);
    }
  }

  Placed _moved(Placed base, Offset world, double grabX, double grabY) {
    final Placed g = base.copy();
    final IsoProj p = frame.proj;
    if (base.def.layer == ItemLayer.wall) {
      final WallSide side =
          world.dx < p.origin.dx ? WallSide.left : WallSide.right;
      final (double u, double _) =
          side == WallSide.left ? p.toLeftWall(world) : p.toRightWall(world);
      g.side = side;
      g.x = (u - grabX).round();
      return g;
    }
    final (double x, double y) = p.toGrid(world);
    g.x = (x - grabX).round();
    g.y = (y - grabY).round();
    return g;
  }

  void _startDrag(Offset local) {
    if (!editing) return;
    final Offset world = camera!.toWorld(local);
    final Placed? hit = hitItem(frame, model, art, world, hero: _heroPos);
    if (hit == null) return;
    final IsoProj p = frame.proj;
    final double gx, gy;
    if (hit.def.layer == ItemLayer.wall) {
      final (double u, double _) = hit.side == WallSide.left
          ? p.toLeftWall(world)
          : p.toRightWall(world);
      gx = u - hit.x;
      gy = 0;
    } else {
      final (double x, double y) = p.toGrid(world);
      gx = x - hit.x;
      gy = y - hit.y;
    }
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      selectedUid = hit.uid;
      drag = _Drag(hit.copy(), hit.copy(), gx, gy);
    });
  }

  void _moveDrag(Offset local) {
    final _Drag? d = drag;
    if (d == null) return;
    final Placed g = _moved(d.origin, camera!.toWorld(local), d.grabX, d.grabY);
    setState(() {
      d.ghost = g;
      d.ok = model.canPlace(g, ignoreUid: g.uid);
    });
  }

  void _endDrag() {
    final _Drag? d = drag;
    if (d == null) return;
    setState(() {
      if (d.ok) {
        final Placed it =
            model.items.firstWhere((Placed i) => i.uid == d.origin.uid);
        it
          ..x = d.ghost.x
          ..y = d.ghost.y
          ..side = d.ghost.side;
      }
      drag = null;
    });
    if (!d.ok) _say('Сюда не встанет — вернули на место');
    _changed();
  }

  void _tap(Offset local) {
    final Offset world = camera!.toWorld(local);
    if (!editing) {
      final (int cx, int cy) = frame.proj.toCell(world);
      if (cx < 0 || cy < 0 || cx >= model.cols || cy >= model.rows) return;
      _walkTo((cx, cy));
      return;
    }
    final Placed? hit = hitItem(frame, model, art, world, hero: _heroPos);
    if (hit != null) {
      setState(() => selectedUid = hit.uid == selectedUid ? null : hit.uid);
      return;
    }
    final Placed? sel = _selected;
    if (sel == null) return;
    // Tap on the floor/wall with something selected: move it there.
    final double gx =
        (sel.def.layer == ItemLayer.wall ? sel.def.w : sel.fw) / 2;
    final double gy = sel.fd / 2;
    final Placed g = _moved(sel, world, gx, gy);
    if (model.canPlace(g, ignoreUid: g.uid)) {
      setState(() {
        sel
          ..x = g.x
          ..y = g.y
          ..side = g.side;
      });
      _changed();
    } else {
      _say('Сюда не встанет');
    }
  }

  void _rotate() {
    final Placed? sel = _selected;
    if (sel == null) return;
    final Placed g = sel.copy()..rot = !sel.rot;
    if (!model.canPlace(g, ignoreUid: g.uid)) {
      return _say('Повёрнутым не помещается — подвинь');
    }
    setState(() => sel.rot = g.rot);
    _changed();
  }

  void _toShelf() {
    final Placed? sel = _selected;
    if (sel == null) return;
    setState(() {
      model.items.remove(sel);
      selectedUid = null;
    });
    _changed();
  }

  void _fromShelf(ItemDef def) {
    if (model.left(def) <= 0) {
      final Placed? there =
          model.items.where((Placed i) => i.def.id == def.id).firstOrNull;
      setState(() {
        editing = true;
        selectedUid = there?.uid;
      });
      return _say('${def.name}: уже в комнате');
    }
    final (double gx, double gy) =
        frame.proj.toGrid(camera!.toWorld(viewport.center(Offset.zero)));
    final Placed? spot = model.findSpot(def,
        cx: gx.floor().clamp(0, model.cols - 1),
        cy: gy.floor().clamp(0, model.rows - 1));
    if (spot == null) return _say('Нет места для «${def.name}»');
    setState(() {
      model.items.add(spot);
      selectedUid = spot.uid;
      editing = true;
    });
    _changed();
  }

  void _reset() {
    setState(() {
      model = RoomModel.initial();
      selectedUid = null;
      drag = null;
    });
    _changed();
    _say('Комната как в начале');
  }

  void _say(String text) {
    final ScaffoldMessengerState? m = ScaffoldMessenger.maybeOf(context);
    m?.hideCurrentSnackBar();
    m?.showSnackBar(SnackBar(
        content: Text(text), duration: const Duration(milliseconds: 1600)));
  }

  // ── UI ──

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: buildWorldTheme(),
      // Mouse drag scrolls the shelf on the web too.
      child: ScrollConfiguration(
        behavior: const _DragAll(),
        child: Scaffold(
          backgroundColor: WorldColors.night,
          body: SafeArea(
            child: LayoutBuilder(builder: (BuildContext c, BoxConstraints box) {
              final bool side =
                  box.maxWidth > box.maxHeight && box.maxHeight < 560;
              final Widget scene = _scene();
              if (side) {
                return Row(children: <Widget>[
                  Expanded(child: scene),
                  SizedBox(
                    width: math.min(240, box.maxWidth * 0.36),
                    child: _sidePanel(),
                  ),
                ]);
              }
              return Column(children: <Widget>[
                _topBar(),
                Expanded(child: scene),
                if (editing) ...<Widget>[
                  if (_selected != null) _actions(),
                  _shelf(horizontal: true),
                ],
              ]);
            }),
          ),
        ),
      ),
    );
  }

  Widget _modeButton(String label, bool on, VoidCallback tap, String key) =>
      Expanded(
        child: Semantics(
          selected: on,
          button: true,
          child: Material(
            color: on ? WorldColors.gold : WorldColors.raised,
            borderRadius: BorderRadius.circular(WorldRadii.button),
            child: InkWell(
              key: ValueKey<String>(key),
              borderRadius: BorderRadius.circular(WorldRadii.button),
              onTap: tap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Center(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: on ? WorldColors.onGold : WorldColors.text)),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _modes() => Row(children: <Widget>[
        _modeButton('Расставить', editing, () => setState(() => editing = true),
            'lab:mode:edit'),
        const SizedBox(width: 8),
        _modeButton('Жить', !editing, () {
          setState(() {
            editing = false;
            selectedUid = null;
          });
        }, 'lab:mode:live'),
      ]);

  Widget _dayNight() => _camButton(
      night ? Icons.nightlight_round : Icons.wb_sunny_outlined,
      night ? 'Сделать день' : 'Сделать ночь',
      () => setState(() => night = !night),
      'lab:daynight');

  Widget _topBar() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: _modes(),
      );

  Widget _actions() {
    final Placed sel = _selected!;
    final bool canRotate =
        sel.def.layer == ItemLayer.floor || sel.def.layer == ItemLayer.rug;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(children: <Widget>[
        Expanded(
          child: Text(sel.def.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        if (canRotate)
          IconButton(
            key: const ValueKey<String>('lab:rotate'),
            tooltip: 'Повернуть',
            onPressed: _rotate,
            icon: const Icon(Icons.rotate_90_degrees_ccw),
          ),
        IconButton(
          key: const ValueKey<String>('lab:remove'),
          tooltip: 'Убрать на полку',
          onPressed: _toShelf,
          icon: const Icon(Icons.inventory_2_outlined),
        ),
        IconButton(
          key: const ValueKey<String>('lab:done'),
          tooltip: 'Готово',
          onPressed: () => setState(() => selectedUid = null),
          icon: const Icon(Icons.check),
        ),
      ]),
    );
  }

  Widget _shelfTile(ItemDef d) {
    final int left = model.left(d);
    return Semantics(
      button: true,
      label: '${d.name}, на полке $left',
      child: Material(
        color: WorldColors.raised,
        borderRadius: BorderRadius.circular(WorldRadii.tile),
        child: InkWell(
          key: ValueKey<String>('lab:shelf:${d.id}'),
          borderRadius: BorderRadius.circular(WorldRadii.tile),
          onTap: () => _fromShelf(d),
          child: SizedBox(
            width: 76,
            height: 84,
            child: Opacity(
              opacity: left > 0 ? 1 : 0.45,
              child: Column(children: <Widget>[
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                    child: CustomPaint(
                      painter: ItemThumbPainter(d, art, artVersion),
                      size: Size.infinite,
                    ),
                  ),
                ),
                Text(left > 0 ? '×$left' : 'в комнате',
                    style: const TextStyle(
                        fontSize: 13, color: WorldColors.textSoft)),
                const SizedBox(height: 4),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _shelfHeader() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
        child: Row(children: <Widget>[
          const Expanded(
            child: Text('Полка',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          TextButton(
            key: const ValueKey<String>('lab:reset'),
            onPressed: _reset,
            child: const Text('Сбросить'),
          ),
        ]),
      );

  Widget _shelf({required bool horizontal}) {
    if (horizontal) {
      return Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
        _shelfHeader(),
        SizedBox(
          height: 92,
          child: ListView.separated(
            key: const ValueKey<String>('lab:shelf'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            itemCount: catalog.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, int i) => _shelfTile(catalog[i]),
          ),
        ),
      ]);
    }
    return GridView.builder(
      key: const ValueKey<String>('lab:shelf'),
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 84,
          mainAxisExtent: 84,
          crossAxisSpacing: 6,
          mainAxisSpacing: 6),
      itemCount: catalog.length,
      itemBuilder: (_, int i) => _shelfTile(catalog[i]),
    );
  }

  Widget _sidePanel() => ColoredBox(
        color: WorldColors.panel,
        child: Column(children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
            child: _modes(),
          ),
          if (editing) ...<Widget>[
            if (_selected != null) _actions(),
            _shelfHeader(),
            Expanded(child: _shelf(horizontal: false)),
          ] else
            const Expanded(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                    'Нажми на пол — Финни пойдёт туда. Мебель он '
                    'обходит, ковры — нет.',
                    style:
                        TextStyle(fontSize: 15, color: WorldColors.textSoft)),
              ),
            ),
        ]),
      );

  Widget _scene() => LayoutBuilder(
        builder: (BuildContext c, BoxConstraints box) {
          _ensureCamera(Size(box.maxWidth, box.maxHeight));
          final _Drag? d = drag;
          return ClipRect(
            child: Stack(children: <Widget>[
              Positioned.fill(
                child: Listener(
                  onPointerSignal: (PointerSignalEvent e) {
                    if (e is PointerScrollEvent) {
                      _zoom(math.exp(-e.scrollDelta.dy / 400), e.localPosition);
                    }
                  },
                  child: GestureDetector(
                    key: const ValueKey<String>('lab:scene'),
                    behavior: HitTestBehavior.opaque,
                    onScaleStart: (ScaleStartDetails s) {
                      _lastFocal = s.localFocalPoint;
                      _lastScale = 1;
                    },
                    onScaleUpdate: (ScaleUpdateDetails s) {
                      setState(() {
                        camera = camera!.move(viewport, frame.size,
                            delta: s.localFocalPoint - _lastFocal,
                            factor: s.scale / _lastScale,
                            focal: _lastFocal);
                      });
                      _lastFocal = s.localFocalPoint;
                      _lastScale = s.scale;
                    },
                    onTapUp: (TapUpDetails t) => _tap(t.localPosition),
                    onLongPressStart: (LongPressStartDetails l) =>
                        _startDrag(l.localPosition),
                    onLongPressMoveUpdate: (LongPressMoveUpdateDetails l) =>
                        _moveDrag(l.localPosition),
                    onLongPressEnd: (_) => _endDrag(),
                    onLongPressCancel: () => setState(() => drag = null),
                    child: CustomPaint(
                      key: const ValueKey<String>('lab:room'),
                      painter: RoomPainter(
                        frame: frame,
                        model: model,
                        camera: camera!,
                        art: art,
                        editing: editing,
                        night: night,
                        hero: HeroView(hx, hy,
                            facingLeft: facingLeft, phase: phase),
                        selectedUid: selectedUid,
                        ghost: d == null ? null : Ghost(d.ghost, ok: d.ok),
                        dragUid: d?.origin.uid,
                      ),
                      size: Size.infinite,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 12,
                top: 8,
                right: 72,
                child: IgnorePointer(
                  child: Text(
                    editing
                        ? 'Зажми вещь и тащи · щипок — зум'
                        : 'Нажми на пол — Финни пойдёт',
                    style: const TextStyle(
                        fontSize: 14,
                        color: WorldColors.text,
                        shadows: <Shadow>[
                          Shadow(color: Color(0xCC000000), blurRadius: 4)
                        ]),
                  ),
                ),
              ),
              Positioned(right: 8, top: 8, child: _dayNight()),
              Positioned(
                right: 8,
                bottom: 8,
                child: Column(children: <Widget>[
                  _camButton(
                      Icons.add, 'Ближе', () => _zoom(1.25), 'lab:zoom:in'),
                  const SizedBox(height: 6),
                  _camButton(
                      Icons.remove, 'Дальше', () => _zoom(0.8), 'lab:zoom:out'),
                  const SizedBox(height: 6),
                  _camButton(Icons.center_focus_strong, 'По центру', _center,
                      'lab:center'),
                ]),
              ),
            ]),
          );
        },
      );

  Widget _camButton(
          IconData icon, String tip, VoidCallback onTap, String key) =>
      Material(
        color: WorldColors.panel.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(WorldRadii.button),
        child: IconButton(
          key: ValueKey<String>(key),
          tooltip: tip,
          onPressed: onTap,
          icon: Icon(icon),
        ),
      );
}

class _DragAll extends MaterialScrollBehavior {
  const _DragAll();

  @override
  Set<PointerDeviceKind> get dragDevices => PointerDeviceKind.values.toSet();
}
