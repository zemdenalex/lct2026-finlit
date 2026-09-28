import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/fridge_stock.dart';
import 'package:finlit/domain/world/world_game.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';

/// Холодильник — видимый запас еды недели (фидбек дизайнера 28.09, п. 7,
/// этап 4). Правило — `docs/sdacha/06-formuly.md`, «Холодильник».
void main() {
  // Защищает: само правило запаса. Уронит: день съедает перекус раньше еды
  // недели, запас уходит в минус, до первой недели холодильник полон, смена
  // числа порций в неделю.
  group('правило', () {
    const List<(String, int, int, int, int, int)> rows =
        <(String, int, int, int, int, int)>[
      // что, неделя, дней, перекусов → еды, перекусов
      ('до первой недели — пусто', 0, 0, 0, 0, 0),
      ('до первой недели и с перекусом — пусто', 0, 0, 1, 0, 0),
      ('начало недели — полный', 1, 0, 0, 5, 0),
      ('день — минус порция', 1, 1, 0, 4, 0),
      ('три дня', 3, 3, 0, 2, 0),
      ('пятый день — еда недели кончилась', 2, 5, 0, 0, 0),
      ('перекус — плюс порция', 1, 0, 1, 5, 1),
      ('день ест еду недели, перекус лежит', 1, 2, 2, 3, 2),
      ('еда недели кончилась — день ест перекус', 1, 6, 2, 0, 1),
      ('всё съедено — ноль, не минус', 1, 9, 2, 0, 0),
      ('отрицательные дни не добавляют еды', 1, -3, 0, 5, 0),
    ];
    for (final (String what, int week, int days, int snacks, int food, int left)
        in rows) {
      test(what, () {
        final FridgeStock s = fridgeStock(
            weekNo: week,
            foodId: 'food_regular',
            daysThisWeek: days,
            snacksThisWeek: snacks);
        expect((s.food, s.snacks), (food, left));
        expect(s.portions, food + left);
        expect(s.portions, greaterThanOrEqualTo(0));
      });
    }
  });

  // Защищает: запас выводится из журнала мира — одинаково у фейка и у
  // движка, на которых строятся экраны. Уронит: день недели не считается
  // (досуг или смена не едят), неделя не наполняет холодильник заново,
  // выбор еды посреди недели наполняет его снова, перекус не ложится на полку.
  forEachWorld((WorldKind kind) {
    test('неделя: полный → дни едят → перекус → новая неделя полная', () {
      final World w = kind.make();
      expect(fridgeOf(w.snapshot), FridgeStock.empty);
      ok(w.startWeek());
      ok(w.plan(needs: 0, wants: w.snapshot.unallocated, goal: 0));
      FridgeStock f = fridgeOf(w.snapshot);
      expect(f.food, fridgeWeekPortions);
      expect(f.snacks, 0);
      expect(f.foodId, 'food_simple');

      ok(w.leisure('park'));
      ok(w.leisure('park'));
      expect(fridgeOf(w.snapshot).food, fridgeWeekPortions - 2);

      // Выбор еды посреди недели меняет картинку, а не число.
      ok(w.chooseFood('food_tasty'));
      f = fridgeOf(w.snapshot);
      expect((f.foodId, f.food), ('food_tasty', fridgeWeekPortions - 2));

      ok(w.buy('snack'));
      expect(fridgeOf(w.snapshot).snacks, 1);
      expect(fridgeOf(w.snapshot).portions, fridgeWeekPortions - 2 + 1);

      ok(w.sleep());
      // Итоги недели: остаток на полках до новой недели.
      expect(fridgeOf(w.snapshot).portions, fridgeWeekPortions - 1);
      ok(w.payBills());
      ok(w.startWeek());
      f = fridgeOf(w.snapshot);
      expect(
          (f.foodId, f.food, f.snacks), ('food_tasty', fridgeWeekPortions, 0));
    });

    test('длинная неделя: еда недели кончилась, дальше едят перекусы', () {
      final World w = kind.make();
      ok(w.startWeek());
      ok(w.plan(needs: 0, wants: w.snapshot.unallocated, goal: 0));
      ok(w.buy('snack'));
      ok(w.buy('snack'));
      int days = 0;
      while (w.phase == WeekPhase.living &&
          w.canDo(WorldAction.leisure, id: 'park') == null) {
        ok(w.leisure('park'));
        days++;
      }
      expect(days, greaterThan(fridgeWeekPortions),
          reason: 'настройка: неделя длиннее запаса еды');
      final FridgeStock f = fridgeOf(w.snapshot);
      expect(f.food, 0);
      expect(f.snacks, (2 - (days - fridgeWeekPortions)).clamp(0, 2));
    });
  });

  // Защищает: запас после перезапуска тот же (ТЗ 2.5.13.1) — он выводится из
  // журнала, а не из памяти экрана. Не простая еда и прожитые дни — иначе
  // значения по умолчанию совпали бы и без журнала.
  test('сохранили → восстановили → тот же холодильник', () {
    final WorldGame w = contentWorld();
    ok(w.startWeek());
    ok(w.plan(needs: 0, wants: w.snapshot.unallocated, goal: 0));
    ok(w.chooseFood('food_tasty'));
    ok(w.leisure('park'));
    ok(w.completeJob('cashier', score: 0.5));
    ok(w.buy('snack'));
    final FridgeStock before = fridgeOf(w.snapshot);
    expect(before, const FridgeStock(foodId: 'food_tasty', food: 3, snacks: 1));

    final WorldGame again =
        WorldGame.fromJson(w.toJson(), config: contentConfig);
    expect(fridgeOf(again.snapshot), before);
    expect(again.snapshot.foodId, 'food_tasty');
  });
}
