import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../core/world_theme.dart';
import '../data/storage.dart';
import 'art.dart';
import 'catalog.dart';
import 'iso.dart';
import 'room_model.dart';
import 'room_painter.dart';

/// Room-lab A: an isometric corner room 8x8 with free furniture placement,
/// depth sorting and Finni walking on the cells. A demo, not part of the game.
class RoomLabScreen extends StatefulWidget {
  const RoomLabScreen({super.key, required this.storage, this.art});

  final Storage storage;
  final RoomLabArt? art;

  @override
  State<RoomLabScreen> createState() => _RoomLabScreenState();
}

class _RoomLabScreenState extends State<RoomLabScreen> with SingleTickerProviderStateMixin {
  static const IsoGrid grid = IsoGrid();
  static const String storageKey = 'roomlab_a_layout';
  static const (int, int) heroStart = (5, 6);

  /// Finger lift for drags from the shelf, screen px: the item shows above
  /// the finger, not under it.
  static const double dragLift = 36;

  RoomLayout room = RoomLayout.initial();
  late final RoomLabArt art = widget.art ?? RoomLabArt();
  bool night = false;
  bool targets = false;

  String? selected;
  String? armed; // shelf item chosen by a tap, waiting for a tap in the room
  Placement? ghost;
  bool ghostOk = true;
  String? movingId;
  Offset grabDelta = Offset.zero; // item anchor - finger, grid units
  String? hint;
  Timer? _ghostTimer;

  double hx = heroStart.$1 + 0.5;
  double hy = heroStart.$2 + 0.5;
  List<(int, int)> path = <(int, int)>[];
  bool heroLeft = false;
  double animT = 0;
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;

