/// Акции на еду (Настя 20.10: «каждый день случайные скидки 5–10 % на
/// какую-то еду»). Чистая функция дня: одна и та же неделя и день дают одни и
/// те же акции — в игре, в тестах и в симуляторе, без нового поля в журнале.
library;

/// Скидка в процентах по блюдам дня: от [minItems] до [maxItems] блюд из
/// [foodIds] (домашнее меню туда не передают: каша и так в счёте недели),
/// скидка от [minPct] до [maxPct]. [maxItems] 0 — акций нет.
Map<String, int> foodSalesFor({
  required List<String> foodIds,
  required int week,
  required int day,
  int minItems = 1,
  int maxItems = 3,
  int minPct = 5,
  int maxPct = 10,
}) {
  if (maxItems <= 0 || foodIds.isEmpty || week <= 0) return const <String, int>{};
  int state = _mix(week * 1009 + day * 31 + 7);
  int next(int n) {
    state = _mix(state + 0x9e3779b9);
    return n <= 0 ? 0 : state % n;
  }

  final int lo = minItems.clamp(0, foodIds.length);
  final int hi = maxItems.clamp(lo, foodIds.length);
  final int count = lo + next(hi - lo + 1);
  final List<String> pool = List<String>.of(foodIds);
  final Map<String, int> out = <String, int>{};
  for (int i = 0; i < count && pool.isNotEmpty; i++) {
    final String id = pool.removeAt(next(pool.length));
    out[id] = minPct + next(maxPct - minPct + 1);
  }
  return out;
}

/// Цена со скидкой [pct] %: округление до целой монеты, не меньше 1.
int salePrice(int price, int pct) {
  if (pct <= 0) return price;
  final int p = (price * (100 - pct) / 100).round();
  return p < 1 ? 1 : p;
}

int _mix(int v) {
  int x = v & 0xffffffff;
  x ^= x >> 16;
  x = (x * 0x85ebca6b) & 0xffffffff;
  x ^= x >> 13;
  x = (x * 0xc2b2ae35) & 0xffffffff;
  x ^= x >> 16;
  return x & 0x7fffffff;
}
