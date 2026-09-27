import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/fake_world.dart';
import 'package:finlit/features/world/world_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ловит: цена в каталоге экранов разошлась с миром — ребёнок видит одну
/// сумму, а списывается другая. Проверяется покупкой: при нехватке ровно в
/// нехватке мир отказывает и называет недостающую сумму.
void main() {
  test('цены целей в каталоге совпадают с миром', () {
    for (final CatalogEntry e
        in worldCatalog.where((CatalogEntry e) => e.isGoal)) {
      final World w = FakeWorld()..startWeek();
      final int unallocated = w.snapshot.unallocated;
      expect(w.plan(needs: 0, wants: 0, goal: unallocated).ok, isTrue);
      w.chooseGoal(e.id);
      final int need = e.price - w.snapshot.goal;
      if (need > 0) {
        final WorldResult r = w.buy(e.id);
        expect(r.ok, isFalse, reason: e.id);
        expect(r.reason, contains('$need'), reason: '${e.id}: ${r.reason}');
      }
    }
  });
}