  double scale = 1;
  Offset cam = Offset.zero;
  final GlobalKey _roomKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    art.addListener(_artChanged);
    if (widget.art == null) unawaited(art.load());
    unawaited(_restore());
  }

  @override
  void dispose() {
    _ticker.dispose();
    _ghostTimer?.cancel();
    art.removeListener(_artChanged);
    super.dispose();
  }

  void _artChanged() {
    if (mounted) setState(() {});
  }

  // ───────────── persistence ─────────────

  Future<void> _restore() async {
    final Map<String, Object?>? saved = await widget.storage.read(storageKey);
    if (saved == null || !mounted) return;
    setState(() {
      room = RoomLayout.fromJson(saved);
      night = saved['night'] == true;
      targets = saved['targets'] == true;
    });
  }

  void _save() {
    unawaited(widget.storage.write(storageKey, <String, Object?>{
      ...room.toJson(),
      'night': night,
      'targets': targets,
    }));
  }

  void _reset() {
    setState(() {
      room = RoomLayout.initial();
      selected = armed = movingId = null;
      ghost = null;
      path = <(int, int)>[];
      hx = heroStart.$1 + 0.5;
      hy = heroStart.$2 + 0.5;
      hint = 'Комната как в начале';
    });
    _ticker.stop();
    _save();
  }

  // ───────────── hero ─────────────

  (int, int) get heroCell => (hx.floor(), hy.floor());

  Set<(int, int)> get heroCells => <(int, int)>{heroCell, if (path.isNotEmpty) path.first};

  int get heroFrame {
    if (path.isEmpty) return RoomLabArt.finniIdle.first;
    final List<int> w = RoomLabArt.finniWalk;
    return w[(animT / 0.16).floor() % w.length];
  }

  void _walkTo((int, int) cell) {
    final Set<(int, int)> blocked = room.blockedCells();
    final (int, int) start = path.isNotEmpty ? path.first : heroCell;
    final List<(int, int)>? next = findPath(start, cell, blocked);
    if (next == null) {
      setState(() => hint = 'Туда Финни не пройти');
      return;
    }
    setState(() {
      path = <(int, int)>[if (path.isNotEmpty) path.first, ...next];
      hint = null;
    });
    if (path.isNotEmpty && !_ticker.isActive) {
      _last = Duration.zero;
      unawaited(_ticker.start());
    }
  }

  /// Keeps the walk valid after the room changed under it.
  void _repath() {
    if (path.isEmpty) return;
    final Set<(int, int)> blocked = room.blockedCells();
    if (!path.any(blocked.contains)) return;
    final (int, int) next = path.first;
    final List<(int, int)>? rest = findPath(next, path.last, blocked);
    path = <(int, int)>[next, ...?rest];
  }

  void _tick(Duration elapsed) {
    final double dt = math.min(0.05, (elapsed - _last).inMicroseconds / 1e6);
    _last = elapsed;
    double left = RoomLabSpec.heroSpeed * dt;
    while (left > 0 && path.isNotEmpty) {
      final double tx = path.first.$1 + 0.5;
      final double ty = path.first.$2 + 0.5;
      final double dx = tx - hx;
      final double dy = ty - hy;
      final double dist = math.sqrt(dx * dx + dy * dy);
      if (dx - dy != 0) heroLeft = dx - dy < 0;
      if (dist <= left) {
        hx = tx;
        hy = ty;
        path.removeAt(0);
        left -= dist;
      } else {
        hx += dx / dist * left;
        hy += dy / dist * left;
        left = 0;
      }
    }
    animT += dt;
    if (path.isEmpty) _ticker.stop();
    setState(() {});
  }

  // ───────────── placement ─────────────

  Offset _toContent(Offset local) => (local - cam) / scale;

  RoomView get view => RoomView(
        grid: grid,
        room: room,
        art: art,
        heroX: hx,
        heroY: hy,
        heroFrame: heroFrame,
        heroLeft: heroLeft,
        ghost: ghost,
        ghostOk: ghostOk,
        hiddenId: movingId,
        selectedId: selected,
        night: night,
        carrying: ghost != null || armed != null,
        targetsMode: targets,
      );

  /// Placement of item [id] whose anchor (footprint centre, or wall centre)
  /// goes to the grid point under [content] shifted by [delta].
  Placement _placementAt(String id, Offset content, {Offset delta = Offset.zero}) {
    final ItemDef def = roomLabById[id]!;
    final ({double x, double y}) g = grid.toGrid(content);
    if (def.isWall) {
      final WallPoint? w = grid.wallAt(content);
      final WallSide side = w?.side ?? (g.x < g.y ? WallSide.left : WallSide.right);
      final double u = (w?.u ?? (side == WallSide.left ? g.y : g.x)) + delta.dx;
      return Placement.wall(id, side, (u - def.wallLen / 2).round());
    }
    final bool flip = room.placed[id]?.flip ?? false;
    final int fw = flip ? def.d : def.w;
    final int fd = flip ? def.w : def.d;
    final (int, int) o = dropOrigin(g.x + delta.dx, g.y + delta.dy, fw, fd);
    final Placement p = Placement.floor(id, o.$1, o.$2, flip: flip);
    if (!targets) return p;
    return snapToTarget(room, p, roomLabTargets, hero: heroCells) ?? p;
  }

  void _preview(Placement p) {
    final PlaceBlock b = room.check(p, hero: heroCells);
    ghost = p;
    ghostOk = b == PlaceBlock.ok;
    hint = ghostOk ? null : _why(b);
  }

  String _why(PlaceBlock b) => switch (b) {
        PlaceBlock.ok => '',
        PlaceBlock.outside => 'Не помещается в комнату',
        PlaceBlock.overlap => 'Место занято',
        PlaceBlock.hero => 'Там стоит Финни',
        PlaceBlock.feature => 'Тут дверь или окно',
      };

  void _commit(Placement p) {
    room.placed[p.id] = p;
    selected = p.id;
    armed = null;
    hint = null;
    _repath();
    _save();
  }

  void _flashGhost(Placement p) {
    _preview(p);
    _ghostTimer?.cancel();
    _ghostTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => ghost = null);
    });
  }

  // ───────────── gestures ─────────────

  void _onTapUp(TapUpDetails d) {
    final Offset c = _toContent(d.localPosition);
    final String? toPlace = armed;
    if (toPlace != null) {
      setState(() {
        final Placement p = _placementAt(toPlace, c);
        if (room.check(p, hero: heroCells) == PlaceBlock.ok) {
          ghost = null;
          _commit(p);
        } else {
          _flashGhost(p);
        }
      });
      return;
    }
    final String? id = hitItem(view, c, rugs: false);
    if (id != null) {
      setState(() {
        selected = selected == id ? null : id;
        hint = null;
      });
      return;
    }
    setState(() => selected = null);
    final (int, int)? cell = grid.cellAt(c);
    if (cell != null) _walkTo(cell);
  }

  void _onPanStart(DragStartDetails d) {
    final Offset c = _toContent(d.localPosition);
    final String? id = hitItem(view, c);
    if (id == null) return;
    final Placement p = room.placed[id]!;
    final ({double x, double y}) g = grid.toGrid(c);
    setState(() {
      movingId = id;
      selected = id;
      armed = null;
      if (p.side != null) {
        final WallPoint? w = grid.wallAt(c);
        grabDelta = Offset(p.u + p.def.wallLen / 2 - (w?.u ?? p.u + p.def.wallLen / 2), 0);
      } else {
        grabDelta = Offset(p.x + p.fw / 2 - g.x, p.y + p.fd / 2 - g.y);
      }
      _preview(p);
    });
  }

  void _onPanUpdate(DragUpdateDetails d) {
    if (movingId == null) return;
    setState(() => _preview(_placementAt(movingId!, _toContent(d.localPosition), delta: grabDelta)));
  }

  void _onPanEnd() {
    if (movingId == null) return;
    setState(() {
      final Placement? p = ghost;
      if (p != null && ghostOk) {
        _commit(p);
      } else {
        hint = hint ?? 'Сюда нельзя';
      }
      ghost = null;
      movingId = null;
    });
  }

  Offset? _shelfDropContent(Offset global) {
    final RenderBox? box = _roomKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return null;
    final Offset local = box.globalToLocal(global);
    return _toContent(local - const Offset(0, dragLift));
  }

  void _onShelfMove(DragTargetDetails<String> d) {
    final Offset? c = _shelfDropContent(d.offset);
    if (c == null) return;
    setState(() => _preview(_placementAt(d.data, c)));
  }

  void _onShelfDrop(DragTargetDetails<String> d) {
    final Offset? c = _shelfDropContent(d.offset);
    setState(() {
      if (c != null) {
        final Placement p = _placementAt(d.data, c);
        if (room.check(p, hero: heroCells) == PlaceBlock.ok) {
          _commit(p);
        } else {
          hint = _why(room.check(p, hero: heroCells));
        }
      }
      ghost = null;
    });
  }

  // ───────────── actions ─────────────

  void _flip() {
    final Placement? p = room.placed[selected];
    if (p == null || p.side != null) return;
    final Placement f = p.flipped();
    setState(() {
      final PlaceBlock b = room.check(f, hero: heroCells);
      if (b == PlaceBlock.ok) {
        room.placed[f.id] = f;
        hint = null;
        _repath();
        _save();
      } else {
        hint = 'После поворота: ${_why(b).toLowerCase()}';
        _flashGhost(f);
      }
    });
  }

  void _stow({required bool delete}) {
    final String? id = selected;
    if (id == null) return;
    setState(() {
      room.placed.remove(id);
      if (delete) room.deleted.add(id);
      selected = null;
      hint = delete ? '${roomLabById[id]!.title}: удалено' : '${roomLabById[id]!.title}: на полке';
    });
    _save();
  }

  void _arm(String id) {
    setState(() {
      armed = armed == id ? null : id;
      selected = null;
      hint = armed == null ? null : (roomLabById[id]!.isWall ? 'Нажми на стену' : 'Нажми на клетку пола');
    });
  }

  // ───────────── UI ─────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: WorldColors.night,
      body: SafeArea(
        child: LayoutBuilder(builder: (BuildContext context, BoxConstraints box) {
          final bool side = box.maxWidth > box.maxHeight && box.maxHeight < 600;
          final Widget main = Column(children: <Widget>[
            _header(),
            Expanded(child: _roomArea()),
            _bar(),
          ]);
          if (side) {
            return Row(children: <Widget>[
              Expanded(child: main),
              SizedBox(width: 152, child: _shelf(Axis.vertical)),
            ]);
          }
          return Column(children: <Widget>[
            Expanded(child: main),
            SizedBox(height: 112, child: _shelf(Axis.horizontal)),
          ]);
        }),
      ),
    );
  }

  Widget _header() {
    final int inRoom = room.placed.length;
    final int onShelf = room.inventory.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
      child: Row(children: <Widget>[
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: <Widget>[
            const Text('Комната (демо A)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: WorldColors.textTitle, fontSize: 18, fontWeight: FontWeight.w700)),
            Text('В комнате: $inRoom · на полке: $onShelf',
                key: const ValueKey<String>('roomlab:counter'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: WorldColors.textSoft, fontSize: 13)),
          ]),
        ),
        _iconButton(
          night ? Icons.nightlight_round : Icons.wb_sunny_outlined,
          night ? 'Сейчас ночь — сделать день' : 'Сейчас день — сделать ночь',
          () {
            setState(() => night = !night);
            _save();
          },
        ),
        _iconButton(
          targets ? Icons.adjust : Icons.grid_on,
          targets ? 'Режим: по мишеням — сделать свободно' : 'Режим: свободно — сделать по мишеням',
          () {
            setState(() => targets = !targets);
            _save();
          },
        ),
        _iconButton(Icons.restart_alt, 'Сбросить комнату', _reset),
      ]),
    );
  }

  Widget _iconButton(IconData icon, String tip, VoidCallback onTap) => IconButton(
        onPressed: onTap,
        tooltip: tip,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        icon: Icon(icon, color: WorldColors.goldText),
      );

  Widget _roomArea() => LayoutBuilder(builder: (BuildContext context, BoxConstraints b) {
        final Size cs = grid.contentSize;
        const double pad = 8;
        scale = math.max(0.1, math.min((b.maxWidth - 2 * pad) / cs.width, (b.maxHeight - 2 * pad) / cs.height));
        cam = Offset((b.maxWidth - cs.width * scale) / 2, (b.maxHeight - cs.height * scale) / 2);
        return DragTarget<String>(
          onWillAcceptWithDetails: (_) => true,
          onMove: _onShelfMove,
          onLeave: (_) => setState(() => ghost = null),
          onAcceptWithDetails: _onShelfDrop,
          builder: (BuildContext context, _, __) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: _onTapUp,
            onPanStart: _onPanStart,
            onPanUpdate: _onPanUpdate,
            onPanEnd: (_) => _onPanEnd(),
            onPanCancel: _onPanEnd,
            child: Semantics(
              label: 'Комната 8 на 8 клеток. Вещей в комнате: ${room.placed.length}',
              child: CustomPaint(
                key: _roomKey,
                size: Size.infinite,
                painter: RoomPainter(view, scale, cam),
              ),
            ),
          ),
        );
      });

  Widget _bar() {
    final Placement? p = selected == null ? null : room.placed[selected];
    if (p == null) {
      return SizedBox(
        height: 48,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              hint ?? (armed != null ? '' : 'Тяни вещь с полки. Нажми на пол — Финни пойдёт туда.'),
              key: const ValueKey<String>('roomlab:hint'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: hint != null && !ghostOk ? WorldColors.danger : WorldColors.textSoft, fontSize: 13),
            ),
          ),
        ),
      );
    }
    return SizedBox(
      height: 48,
      child: Row(children: <Widget>[
        const SizedBox(width: 8),
        Expanded(
          child: Text(p.def.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: WorldColors.textTitle, fontSize: 14, fontWeight: FontWeight.w600)),
        ),
        if (p.side == null) _iconButton(Icons.flip, 'Повернуть', _flip),
        _iconButton(Icons.inventory_2_outlined, 'Убрать на полку', () => _stow(delete: false)),
        _iconButton(Icons.delete_outline, 'Удалить', () => _stow(delete: true)),
        _iconButton(Icons.close, 'Снять выбор', () => setState(() => selected = null)),
      ]),
    );
  }

  Widget _shelf(Axis axis) {
    final List<ItemDef> items = room.inventory;
    return Container(
      decoration: const BoxDecoration(
        color: WorldColors.panel,
        border: Border(top: BorderSide(color: WorldColors.line)),
      ),
      child: items.isEmpty
          ? const Center(
              child: Padding(
              padding: EdgeInsets.all(12),
              child: Text('Все вещи в комнате', textAlign: TextAlign.center, style: TextStyle(color: WorldColors.textSoft)),
            ))
          : ListView.separated(
              key: const ValueKey<String>('roomlab:shelf'),
              scrollDirection: axis,
              padding: const EdgeInsets.all(10),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8, height: 8),
              itemBuilder: (_, int i) => _tile(items[i], axis),
            ),
    );
  }

  Widget _tile(ItemDef d, Axis axis) {
    final bool on = armed == d.id;
    final Widget tile = Container(
      width: axis == Axis.horizontal ? 84 : null,
      height: axis == Axis.horizontal ? null : 92,
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
      decoration: BoxDecoration(
        color: on ? WorldColors.raised : WorldColors.night,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: on ? WorldColors.gold : WorldColors.line, width: on ? 2 : 1),
      ),
      child: Column(children: <Widget>[
        Expanded(child: CustomPaint(size: Size.infinite, painter: PreviewPainter(d, art[d.id]))),
        const SizedBox(height: 2),
        Text(d.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: WorldColors.text, fontSize: 12)),
      ]),
    );
    return Draggable<String>(
      data: d.id,
      affinity: axis == Axis.horizontal ? Axis.vertical : Axis.horizontal,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      onDragStarted: () => setState(() {
        armed = null;
        selected = null;
      }),
      onDraggableCanceled: (_, __) => setState(() => ghost = null),
      // The item itself is drawn in the room as a ghost above the finger;
      // under the finger only a small ring, so the two do not double up.
      feedback: Transform.translate(
        offset: const Offset(-10, -10),
        child: Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: WorldColors.gold, width: 2),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: tile),
      child: Semantics(
        button: true,
        selected: on,
        label: 'Взять: ${d.title}',
        child: GestureDetector(
          key: ValueKey<String>('roomlab:item:${d.id}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => _arm(d.id),
          child: tile,
        ),
      ),
    );
  }
}
