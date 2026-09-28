import 'dart:convert';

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
  const RoomSlots(this.size, this.points);

  factory RoomSlots.parse(String json) {
    final Object? root = jsonDecode(json);
    if (root is! Map<String, Object?>) return fallback;
    final Object? size = root['size'];
    final Object? slots = root['slots'];
    if (size is! List<Object?> || size.length != 2 || slots is! Map) {
      return fallback;
    }
    return RoomSlots(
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

  Offset slot(String id) => points[id] ?? fallback.points[id] ?? Offset.zero;
}

/// Всё, что комнате нужно прочитать из бандла, одним ожиданием.
class RoomArt {
  const RoomArt(this.registry, this.slots);

  final AssetRegistry registry;
  final RoomSlots slots;

  static Future<RoomArt>? _shared;

  static Future<RoomArt> load() => _shared ??= () async {
        final AssetRegistry reg = await AssetRegistry.load();
        RoomSlots slots = RoomSlots.fallback;
        final String? path = reg.roomSlots();
        if (path != null) {
          try {
            slots = RoomSlots.parse(await rootBundle.loadString(path));
          } on Object {
            slots = RoomSlots.fallback;
          }
        }
        return RoomArt(reg, slots);
      }();
}

/// Фон комнаты по стадии.
///
/// 🟡 Вертикальных фонов по стадиям ещё нет — стоят варианты горизонтальной
/// комнаты 272×168 как заглушка. Когда появится арт, правится реестр
/// (`room` → свои id), а здесь — только эта таблица.
const Map<WorldStage, String> roomVariantByStage = <WorldStage, String>{
  WorldStage.village: 's7',
  WorldStage.town: 's23',
  WorldStage.moscow: 's42',
};

/// Декор, который ставится на подоконник, — по префиксу id вещи.
bool isDecorId(String id) =>
    id.startsWith('poster_') ||
    id.startsWith('plant_') ||
    id.startsWith('light_');

/// Комната сбоку: фон в целом масштабе и слоты с Финни, питомцем и вещью.
///
/// Масштаб — наибольший целый, при котором фон влезает по высоте; лишняя
/// ширина обрезается так, чтобы Финни и питомец остались в кадре.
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

  @override
  Widget build(BuildContext context) {
    final RoomSlots slots = art?.slots ?? RoomSlots.fallback;
    final AssetRegistry? reg = art?.registry;
    return LayoutBuilder(builder: (BuildContext context, BoxConstraints box) {
      final double w = box.maxWidth;
      final double h = box.maxHeight;
      // Целый масштаб; потолок можно срезать до четверти высоты — иначе на
      // телефоне комната 1× висит маленькой полоской посреди стены.
      final int k = pixelScaleFor(slots.size.height * (1 - maxCeilingCrop), h);
      final double rw = slots.size.width * k;
      final double rh = slots.size.height * k;

      // Кадр по горизонтали: центр между Финни и питомцем.
      final Offset f = slots.slot('finni');
      final Offset p = slots.slot(petAwake ? 'pet_floor' : 'pet_bed');
      final double focus = (petId == null ? f.dx : (f.dx + p.dx) / 2) * k;
      final double left = rw <= w
          ? (w - rw) / 2
          : (w / 2 - focus).clamp(w - rw, 0.0).toDouble();
      // Низ по низу: не влезло по высоте — срезается потолок, не пол.
      final double top = h - rh;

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

      return ClipRect(
        child: ColoredBox(
          // Поля вокруг комнаты — ночь мира, а не бежевая стена: сцена
          // вписана целиком и не обрезается.
          color: WorldColors.night,
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: <Widget>[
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
                        reg?.room(variant: roomVariantByStage[stage]),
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

  final int k;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox.square(
          dimension: 14.0 * k,
          child: FittedBox(
              child: Text('🪴', style: TextStyle(fontSize: 12.0 * k))),
        ),
      );
}
