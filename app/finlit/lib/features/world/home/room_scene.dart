import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/art/asset_registry.dart';
import '../../../core/art/sprite_anim.dart';
import '../../../core/theme.dart';
import '../../../core/world_theme.dart';
import '../../../domain/world/contract.dart';

/// Слоты комнаты из `room/slots.json`: точки в пикселях фона.
///
/// Точка слота — низ по центру: ноги Финни, лежанка питомца, подоконник.
class RoomSlots {
  const RoomSlots(this.size, this.points,
      {this.floorY, this.edgeWall, this.edgeFloor});

  factory RoomSlots.parse(String json) {
    final Object? root = jsonDecode(json);
    if (root is! Map<String, Object?>) return fallback;
    final Object? size = root['size'];
    final Object? slots = root['slots'];
    if (size is! List<Object?> || size.length != 2 || slots is! Map) {
      return fallback;
    }
    final Object? floor = root['floor_y'];
    return RoomSlots(
      floorY: floor is num ? floor.toDouble() : null,
      edgeWall: _hex(root['edge_wall']),
      edgeFloor: _hex(root['edge_floor']),
      Size((size[0]! as num).toDouble(), (size[1]! as num).toDouble()),
      <String, Offset>{
        for (final MapEntry<Object?, Object?> e in slots.entries)
          if (e.value case {'x': final num x, 'y': final num y})
            e.key! as String: Offset(x.toDouble(), y.toDouble()),
      },
    );
  }

  /// Нет файла слотов — раскладка по умолчанию, чтобы экран не ждал арта.
  static const RoomSlots fallback = RoomSlots(Size(272, 168), <String, Offset>{
    'finni': Offset(138, 160),
    'pet_bed': Offset(227, 90),
    'pet_floor': Offset(85, 156),
    'item_sill': Offset(136, 92),
  });

  final Size size;
  final Map<String, Offset> points;

  /// Линия пола (низ плинтуса) — по ней делятся поля по бокам узкого фона.
  final double? floorY;

  /// Цвета полей по бокам узкого фона: стена и пол в тени.
  final Color? edgeWall;
  final Color? edgeFloor;

  static Color? _hex(Object? v) {
    if (v is! String || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(v)) return null;
    return Color(0xFF000000 | int.parse(v.substring(1), radix: 16));
  }

  Offset slot(String id) => points[id] ?? fallback.points[id] ?? Offset.zero;
}

/// Всё, что комнате нужно прочитать из бандла, одним ожиданием.
class RoomArt {
  const RoomArt(this.registry, this.slots,
      {this.byRoom = const <String, RoomSlots>{}});

  final AssetRegistry registry;

  /// Слоты комнаты `home` (прежней, горизонтальной).
  final RoomSlots slots;

  /// Слоты комнат стадий по id реестра (`village`, `town`, `moscow`).
  final Map<String, RoomSlots> byRoom;

  /// Слоты комнаты [id]; своих нет — прежние.
  RoomSlots slotsFor(String? id) => byRoom[id] ?? slots;

  static Future<RoomArt>? _shared;

  static Future<RoomArt> load() => _shared ??= () async {
        final AssetRegistry reg = await AssetRegistry.load();
        Future<RoomSlots?> read(String id) async {
          final String? path = reg.roomSlots(id: id);
          if (path == null) return null;
          try {
            return RoomSlots.parse(await rootBundle.loadString(path));
          } on Object {
            return null;
          }
        }

        final Map<String, RoomSlots> byRoom = <String, RoomSlots>{};
        for (final String id in roomIdByStage.values) {
          final RoomSlots? s = await read(id);
          if (s != null) byRoom[id] = s;
        }
        return RoomArt(reg, await read('home') ?? RoomSlots.fallback,
            byRoom: byRoom);
      }();
}

/// Комната по стадии: id в группе `room` реестра. Какая картинка за id —
/// решает реестр (`assets/registry.json`, `_note`): деревня — пустая комната,
/// город — та же с мебелью, Москва — обставленная, за окном город побольше.
/// Нет id в реестре — прежняя комната `home`.
const Map<WorldStage, String> roomIdByStage = <WorldStage, String>{
  WorldStage.village: 'village',
  WorldStage.town: 'town',
  WorldStage.moscow: 'moscow',
};

/// Декор, который ставится на подоконник, — по префиксу id вещи.
bool isDecorId(String id) =>
    id.startsWith('poster_') ||
    id.startsWith('plant_') ||
    id.startsWith('light_');

/// Комната сбоку: фон и слоты с Финни, питомцем и вещью.
///
/// Прежний фон — в целом масштабе. Hi-res фон (вертикальный, `@3x`) — в
/// дробном: закрывает ширину, пока срез по высоте не больше [maxHiresCrop],
/// дальше по бокам поля «стена / пол». Лишнее обрезается так, чтобы Финни и
/// питомец остались в кадре.
class RoomScene extends StatelessWidget {
  const RoomScene({
    super.key,
    required this.art,
    required this.stage,
    required this.species,
    required this.idleTag,
    required this.finniName,
    required this.happiness,
    this.petId,
    this.petAwake = false,
    this.decorId,
    this.onFinniTap,
    this.onPetTap,
  });

  final RoomArt? art;
  final WorldStage stage;
  final String species;
  final String idleTag;
  final String finniName;
  final int happiness;
  final String? petId;
  final bool petAwake;
  final String? decorId;
  final VoidCallback? onFinniTap;
  final VoidCallback? onPetTap;

  /// Какую долю высоты фона сверху можно не показать.
  static const double maxCeilingCrop = 0.25;

