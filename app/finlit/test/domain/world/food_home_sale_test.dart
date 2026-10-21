import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/food_sale.dart';
import 'package:finlit/domain/world/world_config.dart';
import 'package:finlit/domain/world/world_game.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';

/// Настя 20.10 (Денис: «Слушайся Настю»), числа сборки с днями.
///
/// 1. Дома всегда каша с хлебом: выбора домашнего меню нет, счёт еды недели
///    на старте — 7 × 70 = 490 (+ жильё 250 = 740). Уронит: «Готовить дома»
///    снова меняет меню, и счёт растёт до 1210 (бургер дома).
/// 2. Акции дня: 1–3 блюда, 5–10 %, не на кашу; одинаковы для одного дня;
///    «Купить и съесть» списывает цену со скидкой. Уронит: скидка только на
///    витрине, а списали полную цену; скидка на домашнюю кашу.
void main() {
  WorldGame living() {
    final WorldGame w = contentDayWorld();
    ok(w.startWeek());
    ok(w.plan(needs: w.snapshot.unallocated, wants: 0, goal: 0));
    return w;
  }

  test('дома всегда каша: счёт недели 490 за еду, меню не меняется', () {
    final WorldGame w = living();
    final WorldFood simple = w.config.food(w.config.simpleFoodId)!;
    expect(w.config.homeFoodFixed, isTrue);
    expect(w.snapshot.foodId, simple.id);
    expect(w.weeklyBillParts.food, simple.price * w.config.mealsPerWeek);
    expect(w.weeklyBillParts.food, 490, reason: 'Настя: 7 × 70');
    final int bill = w.snapshot.weeklyBill;
    final WorldResult r = w.chooseFood('food_burger');
    expect(r.ok, isFalse);
    expect(r.reasonCode, 'food.home_fixed');
    expect(w.snapshot.weeklyBill, bill);
    expect(w.snapshot.foodId, simple.id);
  });

  test('акции дня: 1–3 блюда, 5–10 %, не каша, одинаковые в один день', () {
    final WorldGame a = living();
    final WorldGame b = living();
    final Map<String, int> sales = a.foodSalesToday;
    expect(sales.length, inInclusiveRange(1, 3));
    expect(sales.keys, isNot(contains(a.config.simpleFoodId)));
    for (final int pct in sales.values) {
      expect(pct, inInclusiveRange(5, 10));
    }
    expect(b.foodSalesToday, sales, reason: 'тот же день — те же акции');
  });

  test('акции меняются по дням недели', () {
    final List<String> ids = <String>[
      for (final WorldFood f in contentDayConfig.foods)
        if (f.id != contentDayConfig.simpleFoodId) f.id,
    ];
    final Set<String> days = <String>{
      for (int d = 1; d <= 7; d++)
        foodSalesFor(foodIds: ids, week: 1, day: d).toString(),
    };
    expect(days.length, greaterThan(3));
  });

  test('«Купить и съесть» по акции списывает цену со скидкой', () {
    final WorldGame w = living();
    final MapEntry<String, int> sale = w.foodSalesToday.entries.first;
    final WorldFood f = w.config.food(sale.key)!;
    final int before = w.snapshot.need + w.snapshot.free + w.snapshot.want;
    final WorldResult r = w.eat(f.id);
    expect(r.ok, isTrue, reason: r.reason);
    final int paid =
        before - (w.snapshot.need + w.snapshot.free + w.snapshot.want);
    expect(paid, salePrice(f.price, sale.value));
    expect(paid, lessThan(f.price));
  });

  test('запасной режим «неделя» — как сдано: меню можно менять, акций нет',
      () {
    final WorldGame w = contentWorld();
    ok(w.startWeek());
    ok(w.plan(needs: w.snapshot.unallocated, wants: 0, goal: 0));
    expect(w.foodSalesToday, isEmpty);
    expect(w.chooseFood('food_burger').ok, isTrue);
  });
}
