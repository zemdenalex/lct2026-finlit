import 'content.dart';
import 'models/goal.dart';

/// Своя цель — §2.5.7.1: «возможность создать простую цель из установленного
/// набора параметров».
///
/// 🔴 Цель целиком помещается в идентификатор: `custom:<номер названия>:<цена>`.
/// Название берётся из `content.customGoalTitles`, цена — из
/// `content.customGoalPrices`, то есть придумать произвольную строку или
/// произвольное число ребёнок не может, и в профиле не появляется ни одного
/// свободно введённого текста (§3.5.1 — без сбора персональных данных).
/// Побочная выгода: цель переживает перезапуск, не требуя нового поля
/// в профиле, — достаточно [restore] при открытии экрана.
abstract final class CustomGoals {
  static const String prefix = 'custom:';
  static const String icon = 'custom';

  static bool isCustom(String? id) => id != null && id.startsWith(prefix);

  static String idFor(int titleIndex, int price) => '$prefix$titleIndex:$price';

  /// Разбор идентификатора обратно в цель. null — если идентификатор
  /// не наш или ссылается на название, которого в контенте больше нет
  /// (например, контент обновили между версиями).
  static Goal? decode(GameContent content, String id) {
    if (!isCustom(id)) return null;
    final List<String> parts = id.substring(prefix.length).split(':');
    if (parts.length != 2) return null;
    final int? index = int.tryParse(parts[0]);
    final int? price = int.tryParse(parts[1]);
    if (index == null || price == null) return null;
    if (index < 0 || index >= content.customGoalTitles.length) return null;
    return Goal(
      id: id,
      title: content.customGoalTitles[index],
      price: price,
      // Своя цель может оказаться и впечатлением, и вещью — набор названий
      // в goals.json содержит и то и другое, поэтому отдельной пометки нет.
      isExperience: false,
      icon: icon,
    );
  }

  /// Кладёт свою цель в список целей контента, чтобы `game.goal` её нашёл.
  ///
  /// Вызывается при загрузке профиля: после перезапуска приложения в профиле
  /// остаётся только идентификатор, а список целей собирается из goals.json
  /// заново. Если не восстановить, главный экран покажет «цель не выбрана»
  /// у ребёнка, который цель выбрал, — то есть §2.5.13 нарушается молча.
  static void restore(GameContent content, String? goalId) {
    if (!isCustom(goalId)) return;
    if (content.goal(goalId) != null) return;
    final Goal? g = decode(content, goalId!);
    if (g != null) content.goals.add(g);
  }
}
