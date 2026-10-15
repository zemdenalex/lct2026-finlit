import 'dart:io';

import 'package:finlit/data/storage.dart';
import 'package:finlit/data/world_save.dart';
import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/world_autopilot.dart';
import 'package:finlit/domain/world/world_game.dart';
import 'package:flutter_test/flutter_test.dart';

/// Прототип свободной расстановки по сетке (15.10, критерии К7–К10 в
/// `docs/final/room-kriterii.md`).
Future<String> _read(String path) => File(path).readAsString();

Directory _dir() {
  final Directory d = Directory.systemTemp.createTempSync('finlit_grid_');
  addTearDown(() {
    try {
      d.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows держит файл хранилища до конца процесса.
    }
  });
  return d;
}

Future<SavedWorld> _withDecor(Directory dir) async {
  final SavedWorld s =
      await openSavedWorld(read: _read, storage: FileStorage(dir));
  final WorldGame w = s.world;
  WorldAutopilot(w).playWeeks(8);
  if (w.phase == WeekPhase.review) w.payBills();
  if (w.phase == WeekPhase.weekStart) w.startWeek();
  if (w.phase == WeekPhase.planning) {
    w.plan(needs: 0, wants: w.snapshot.unallocated, goal: 0);
  }
  final WorldResult rb = w.buy('poster_city');
  expect(rb.ok, isTrue,
      reason: 'настройка: ${rb.reason} ${w.snapshot.available} ${w.phase}');
  return s;
}

void main() {
  // К8/К9: занятая клетка не принимает вторую вещь — отказ называет, что
  // мешает и что сделать; журнал не меняется. Уронит: две вещи в одной
  // клетке («кровать на кровать») или отказ без подсказки.
  test('К8: занятая клетка — отказ с подсказкой, журнал не меняется', () async {
    final SavedWorld s = await _withDecor(_dir());
    expect(s.world.placeItem('poster_city', 5).ok, isTrue);
    // Правило занятости — общее для мира и фейка (placeRefusal).
    final WorldResult? busy = placeRefusal(
        'plant_cactus',
        5,
        <String>['poster_city', 'plant_cactus'],
        s.world.snapshot.placements,
        (String id) => id);
    expect(busy?.ok, isFalse);
    expect(busy!.reason, contains('уже стоит'));
    expect(busy.nextStep, contains('свободную'));
    final int before = s.world.journal.length;
    expect(s.world.placeItem('poster_city', roomGridCells).ok, isFalse,
        reason: 'клетки за сеткой нет — лимит места');
    expect(s.world.placeItem('decor_globe', 1).ok, isFalse,
        reason: 'не куплено');
    expect(s.world.journal.length, before, reason: 'отказ не пишет журнал');
  });

  // К10: расстановка переживает перезапуск. Уронит: позиции живут в
  // памяти процесса или журнал их не сворачивает.
  test('К10: расстановка после перезапуска та же', () async {
    final Directory dir = _dir();
    final SavedWorld first = await _withDecor(dir);
    expect(first.world.placeItem('poster_city', 2).ok, isTrue);
    expect(first.world.placeItem('poster_city', 3).ok, isTrue); // передвинул
    await first.flush();
    final SavedWorld again =
        await openSavedWorld(read: _read, storage: FileStorage(dir));
    expect(again.world.snapshot.placements, <String, int>{'poster_city': 3});
  });
}
