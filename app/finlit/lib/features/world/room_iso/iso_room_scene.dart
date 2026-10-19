import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/art/asset_registry.dart';
import '../../../core/art/sprite_anim.dart';
import '../../../core/feel.dart';
import '../../../core/theme.dart';
import '../../../domain/world/contract.dart';
import '../../../domain/world/fridge_stock.dart';
import '../home/finni_reaction.dart';
import '../home/room_scene.dart' show RoomArt, decorPlace, fridgeLabel;
import 'iso_depth.dart';
import 'iso_grid.dart';
import 'iso_painter.dart';
import 'iso_room.dart';

/// Iso room (V2, flag `room.view: "iso"`): the room in 2:1 isometry, every
/// place by the slot names of the front room. Walls and floor are painted
/// (no art from Denis yet); furniture, decor, skins, Finni and the pet are
/// the game's pictures. Each thing is its own tap target and TalkBack node,
/// keys as in the front room (`room:bed`, `room:door`, `room:decor:<id>` …),
/// plus `room:iso:slot:<slot>` around every place.
///
/// Walking goes through the screen's flow ([finniNear], as in the front
/// room): the scene moves Finni along a 4-connected path to a free cell next
/// to the thing. «Расставить» ([arrange]): a tap on a thing selects it, a tap
/// on a floor cell or a wall slot moves it ([onPlace]).
class IsoRoomScene extends StatefulWidget {
  const IsoRoomScene({
    super.key,
    required this.art,
    required this.stage,
    required this.species,
    required this.idleTag,
    required this.finniName,
    required this.happiness,
    this.petId,
    this.petAwake = false,
    this.decorIds = const <String>[],
    this.decorTitle,
    this.furnitureSkins = const <String, String>{},
    this.saved = const <String, RoomIsoSpot>{},
    this.arrange = false,
    this.selected,
    this.onSelect,
    this.onPlace,
    this.onRefuse,
    this.onFinniTap,
    this.finniPose,
    this.aboveFinni,
    this.finniKey,
    this.onPetTap,
    this.onBedTap,
    this.onDoorTap,
    this.onPiggyTap,
    this.onDeskTap,
    this.onFridgeTap,
    this.onWalkTo,
    this.piggySaved,
    this.fridge = FridgeStock.empty,
    this.finniNear,
    this.walkTime,
    this.topInset = 0,
    this.spec,
  });

  final RoomArt? art;
  final WorldStage stage;
  final String species;
  final String idleTag;
  final String finniName;
  final int happiness;
  final String? petId;
  final bool petAwake;

  /// Bought decor to show ([decorToShow]): each id stands on its place
  /// ([decorPlace]).
  final List<String> decorIds;

  /// Name of a bought thing for TalkBack («Глобус»); null — the id.
  final String Function(String id)? decorTitle;

  /// Skin per slot (`bed` → `skin_bed__4a`).
  final Map<String, String> furnitureSkins;

  /// Saved iso positions ([ResourceSnapshot.roomIso]).
  final Map<String, RoomIsoSpot> saved;

  final bool arrange;
  final String? selected;
  final ValueChanged<String>? onSelect;
  final void Function(String slot, RoomIsoSpot spot)? onPlace;

  /// A move was refused: why, in words for the child.
  final ValueChanged<String>? onRefuse;

  final VoidCallback? onFinniTap;
  final String? finniPose;
  final Widget? aboveFinni;
  final GlobalKey? finniKey;
  final VoidCallback? onPetTap;
  final VoidCallback? onBedTap;
  final VoidCallback? onDoorTap;
  final VoidCallback? onPiggyTap;
  final VoidCallback? onDeskTap;
  final VoidCallback? onFridgeTap;

  /// Finni walks to a thing without an action (decor, pet bed): the screen
  /// sets [finniNear] to the slot.
  final ValueChanged<String>? onWalkTo;
  final int? piggySaved;
  final FridgeStock fridge;

  /// Thing Finni walked to (`bed`, `desk`, `piggy`, `fridge`, `door` or a
  /// slot name).
  final String? finniNear;
  final Duration? walkTime;

  /// HUD over the top of the scene: the room fits below it.
  final double topInset;

  /// Room data; null — read from [IsoRoomSpec.asset].
  final IsoRoomSpec? spec;

