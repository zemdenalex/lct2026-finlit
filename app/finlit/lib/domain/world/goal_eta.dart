import 'contract.dart';

/// Примерный срок до цели по среднему пополнению копилки (ТЗ 2.5.7.4).
///
/// Считается из [World.weekHistory], без изменения контракта: оба мира
/// отдают одну и ту же историю.
///
/// - Берутся последние до [goalEtaWindow] **закрытых** недель
///   ([WeekPlanFact.billsPaid]); идущая неделя не считается — она ещё не
///   кончилась.
/// - Пополнение недели — чистое отложенное [WeekPlanFact.goal].actual
///   (взносы в ЦЕЛЬ минус снятое), то же число, что в итогах недели.
/// - Среднее ≤ 0 или закрытых недель нет — срока нет ([GoalEta.perWeek]
///   null) и [GoalEta.reason] объясняет почему.
/// - Недели = ⌈осталось ÷ среднее⌉ целочисленно:
///   `(remaining·n + sum − 1) ~/ sum`.
class GoalEta {
  const GoalEta._({this.perWeek, this.weeks, this.reason});

  /// Среднее пополнение за неделю, округлённое для показа (не меньше 1).
  final int? perWeek;

  /// Сколько недель до цели при таком темпе.
  final int? weeks;

  /// Почему срока нет; null, когда срок есть.
  final GoalEtaGap? reason;

  bool get hasEstimate => weeks != null;
}

/// Почему срок не посчитать.
enum GoalEtaGap {
  /// Ни одна неделя ещё не закрыта.
  noClosedWeeks,

  /// За последние недели копилка не выросла (или уменьшилась).
  notGrowing,
}

/// Сколько последних закрытых недель усредняется.
const int goalEtaWindow = 3;

/// Срок до цели: [remaining] — сколько ещё не хватает (цена − копилка).
/// При [remaining] ≤ 0 — null: цель уже можно купить, срок не нужен.
GoalEta? goalEta(List<WeekPlanFact> history, int remaining) {
  if (remaining <= 0) return null;
  final List<WeekPlanFact> closed =
      history.where((WeekPlanFact w) => w.billsPaid).toList();
  if (closed.isEmpty) {
    return const GoalEta._(reason: GoalEtaGap.noClosedWeeks);
  }
  final List<WeekPlanFact> last = closed.length <= goalEtaWindow
      ? closed
      : closed.sublist(closed.length - goalEtaWindow);
  final int n = last.length;
  final int sum =
      last.fold<int>(0, (int s, WeekPlanFact w) => s + w.goal.actual);
  if (sum <= 0) return const GoalEta._(reason: GoalEtaGap.notGrowing);
  return GoalEta._(
    // Среднее меньше половины монеты всё равно больше нуля.
    perWeek: (sum / n).round() < 1 ? 1 : (sum / n).round(),
    weeks: (remaining * n + sum - 1) ~/ sum,
  );
}
