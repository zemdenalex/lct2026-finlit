import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'catalog.dart';

/// Pictures of the room lab. Lookup order for an item `<id>`:
/// 1. `assets/art/roomlab/<id>@3x.png` — new art from Denis, drop-in by name;
/// 2. the existing game picture named in [ItemDef.asset];
/// 3. nothing: the painter draws a procedural iso box.
/// Fixed parts use the same rule: `door`, `finni` (sheet 6x2 like the game's).
class RoomLabArt extends ChangeNotifier {
  RoomLabArt({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  final Map<String, ui.Image> _images = <String, ui.Image>{};

  static const String finniSheet = 'assets/art/hires/finni/finni-a1_sheet@4x.png';
  static const String door = 'assets/art/hires/room/door@4x.webp';

  /// Frame size of the Finni sheet and frame indices (from its JSON).
  static const ui.Size finniFrame = ui.Size(344, 468);
  static const int finniCols = 6;
  static const List<int> finniIdle = <int>[0, 1];
  static const List<int> finniWalk = <int>[8, 9];

  ui.Image? operator [](String key) => _images[key];

  static String override(String id) => 'assets/art/roomlab/$id@3x.png';

  /// Loads everything it can; missing or broken files are skipped quietly
  /// (the procedural stand-in covers them). Safe to call once.
  Future<void> load() async {
    Set<String> listed = <String>{};
    try {
      final AssetManifest m = await AssetManifest.loadFromAssetBundle(_bundle);
      listed = m.listAssets().toSet();
    } on Object {
      // No manifest (tests without a bundle): try the known paths anyway.
    }
    final Map<String, String> want = <String, String>{
      'finni': listed.contains(override('finni')) ? override('finni') : finniSheet,
      'door': listed.contains(override('door')) ? override('door') : door,
      for (final ItemDef d in roomLabCatalog)
        if (listed.contains(override(d.id)))
          d.id: override(d.id)
        else if (d.asset != null)
          d.id: d.asset!,
    };
    await Future.wait(<Future<void>>[
      for (final MapEntry<String, String> e in want.entries) _load(e.key, e.value),
    ]);
    notifyListeners();
  }

  Future<void> _load(String key, String path) async {
    try {
      final ByteData data = await _bundle.load(path);
      final ui.Codec codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final ui.FrameInfo f = await codec.getNextFrame();
      _images[key] = f.image;
    } on Object catch (e) {
      debugPrint('roomlab: no picture for $key ($path): $e');
    }
  }

  /// Source rect of a Finni frame on the sheet.
  static ui.Rect finniSrc(int frame) => ui.Rect.fromLTWH(
        (frame % finniCols) * finniFrame.width,
        (frame ~/ finniCols) * finniFrame.height,
        finniFrame.width,
        finniFrame.height,
      );
}
