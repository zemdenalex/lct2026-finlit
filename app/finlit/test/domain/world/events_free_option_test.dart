import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/world_config.dart';
import 'package:finlit/domain/world/world_events.dart';
import 'package:finlit/domain/world/world_game.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';

/// В каждом событии есть вариант, доступный без монет (`events.json → _note`:
/// «неправильных вариантов нет, есть последствия»). Иначе ребёнок без денег
/// не может закрыть событие — оно висит до конца недели. Найдено симулятором
/// 17.10: `headphones_broke` (оба варианта платные).
/// Уронит: новое событие только с платными вариантами.
void main() {
  test('каждое событие: без монет хотя бы один вариант доступен', () {
    final WorldConfig c = contentDayConfig;
    final List<String> stuck = <String>[];
    for (final WorldEventSpec e in c.events) {
      final WorldGame w = WorldGame(config: c);
      ok(w.startWeek());
      // Все карманные — в копилку: в НУЖНО, ХОЧУ и заработке по нулям.
      ok(w.plan(needs: 0, wants: 0, goal: w.snapshot.unallocated));
      if (w.pendingEvent case final PendingEvent first) {
        ok(w.resolveEvent(first.choices
            .firstWhere((PendingEventChoice x) => x.available)
            .id));
      }
      expect(w.snapshot.want + w.snapshot.free + w.snapshot.need, 0);
      if (w.pendingEvent?.id == e.id) continue;
      ok(w.demoShowEvent(e.id));
      final PendingEvent p = w.pendingEvent!;
      if (!p.choices.any((PendingEventChoice x) => x.available)) {
        stuck.add(e.id);
      }
    }
    expect(stuck, isEmpty);
  });
}