  /// Hi-res фон: какую долю высоты можно не показать (потолок и пол под
  /// ногами вместе). Больше — Финни занимает почти всю сцену.
  static const double maxHiresCrop = 0.45;

  @override
  Widget build(BuildContext context) {
    final AssetRegistry? reg = art?.registry;
    final String roomId = roomIdByStage[stage]!;
    final String? stagePath = reg?.room(id: roomId);
    final String? bg = stagePath ?? reg?.room();
    final RoomSlots slots = stagePath == null
        ? art?.slots ?? RoomSlots.fallback
        : art!.slotsFor(roomId);
    final bool hires = bg != null && artDensity(bg) > 1;
    return LayoutBuilder(builder: (BuildContext context, BoxConstraints box) {
      final double w = box.maxWidth;
      final double h = box.maxHeight;
      final double sw = slots.size.width, sh = slots.size.height;
      // Прежний фон: целый масштаб; потолок можно срезать до четверти высоты —
      // иначе на телефоне комната 1× висит маленькой полоской посреди стены.
      final double k = hires
          ? math.max(h / sh, math.min(w / sw, h / (sh * (1 - maxHiresCrop))))
          : pixelScaleFor(sh * (1 - maxCeilingCrop), h).toDouble();
      final double rw = sw * k;
      final double rh = sh * k;

      // Кадр по горизонтали: центр между Финни и питомцем.
      final Offset f = slots.slot('finni');
      final Offset p = slots.slot(petAwake ? 'pet_floor' : 'pet_bed');
      final double focus = (petId == null ? f.dx : (f.dx + p.dx) / 2) * k;
      final double left = rw <= w
          ? (w - rw) / 2
          : (w / 2 - focus).clamp(w - rw, 0.0).toDouble();
      // Прежний: низ по низу — срезается потолок, не пол. Hi-res: под ногами
      // Финни остаётся полоса пола, остальное срезается сверху.
      final double top = hires
          ? (h - (f.dy * k + h * 0.12)).clamp(h - rh, 0.0).toDouble()
          : h - rh;

      Widget at(String slot, Widget child) {
        final Offset o = slots.slot(slot);
        return Positioned(
          left: o.dx * k,
          top: o.dy * k,
          child: FractionalTranslation(
              translation: const Offset(-0.5, -1), child: child),
        );
      }

      final SpriteRef? finni = reg?.finni(species);
      final SpriteRef? pet = petId == null ? null : reg?.pet(petId!);

      final double? floorY = slots.floorY;
      return ClipRect(
        child: ColoredBox(
          // Hi-res комната продолжается полосами своей стены и пола; у старой
          // низкой комнаты поля — ночь мира, а не бежевая стена.
          color:
              hires ? slots.edgeWall ?? WorldColors.night : WorldColors.night,
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: <Widget>[
              if (hires && floorY != null)
                Positioned(
                  left: 0,
                  right: 0,
                  top: top + floorY * k,
                  bottom: 0,
                  child: ColoredBox(
                      color: slots.edgeFloor ?? SceneColors.floorLine),
                ),
              Positioned(
                left: left,
                top: top,
                width: rw,
                height: rh,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Positioned.fill(
                      child: PixelImage(
                        bg,
                        scale: k,
                        fallback: const _RoomStub(),
                      ),
                    ),
                    if (decorId != null)
                      at(
                          'item_sill',
                          _DecorStub(
                              key: const ValueKey<String>('room:decor'), k: k)),
                    if (petId != null)
                      at(
                        petAwake ? 'pet_floor' : 'pet_bed',
                        GestureDetector(
                          key: ValueKey<String>('room:pet:$petId'),
                          behavior: HitTestBehavior.opaque,
                          onTap: onPetTap,
                          child: pet == null
                              ? _SpriteStub(label: '🐾', size: 24.0 * k)
                              : SpriteAnim(
                                  sprite: pet,
                                  tag: petAwake ? 'wake' : 'sleep',
                                  scale: k,
                                  semanticLabel: 'Питомец',
                                ),
                        ),
                      ),
                    at(
                      'finni',
                      Semantics(
                        button: true,
                        label: '$finniName. Настроение $happiness',
                        excludeSemantics: true,
                        onTap:
                            onFinniTap, // иначе excludeSemantics отсекает касание: TalkBack не нажмёт
                        child: GestureDetector(
                          key: const ValueKey<String>('room:finni'),
                          behavior: HitTestBehavior.opaque,
                          onTap: onFinniTap,
                          child: finni == null
                              ? _SpriteStub(label: '🙂', size: 60.0 * k)
                              : SpriteAnim(
                                  sprite: finni, tag: idleTag, scale: k),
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
    });
  }
}

class _RoomStub extends StatelessWidget {
  const _RoomStub();

  @override
  Widget build(BuildContext context) => const Column(
        children: <Widget>[
          Expanded(flex: 3, child: ColoredBox(color: SceneColors.wall)),
          Expanded(child: ColoredBox(color: SceneColors.floor)),
        ],
      );
}

class _SpriteStub extends StatelessWidget {
  const _SpriteStub({required this.label, required this.size});

  final String label;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child:
            Center(child: Text(label, style: TextStyle(fontSize: size * 0.6))),
      );
}

/// Купленная вещь на подоконнике. 🟡 Арта вещей нет — значок-заглушка.
class _DecorStub extends StatelessWidget {
  const _DecorStub({super.key, required this.k});

  final double k;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox.square(
          dimension: 14.0 * k,
          child: FittedBox(
              child: Text('🪴', style: TextStyle(fontSize: 12.0 * k))),
        ),
      );
}
