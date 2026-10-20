import 'dart:io';

import 'package:finlit/data/storage.dart';
import 'package:finlit/data/world_save.dart';
import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/world_game.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';

/// Iso-комната (V2): перестановка — тот же `roomItemPlaced`, но с `plane`.
///
/// Защищает: запись iso живёт в своей карте ([ResourceSnapshot.roomIso]) и
/// переживает перезапуск; фронтальная сетка (`roomPlaced`) её не видит —
/// на этом держится откат флагом `room.view: "front"`. Уронит: свёртка
/// журнала кладёт iso в `roomPlaced` или теряет `plane`.

Future<String> _read(String path) => File(path).readAsString();

Directory _dir() {
  final Directory d = Directory.systemTemp.createTempSync('finlit_iso_');
  addTearDown(() {
    try {
      d.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows держит файл хранилища до конца процесса.
    }
  });
  return d;
}

void main() {
  test('iso-место: своя карта, фронтальная сетка пустая, отказ — без записи',
      () {
    final WorldGame w = contentWorld();
    expect(w.placeRoomIso('decor_globe', 'floor', 3, 4).ok, isTrue);
    expect(w.placeRoomIso('decor_wall', 'left', 0, 0).ok, isTrue);
    expect(w.snapshot.roomIso, <String, RoomIsoSpot>{
      'decor_globe': (plane: 'floor', x: 3, y: 4),
      'decor_wall': (plane: 'left', x: 0, y: 0),
    });
    expect(w.snapshot.roomPlaced, isEmpty);
    final int n = w.journal.length;
    expect(w.placeRoomIso('sofa', 'floor', 1, 1).ok, isFalse);
    expect(w.placeRoomIso('decor_bear', 'ceiling', 1, 1).ok, isFalse);
    expect(w.placeRoomIso('decor_bear', 'floor', -1, 1).ok, isFalse);
    expect(w.journal.length, n, reason: 'отказ не пишет в журнал');
  });

  test('после перезапуска iso-места на местах', () async {
    final Directory dir = _dir();
    final SavedWorld first =
        await openSavedWorld(read: _read, storage: FileStorage(dir));
    final WorldGame w = first.world;
    expect(w.placeRoomIso('bed', 'floor', 1, 3).ok, isTrue);
    expect(w.placeRoomIso('bed', 'floor', 2, 4).ok, isTrue); // передвинули
    await first.flush();
    final SavedWorld again =
        await openSavedWorld(read: _read, storage: FileStorage(dir));
    expect(again.world.snapshot.roomIso,
        <String, RoomIsoSpot>{'bed': (plane: 'floor', x: 2, y: 4)});
    expect(again.world.snapshot.roomPlaced, isEmpty);
  });
}