  /// Things with an action of the front room → their iso slot.
  static const Map<String, String> objectSlot = <String, String>{
    'bed': 'bed',
    'desk': 'desk_chair',
    'piggy': 'bedside_cabinet',
    'fridge': 'fridge',
  };

  /// Places shown without a purchase: furniture with an action.
  static const List<String> fixedSlots = <String>[
    'bed',
    'bedside_cabinet',
    'desk_chair',
    'fridge',
    'pet_corner',
  ];

  /// Largest camera scale on a big screen.
  static const double maxScale = 2.4;

  static Future<IsoRoomSpec>? _load;

  /// Slots present for [decorIds]: fixed furniture plus every decor place
  /// that has a bought thing.
  static Map<String, String?> presentSlots(List<String> decorIds) =>
      <String, String?>{
        for (final String s in fixedSlots) s: null,
        for (final String id in decorIds) decorPlace(id).slot: id,
      };

  @override
  State<IsoRoomScene> createState() => _IsoRoomSceneState();
}

class _IsoRoomSceneState extends State<IsoRoomScene>
    with SingleTickerProviderStateMixin {
  IsoRoomSpec? _spec;
  late final AnimationController _walk = AnimationController(vsync: this)
    ..addListener(() => setState(() {}));

  /// Finni's cell and the path he is walking (cells, from the start).
  (int, int)? _cell;
  List<(int, int)> _path = const <(int, int)>[];

  @override
  void initState() {
    super.initState();
    _spec = widget.spec;
    if (_spec == null) {
      IsoRoomScene._load ??= rootBundle
          .loadString(IsoRoomSpec.asset)
          .then(IsoRoomSpec.parse);
      IsoRoomScene._load!.then((IsoRoomSpec s) {
        if (mounted) setState(() => _spec = s);
      }, onError: (Object _) {
        IsoRoomScene._load = null;
      });
    }
  }

  @override
  void dispose() {
    _walk.dispose();
    super.dispose();
  }

  IsoArrangement _room(IsoRoomSpec spec) => IsoArrangement.resolve(
      spec,
      IsoRoomScene.presentSlots(widget.decorIds).keys,
      widget.saved);

  @override
  void didUpdateWidget(IsoRoomScene old) {
    super.didUpdateWidget(old);
    final IsoRoomSpec? spec = _spec;
    if (spec != null && widget.finniNear != old.finniNear) {
      final String? near = widget.finniNear;
      if (near != null) _walkTo(spec, near);
    }
  }

  (int, int) _home(IsoRoomSpec spec, IsoArrangement room) {
    final (int, int) home = (spec.finniX, spec.finniY);
    if (!room.blockedCells().contains(home)) return home;
    for (int x = 0; x < spec.grid.cols; x++) {
      for (int y = 0; y < spec.grid.rows; y++) {
        if (!room.blockedCells().contains((x, y))) return (x, y);
      }
    }
    return home;
  }

  /// Where Finni is now (continuous grid point, cell centre at rest).
  ({double x, double y}) _feet((int, int) cell) {
    if (!_walk.isAnimating || _path.length < 2) {
      return (x: cell.$1 + 0.5, y: cell.$2 + 0.5);
    }
    final double t = _walk.value * (_path.length - 1);
    final int i = math.min(t.floor(), _path.length - 2);
    final double f = t - i;
    final (int, int) a = _path[i], b = _path[i + 1];
    return (
      x: a.$1 + (b.$1 - a.$1) * f + 0.5,
      y: a.$2 + (b.$2 - a.$2) * f + 0.5,
    );
  }

  void _walkTo(IsoRoomSpec spec, String target) {
    final IsoArrangement room = _room(spec);
    final (int, int) from = _cell ?? _home(spec, room);
    (int, int)? to;
    if (target == 'door') {
      final IsoFeature d = spec.door;
      to = isoStandCell(
          room,
          IsoPlacement.wall(
              IsoSlotSpec(id: 'door', layer: IsoLayer.wall, len: d.len),
              d.side,
              d.u),
          from);
    } else if (room.placed[IsoRoomScene.objectSlot[target] ?? target]
        case final IsoPlacement p) {
      to = isoStandCell(room, p, from);
    }
    if (to != null) _go(spec, room, from, to);
  }

  void _go(IsoRoomSpec spec, IsoArrangement room, (int, int) from,
      (int, int) to) {
    final List<(int, int)>? path = isoPath(
        from, to, room.blockedCells()..remove(from),
        cols: spec.grid.cols, rows: spec.grid.rows);
    if (path == null) return;
    final Duration d =
        context.motion(widget.walkTime ?? const Duration(milliseconds: 450));
    setState(() {
      _cell = to;
      _path = <(int, int)>[from, ...path];
    });
    if (d == Duration.zero || path.isEmpty) return;
    _walk
      ..duration = d
      ..forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final IsoRoomSpec? spec = _spec;
    if (spec == null) {
      return const ColoredBox(color: IsoColors.wallRight);
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) =>
          _scene(context, spec, Size(box.maxWidth, box.maxHeight)),
    );
  }

  Widget _scene(BuildContext context, IsoRoomSpec spec, Size size) {
    final IsoGrid g = spec.grid;
    final Size content = g.contentSize;
    final double availH = math.max(1, size.height - widget.topInset);
    final double k = math.min(
      IsoRoomScene.maxScale,
      math.min(size.width * 0.96 / content.width, availH * 0.96 / content.height),
    );
    final Offset off = Offset(
      (size.width - content.width * k) / 2,
      widget.topInset + (availH - content.height * k) / 2,
    );
    Offset toView(Offset p) => off + p * k;
    Rect rectView(Rect r) =>
        Rect.fromLTRB(off.dx + r.left * k, off.dy + r.top * k,
            off.dx + r.right * k, off.dy + r.bottom * k);

    final AssetRegistry? reg = widget.art?.registry;
    final IsoArrangement room = _room(spec);
    final Map<String, String?> present =
        IsoRoomScene.presentSlots(widget.decorIds);
    final (int, int) cell = _cell ?? _home(spec, room);
    final ({double x, double y}) feet = _feet(cell);
    final String stageName = widget.stage.name;

    String? spriteOf(IsoPlacement p) {
      final String? skin = widget.furnitureSkins[p.id];
      if (skin != null) return reg?.item(skin);
      final String? decor = present[p.id];
      if (decor != null) return reg?.item(decor);
      final String? id = p.spec.sprite?.replaceAll('{stage}', stageName);
      if (id == null) return null;
      return reg?.item(id) ?? reg?.roomObject(id)?.path;
    }

    Size? sizeOf(IsoPlacement p) {
      final String? skin = widget.furnitureSkins[p.id];
      final String? id = skin ??
          present[p.id] ??
          p.spec.sprite?.replaceAll('{stage}', stageName);
      if (id == null) return null;
      final Size? s = reg?.itemSize(id);
      if (s != null) return s;
      final RoomObjectArt? o = reg?.roomObject(id);
      return o == null ? null : Size(o.width, o.height);
    }

    /// Picture rectangle of a floor thing, content px: as wide as its
    /// footprint on screen × fit, bottom at the front corner.
    Rect floorRect(IsoPlacement p) {
      final Rect f = g.footprintRect(p.x.toDouble(), p.y.toDouble(),
          p.x1.toDouble(), p.y1.toDouble());
      if (p.spec.layer == IsoLayer.rug) return f;
      final Size s = sizeOf(p) ?? const Size(1, 1);
      final double w = f.width * p.spec.fit;
      final double h = w * s.height / s.width;
      final double bottom = f.bottom - g.halfH * 0.35;
      return Rect.fromLTRB(f.center.dx - w / 2, bottom - h, f.center.dx + w / 2,
          bottom);
    }

    final bool arrange = widget.arrange;
    final String? sel = widget.selected;

    // ───────────── what a tap does ─────────────
    ({String key, String label, VoidCallback? onTap}) actionOf(String slot) {
      final String? decor = present[slot];
      if (arrange) {
        final String name = _slotName(slot, decor);
        return (
          key: _keyOf(slot, decor),
          label: sel == slot ? '$name, выбрано' : 'Выбрать: $name',
          onTap: widget.onSelect == null ? null : () => widget.onSelect!(slot),
        );
      }
      return switch (slot) {
        'bed' => (
            key: 'room:bed',
            label: 'Кровать — лечь спать',
            onTap: widget.onBedTap
          ),
        'desk_chair' => (
            key: 'room:desk',
            label: 'Стол — работа',
            onTap: widget.onDeskTap
          ),
        'bedside_cabinet' => (
            key: 'room:piggy',
            label: widget.piggySaved == null
                ? 'Копилка'
                : 'Копилка: ${widget.piggySaved} монет',
            onTap: widget.onPiggyTap
          ),
        'fridge' => (
            key: 'room:fridge',
            label: fridgeLabel(widget.fridge),
            onTap: widget.onFridgeTap
          ),
        'pet_corner' => (
            key: 'room:iso:pet_corner',
            label: 'Лежанка питомца',
            onTap: widget.onWalkTo == null
                ? null
                : () => widget.onWalkTo!(slot),
          ),
        _ => (
            key: _keyOf(slot, decor),
            label: _slotName(slot, decor),
            onTap: widget.onWalkTo == null
                ? null
                : () => widget.onWalkTo!(slot),
          ),
      };
    }

    Widget thing(IsoPlacement p, Rect pic, {Widget? extra}) {
      final String? path = spriteOf(p);
      final ({String key, String label, VoidCallback? onTap}) a =
          actionOf(p.id);
      final Rect r = rectView(pic);
      final Rect zone = _atLeast(r, TapSize.min);
      return Positioned.fromRect(
        key: ValueKey<String>('room:iso:slot:${p.id}'),
        rect: zone,
        child: _IsoTap(
          key: ValueKey<String>(a.key),
          label: a.label,
          onTap: a.onTap,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Positioned(
                left: r.left - zone.left,
                top: r.top - zone.top,
                width: r.width,
                height: r.height,
                child: path == null
                    ? CustomPaint(
                        painter: IsoStubPainter(p.spec.layer == IsoLayer.rug))
                    : Image.asset(
                        path,
                        fit: BoxFit.contain,
                        alignment: Alignment.bottomCenter,
                        filterQuality: FilterQuality.medium,
                        errorBuilder: (_, __, ___) => CustomPaint(
                            painter: IsoStubPainter(
                                p.spec.layer == IsoLayer.rug)),
                      ),
              ),
              if (extra != null) extra,
            ],
          ),
        ),
      );
    }

    Widget wallThing(IsoPlacement p) {
      final (double lo, double hi) = spec.bandOf(p.spec.band);
      final Rect band = _wallRect(g, p.side!, p.u.toDouble(),
          p.spec.len.toDouble(), lo, hi);
      final String? path = spriteOf(p);
      final ({String key, String label, VoidCallback? onTap}) a =
          actionOf(p.id);
      final Rect r = rectView(band);
      final Rect zone = _atLeast(r, TapSize.min);
      // The picture is drawn frontally, sheared onto the wall plane.
      final Offset tl = toView(_wallCorner(g, p.side!, p.u.toDouble(),
          p.spec.len.toDouble(), hi));
      final Offset tr = toView(_wallCorner(g, p.side!, p.u.toDouble(),
          p.spec.len.toDouble(), hi, right: true));
      final double hpx = (hi - lo) * k;
      return Positioned.fromRect(
        key: ValueKey<String>('room:iso:slot:${p.id}'),
        rect: zone,
        child: _IsoTap(
          key: ValueKey<String>(a.key),
          label: a.label,
          onTap: a.onTap,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Positioned(
                left: tl.dx - zone.left,
                top: tl.dy - zone.top,
                width: 100,
                height: 100,
                child: Transform(
                  alignment: Alignment.topLeft,
                  transform: _shear(tr - tl, hpx),
                  child: path == null
                      ? const CustomPaint(painter: IsoStubPainter(false))
                      : Image.asset(path,
                          fit: BoxFit.contain,
                          alignment: Alignment.bottomCenter,
                          filterQuality: FilterQuality.medium,
                          errorBuilder: (_, __, ___) =>
                              const CustomPaint(painter: IsoStubPainter(false))),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // ───────────── draw order ─────────────
    const String finniId = '~finni';
    const String petId = '~pet';
    final IsoPlacement? petBed = room.placed['pet_corner'];
    (int, int)? petCell;
    if (widget.petId != null && petBed != null) {
      petCell = widget.petAwake
          ? isoStandCell(room, petBed, (petBed.x, petBed.y + 1))
          : (petBed.x, petBed.y);
    }
    final List<IsoBox> boxes = <IsoBox>[
      for (final IsoPlacement p in room.placed.values)
        if (!p.isWall && p.spec.layer != IsoLayer.rug) p.box,
      IsoBox.mover(finniId, feet.x, feet.y, spec.finniR),
      if (petCell != null)
        IsoBox.mover(petId, petCell.$1 + 0.5, petCell.$2 + 0.5,
            widget.petAwake ? 0.2 : 0.45),
    ];
    final List<IsoBox> order = isoDepthOrder(boxes).order;

    Widget finniWidget() {
      final SpriteRef? sheet = reg?.finni(widget.species);
      final SpriteRef? walk = reg?.finniWalk(widget.species);
      final bool moving = _walk.isAnimating;
      final Offset f = toView(g.toScreen(feet.x, feet.y));
      final double h = spec.finniH * k;
      final double w = h * 0.76;
      final String? pose = widget.finniPose;
      final SpriteRef? poseSheet =
          pose != null && (reg?.finniHasPose(widget.species, pose) ?? false)
              ? reg?.finniPoses(widget.species)
              : null;
      final Widget sprite = sheet == null
          ? const CustomPaint(painter: IsoStubPainter(false))
          : moving && walk != null
              ? SpriteAnim(
                  sprite: walk,
                  tag: 'walk-${widget.idleTag.replaceFirst('idle-', '')}',
                  height: h)
              : SpriteAnim(
                  key: ValueKey<String>(
                      'room:finni:pose:${poseSheet != null && !moving ? pose : widget.idleTag}'),
                  sprite: poseSheet != null && !moving ? poseSheet : sheet,
                  tag: poseSheet != null && !moving ? pose : widget.idleTag,
                  height: h);
      return Positioned(
        key: const ValueKey<String>('room:finni:spot'),
        left: f.dx - w / 2,
        top: f.dy - h * 0.97,
        width: w,
        height: h,
        child: Semantics(
          button: true,
          label: '${widget.finniName}. Настроение ${widget.happiness}',
          excludeSemantics: true,
          onTap: widget.onFinniTap,
          child: GestureDetector(
            key: const ValueKey<String>('room:finni'),
            behavior: HitTestBehavior.opaque,
            onTap: widget.onFinniTap,
            child: KeyedSubtree(
              key: widget.finniKey,
              child: IgnorePointer(child: sprite),
            ),
          ),
        ),
      );
    }

    Widget petWidget((int, int) c) {
      final SpriteRef? sheet = reg?.pet(widget.petId!);
      final Offset f = toView(g.cellCenter(c.$1, c.$2));
      final double h = spec.petH * k;
      final Rect r = Rect.fromLTWH(f.dx - h * 0.7, f.dy - h, h * 1.4, h);
      final Rect zone = _atLeast(r, TapSize.min);
      return Positioned.fromRect(
        rect: zone,
        child: Semantics(
          button: widget.onPetTap != null,
          label: 'Питомец',
          excludeSemantics: true,
          onTap: widget.onPetTap,
          child: GestureDetector(
            key: ValueKey<String>('room:pet:${widget.petId}'),
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPetTap,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: r.width,
                height: r.height,
                child: sheet == null
                    ? const CustomPaint(painter: IsoStubPainter(false))
                    : SpriteAnim(
                        sprite: sheet,
                        tag: widget.petAwake ? 'wake' : 'sleep',
                        height: h),
              ),
            ),
          ),
        ),
      );
    }

    Widget? piggyOn(IsoPlacement cab, Rect cabPic) {
      final String? path = reg?.item('room_piggy');
      final Rect r = rectView(cabPic);
      final Rect zone = _atLeast(r, TapSize.min);
      final double w = r.width * 0.62;
      final Size s = reg?.itemSize('room_piggy') ?? const Size(1, 1);
      final double h = w * s.height / s.width;
      return Positioned(
        left: r.center.dx - w / 2 - zone.left,
        top: r.top - h * 0.8 - zone.top,
        width: w,
        height: h,
        child: IgnorePointer(
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              if (path != null)
                Positioned.fill(
                    child: Image.asset(path,
                        fit: BoxFit.contain,
                        alignment: Alignment.bottomCenter,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink())),
              if (widget.piggySaved != null && !arrange)
                Positioned(
                  left: -20,
                  right: -20,
                  bottom: h + 2,
                  child: ExcludeSemantics(
                    child: Center(
                      child: DecoratedBox(
                        key: const ValueKey<String>('room:piggy:amount'),
                        decoration: BoxDecoration(
                          color: IsoColors.ink,
                          borderRadius: BorderRadius.circular(Radii.chip),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          child: Text('${widget.piggySaved}',
                              maxLines: 1,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    // ───────────── arrange: where the selected thing fits ─────────────
    final Set<(int, int)> heroCells = <(int, int)>{cell};
    final IsoPlacement? selP = sel == null ? null : room.placed[sel];
    final Set<(int, int)> okCells = <(int, int)>{};
    final Set<(IsoWall, int)> okWall = <(IsoWall, int)>{};
    if (arrange && selP != null) {
      if (selP.isWall) {
        for (final IsoWall side in IsoWall.values) {
          for (int u = 0; u < g.wallLen(side); u++) {
            if (room.check(IsoPlacement.wall(selP.spec, side, u)) ==
                IsoBlock.ok) {
              okWall.add((side, u));
            }
          }
        }
      } else {
        for (int x = 0; x < g.cols; x++) {
          for (int y = 0; y < g.rows; y++) {
            if (room.check(IsoPlacement.floor(selP.spec, x, y),
                    hero: heroCells) ==
                IsoBlock.ok) {
              okCells.add((x, y));
            }
          }
        }
      }
    }

    void place(IsoPlacement want) {
      final IsoBlock b = room.check(want, hero: heroCells);
      if (b == IsoBlock.ok) {
        widget.onPlace?.call(want.id, want.spot);
        return;
      }
      widget.onRefuse?.call(switch (b) {
        IsoBlock.outside => 'Сюда не помещается. Выбери клетку ближе к середине.',
        IsoBlock.overlap => 'Здесь уже стоит другая вещь. Выбери свободное место.',
        IsoBlock.feature => want.spec.band == IsoBand.sill
            ? 'Это ставится только на подоконник.'
            : 'Здесь дверь или окно. Выбери другое место на стене.',
        IsoBlock.hero => 'Здесь стоит Финни.',
        IsoBlock.ok => '',
      });
    }

    void tapCell(int x, int y) {
      if (!arrange) {
        if (room.blockedCells().contains((x, y))) return;
        _go(spec, room, cell, (x, y));
        return;
      }
      if (selP == null) {
        widget.onRefuse?.call('Сначала выбери вещь: нажми на неё.');
        return;
      }
      if (selP.isWall) {
        widget.onRefuse?.call('Эта вещь вешается на стену.');
        return;
      }
      place(IsoPlacement.floor(selP.spec, x, y));
    }

    void tapWall(IsoWall side, int u) {
      if (!arrange) return;
      if (selP == null) {
        widget.onRefuse?.call('Сначала выбери вещь: нажми на неё.');
        return;
      }
      if (!selP.isWall) {
        widget.onRefuse?.call('Эта вещь ставится на пол.');
        return;
      }
      place(IsoPlacement.wall(selP.spec, side, u));
    }

    final List<Widget> rugs = <Widget>[
      for (final IsoPlacement p in room.placed.values)
        if (p.spec.layer == IsoLayer.rug) thing(p, floorRect(p)),
    ];
    final List<Widget> walls = <Widget>[
      for (final IsoPlacement p in room.placed.values)
        if (p.isWall) wallThing(p),
    ];
    final Rect doorRect = _wallRect(g, spec.door.side, spec.door.u + 0.15,
        spec.door.len - 0.3, 0, spec.door.top);
    final List<Widget> standing = <Widget>[
      for (final IsoBox b in order)
        if (b.id == finniId)
          finniWidget()
        else if (b.id == petId)
          petWidget(petCell!)
        else if (room.placed[b.id] case final IsoPlacement p)
          p.id == 'bedside_cabinet'
              ? thing(p, floorRect(p), extra: piggyOn(p, floorRect(p)))
              : thing(p, floorRect(p)),
    ];

    final Widget sceneStack = Stack(
      clipBehavior: Clip.hardEdge,
      children: <Widget>[
        Positioned.fill(
          child: CustomPaint(
            key: const ValueKey<String>('room:iso:shell'),
            painter: IsoShellPainter(
              spec: spec,
              k: k,
              offset: off,
              arrange: arrange,
              okCells: okCells,
              okWall: okWall,
              selected: arrange ? selP : null,
            ),
          ),
        ),
        // One detector for the floor and the walls: the diamond under the
        // finger, not a rectangle around it.
        Positioned.fill(
          child: GestureDetector(
            key: const ValueKey<String>('room:iso:floor'),
            behavior: HitTestBehavior.translucent,
            onTapUp: (TapUpDetails d) {
              final Offset p = (d.localPosition - off) / k;
              final (int, int)? c = g.cellAt(p);
              if (c != null) return tapCell(c.$1, c.$2);
              final IsoWallPoint? w = g.wallAt(p);
              if (w != null) tapWall(w.side, w.u.floor());
            },
          ),
        ),
        // Door: the game's picture sheared onto the left wall.
        _door(reg, rectView(doorRect), toView, g, spec),
        ...walls,
        ...rugs,
        ...standing,
        // TalkBack: in «Расставить» every cell and wall slot is its own
        // node (room-lab A could not be used with TalkBack on). The node is
        // at least a finger; touch still goes to the diamond detector.
        if (arrange)
          for (int x = 0; x < g.cols; x++)
            for (int y = 0; y < g.rows; y++)
              Positioned.fromRect(
                rect: _atLeast(
                    rectView(g.footprintRect(x.toDouble(), y.toDouble(),
                        x + 1.0, y + 1.0)),
                    TapSize.min),
                child: Semantics(
                  key: ValueKey<String>('room:iso:cell:$x:$y'),
                  button: true,
                  label: 'Клетка пола, ряд ${y + 1}, место ${x + 1}: '
                      '${okCells.contains((x, y)) ? 'можно поставить' : room.itemAtCell(x, y) == null ? 'свободно' : 'занято'}',
                  onTap: () => tapCell(x, y),
                  child: const SizedBox.expand(),
                ),
              ),
        if (arrange)
          for (final IsoWall side in IsoWall.values)
            for (int u = 0; u < g.wallLen(side); u++)
              Positioned.fromRect(
                rect: _atLeast(
                    rectView(_wallRect(
                        g, side, u.toDouble(), 1, spec.bandBottom, spec.bandTop)),
                    TapSize.min),
                child: Semantics(
                  key: ValueKey<String>('room:iso:wall:${side.name}:$u'),
                  button: true,
                  label: '${side == IsoWall.left ? 'Левая' : 'Правая'} стена, '
                      'место ${u + 1}'
                      '${okWall.contains((side, u)) ? ': можно повесить' : ''}',
                  onTap: () => tapWall(side, u),
                  child: const SizedBox.expand(),
                ),
              ),
      ],
    );
    final Widget? above = widget.aboveFinni;
    return ColoredBox(
      color: IsoColors.back,
      child: Stack(
        children: <Widget>[
          Positioned.fill(child: sceneStack),
          if (above != null && widget.finniKey != null)
            Positioned.fill(
              child: FinniBadgeLayer(
                finniKey: widget.finniKey!,
                topLimit: widget.topInset,
                child: above,
              ),
            ),
        ],
      ),
    );
  }

  Widget _door(AssetRegistry? reg, Rect r, Offset Function(Offset) toView,
      IsoGrid g, IsoRoomSpec spec) {
    final IsoFeature d = spec.door;
    final String? path = reg?.roomObject('door')?.path;
    final Rect zone = _atLeast(r, TapSize.min);
    final Offset tl = toView(_wallCorner(
        g, d.side, d.u + 0.15, d.len - 0.3, d.top));
    final Offset tr = toView(_wallCorner(
        g, d.side, d.u + 0.15, d.len - 0.3, d.top,
        right: true));
    final double hpx = (d.top - d.bottom) *
        (toView(const Offset(0, 1)) - toView(Offset.zero)).dy;
    final bool can = !widget.arrange && widget.onDoorTap != null;
    return Positioned.fromRect(
      key: const ValueKey<String>('room:iso:slot:door'),
      rect: zone,
      child: _IsoTap(
        key: const ValueKey<String>('room:door'),
        label: 'Дверь — в город',
        onTap: can ? widget.onDoorTap : null,
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Positioned(
              left: tl.dx - zone.left,
              top: tl.dy - zone.top,
              width: 100,
              height: 100,
              child: Transform(
                alignment: Alignment.topLeft,
                transform: _shear(tr - tl, hpx),
                child: path == null
                    ? const CustomPaint(painter: IsoDoorPainter())
                    : Image.asset(path,
                        fit: BoxFit.fill,
                        filterQuality: FilterQuality.medium,
                        errorBuilder: (_, __, ___) =>
                            const CustomPaint(painter: IsoDoorPainter())),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Name of a place for TalkBack.
String _slotName(String slot, String? decor) => switch (slot) {
      'bed' => 'Кровать',
      'desk_chair' => 'Стол',
      'bedside_cabinet' => 'Тумба с копилкой',
      'fridge' => 'Холодильник',
      'pet_corner' => 'Лежанка питомца',
      'decor_wall' => 'Постер',
      'decor_floor' => 'Растение',
      'decor_ceiling' => 'Светильник',
      'item_sill' => 'Вещь на подоконнике',
      'decor_books' => 'Книги',
      'decor_globe' => 'Глобус',
      'decor_bear' => 'Мишка',
      'decor_rug' => 'Коврик',
      _ => decor ?? slot,
    };

/// Tap key of a place: front keys for decor (`room:decor:<id>`).
String _keyOf(String slot, String? decor) => switch (slot) {
      'bed' => 'room:bed',
      'desk_chair' => 'room:desk',
      'bedside_cabinet' => 'room:piggy',
      'fridge' => 'room:fridge',
      'pet_corner' => 'room:iso:pet_corner',
      _ => decor == null ? 'room:iso:$slot' : 'room:decor:$decor',
    };

/// Top-left (or top-right) corner of a wall area, as seen on screen: the
/// left wall runs right to left with u.
Offset _wallCorner(IsoGrid g, IsoWall side, double u0, double len, double h,
        {bool right = false}) =>
    side == IsoWall.left
        ? g.wallToScreen(side, right ? u0 : u0 + len, h)
        : g.wallToScreen(side, right ? u0 + len : u0, h);

/// Bounding box of a wall area [u0, u0+len) × [lo, hi] px above the floor.
Rect _wallRect(
    IsoGrid g, IsoWall side, double u0, double len, double lo, double hi) {
  final List<Offset> q = <Offset>[
    g.wallToScreen(side, u0, lo),
    g.wallToScreen(side, u0 + len, lo),
    g.wallToScreen(side, u0 + len, hi),
    g.wallToScreen(side, u0, hi),
  ];
  double l = double.infinity, t = double.infinity;
  double r = -double.infinity, b = -double.infinity;
  for (final Offset o in q) {
    l = math.min(l, o.dx);
    t = math.min(t, o.dy);
    r = math.max(r, o.dx);
    b = math.max(b, o.dy);
  }
  return Rect.fromLTRB(l, t, r, b);
}

/// Zone not smaller than a finger: grows from the centre.
Rect _atLeast(Rect r, double min) => Rect.fromCenter(
      center: r.center,
      width: math.max(r.width, min),
      height: math.max(r.height, min),
    );

/// Maps a 100 × 100 box onto a wall parallelogram: top edge [top], height
/// [h] straight down (column-major).
Matrix4 _shear(Offset top, double h) => Matrix4(
    top.dx / 100, top.dy / 100, 0, 0, //
    0, h / 100, 0, 0,
    0, 0, 1, 0,
    0, 0, 0, 1);

/// A thing that can be pressed: a TalkBack button and a short press
/// feedback. Copy of the front room's `_RoomTap` without the camera part
/// (the iso room fits the screen, there is no camera).
class _IsoTap extends StatefulWidget {
  const _IsoTap({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
  });

  final String label;
  final VoidCallback? onTap;
  final Widget child;

  @override
  State<_IsoTap> createState() => _IsoTapState();
}

class _IsoTapState extends State<_IsoTap> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null) {
      return IgnorePointer(child: ExcludeSemantics(child: widget.child));
    }
    final Duration d = MediaQuery.maybeDisableAnimationsOf(context) ?? false
        ? Duration.zero
        : const Duration(milliseconds: 90);
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        onTap: widget.onTap,
        child: AnimatedScale(
          duration: d,
          scale: _down ? 0.96 : 1,
          alignment: Alignment.bottomCenter,
          child: widget.child,
        ),
      ),
    );
  }
}
