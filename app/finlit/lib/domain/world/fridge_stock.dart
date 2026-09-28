/// Холодильник в комнате — видимый запас еды недели (фидбек дизайнера
/// 28.09, п. 7, этап 4; решение Дениса 28.09).
///
/// 🔴 Не показатель: нового числа в сохранении нет, штрафа и «голода» нет,
/// счёт за еду в конце недели прежний. Запас **выводится** из того, что журнал
/// уже знает: номер недели, уровень еды, игровые дни недели и перекусы.
/// Пустой холодильник — просто пустой.
library;

import 'contract.dart';

/// Порций еды недели в полном холодильнике.
///
/// Неделя — запас ⚡, а не календарь (`economy.json → week`). Базовые 10 ⚡
/// при самом дешёвом игровом дне 2 ⚡ (досуг 1 ⚡ + 1 ⚡ «на жизнь») — не
/// больше 5 дней, поэтому 5 порций: обычная неделя кончается с остатком,
/// самая длинная — с пустым холодильником. Константа кода, а не
/// `economy.json`: экономика этапом 4 не меняется.
const int fridgeWeekPortions = 5;

/// Что сейчас в холодильнике.
class FridgeStock {
  const FridgeStock({this.foodId, this.food = 0, this.snacks = 0});

  static const FridgeStock empty = FridgeStock();

  /// Уровень еды недели — какую картинку класть на полки.
  final String? foodId;

  /// Порций еды недели.
  final int food;

  /// Перекусов из магазина.
  final int snacks;

  /// Всего порций: столько дней ещё есть что поесть.
  int get portions => food + snacks;

  @override
  bool operator ==(Object other) =>
      other is FridgeStock &&
      other.foodId == foodId &&
      other.food == food &&
      other.snacks == snacks;

  @override
  int get hashCode => Object.hash(foodId, food, snacks);

  @override
  String toString() => 'FridgeStock($foodId: food $food, snacks $snacks)';
}

/// Запас по правилу (`docs/sdacha/06-formuly.md`, «Холодильник»):
///
/// * до первой недели ([weekNo] 0) — пусто;
/// * с начала недели — [weekPortions] порций еды уровня [foodId]; смена
///   уровня посреди недели меняет только картинку, не число;
/// * каждый игровой день недели ([daysThisWeek]) съедает одну порцию:
///   сначала еду недели, потом перекусы;
/// * перекус из магазина ([snacksThisWeek]) — +1 порция;
/// * меньше нуля не бывает; новая неделя — снова полный.
FridgeStock fridgeStock({
  required int weekNo,
  required String? foodId,
  required int daysThisWeek,
  required int snacksThisWeek,
  int weekPortions = fridgeWeekPortions,
}) {
  if (weekNo <= 0) return FridgeStock.empty;
  final int eaten = daysThisWeek < 0 ? 0 : daysThisWeek;
  final int food = weekPortions - eaten;
  final int snacks = snacksThisWeek < 0 ? 0 : snacksThisWeek;
  return FridgeStock(
    foodId: foodId,
    food: food < 0 ? 0 : food,
    snacks: food < 0 ? (snacks + food < 0 ? 0 : snacks + food) : snacks,
  );
}

/// Запас из снимка мира.
FridgeStock fridgeOf(ResourceSnapshot s) => fridgeStock(
      weekNo: s.weekNo,
      foodId: s.foodId,
      daysThisWeek: s.daysThisWeek,
      snacksThisWeek: s.snacksThisWeek,
    );
