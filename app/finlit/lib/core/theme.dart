import 'package:flutter/material.dart';

import '../domain/models/envelope.dart';
import 'icons.dart';

/// Токены оформления. Направление — «Тетрадь и конверты»,
/// см. `docs/dizayn-napravlenie.md`.
///
/// 🔴 Тема только светлая. Тёмная означала бы второй набор цветов и второй
/// прогон проверки контраста — при том, что дети играют днём, а §3.6
/// требует единообразного контраста, а не двух тем. Это осознанный отказ,
/// записанный в журнал решений.
abstract final class AppColors {
  /// Бумага в клетку, а не тёплый крем. Тёплый бежевый фон — самый частый
  /// признак сгенерированного макета; здесь фон холодный и отсылает к
  /// тетрадному листу, на котором ребёнок и считает.
  static const Color paper = Color(0xFFF5F7FC);
  static const Color surface = Color(0xFFFFFFFF);

  /// Клетка. Появляется только там, где идёт счёт монеток, — не как фактура.
  static const Color grid = Color(0xFFDDE4F4);

  static const Color ink = Color(0xFF1E2749);
  static const Color inkSoft = Color(0xFF5A6486);
  static const Color line = Color(0xFFC8D2E8);

  static const Color primary = Color(0xFF2B44C7);

  /// У каждого конверта свой цвет — но цвет **никогда не единственный**
  /// носитель смысла (§3.6.5): рядом всегда пиктограмма и подпись словами.
  static const Color needs = Color(0xFF1F7A58);
  static const Color wants = Color(0xFFD4376A);
  static const Color savings = Color(0xFF4B3BB5);

  static const Color needsBg = Color(0xFFE4F2EC);
  static const Color wantsBg = Color(0xFFFBE7EE);
  static const Color savingsBg = Color(0xFFE9E7F8);

  static const Color coin = Color(0xFFDFA22C);
  static const Color coinDeep = Color(0xFFA8720F);

  static Color of(Envelope e) => switch (e) {
        Envelope.needs => needs,
        Envelope.wants => wants,
        Envelope.savings => savings,
      };

  static Color bgOf(Envelope e) => switch (e) {
        Envelope.needs => needsBg,
        Envelope.wants => wantsBg,
        Envelope.savings => savingsBg,
      };

  /// 🔴 Токены больше не выдают `IconData`. Material-иконки нарисованы для
  /// взрослых интерфейсов: «Нужное» выглядело столовым прибором из ресторана,
  /// а монетка — долларом. Весь набор рисуется вектором, см. `icons.dart`.
  static Pic picOf(Envelope e) => switch (e) {
        Envelope.needs => Pic.bowl,
        Envelope.wants => Pic.ball,
        Envelope.savings => Pic.jar,
      };
}

/// Шкала отступов. Отдельные числа в виджетах запрещены: иначе «сделать
/// покрупнее для семилеток» превращается в охоту по файлам.
abstract final class Gap {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}

/// Скругления назначены по роли, а не одно на всё.
///
/// Одинаковый радиус на карточке, кнопке и поле ввода — тот самый «набор
/// одинаковых карточек», по которому макет и опознаётся как шаблонный.
/// Здесь конверт мягче кнопки, а кнопка мягче поля.
abstract final class Radii {
  /// Конверты и карточки предметов: мягкие, как бумага.
  static const double envelope = 22;

  /// Кнопки: собраннее.
  static const double button = 14;

  /// Поля, чипы и мелкие плашки: почти прямые углы.
  static const double chip = 8;
}

/// Минимальные размеры интерактивных элементов.
///
/// §3.6.3 рекомендует 48×48 dp. Для семилетки этого мало: берём 56 как
/// минимум и 64 для главных игровых кнопок. Это выше и требования ТЗ,
/// и уровня AAA WCAG.
abstract final class TapSize {
  static const double min = 56;
  static const double primary = 64;
}

/// Тайминги и кривые движения (§6 «Визуального направления»).
///
/// 🔴 Из диапазонов Material 3 здесь всегда взята **верхняя** граница.
/// Взрослому хватает 200 мс, чтобы понять, что произошло; семилетке нужно
/// успеть проследить за предметом глазами — иначе движение не объясняет
/// изменение, а просто мелькает. Ровно поэтому монетка летит полсекунды,
/// а не 200 мс, как в интерфейсе для взрослых.
///
/// 🔴 Ни одна из этих длительностей не берётся напрямую: экран спрашивает
/// `context.motion(Motion.x)` — там решается, движение сейчас разрешено
/// или длительность обнуляется (`lib/core/feel.dart`).
abstract final class Motion {
  /// Нажатие, галочка: подтверждение касания.
  static const Duration tap = Duration(milliseconds: 180);

  /// Смена состояния карточки.
  static const Duration state = Duration(milliseconds: 300);

  /// Появление элемента.
  static const Duration enter = Duration(milliseconds: 380);

  /// Перелёт монетки из рук в конверт.
  static const Duration flight = Duration(milliseconds: 500);

  /// Одна точка показателя. Общая длительность — столько на каждую
  /// загоревшуюся точку, а не на всю шкалу.
  static const Duration meterDot = Duration(milliseconds: 180);

  /// Счётчик суммы досчитывает до нового числа.
  static const Duration count = Duration(milliseconds: 360);

  /// Финни подрос: новая стадия развития.
  static const Duration stageUp = Duration(milliseconds: 520);

  /// Финни отвечает на действие ребёнка — один кивок.
  static const Duration nod = Duration(milliseconds: 460);

  /// Цель набрана: единственный праздник за игру.
  static const Duration cheer = Duration(milliseconds: 600);

  /// Кривая нажатия.
  static const Curve tapCurve = Easing.standard;

  /// Предмет летит и останавливается в новом месте.
  static const Curve travel = Easing.emphasizedDecelerate;

  /// Рост стадии: перелёт и возврат, «живое» движение.
  static const Curve stageCurve = Curves.elasticOut;

  /// Кивок: короткий перелёт через положение покоя.
  static const Curve nodCurve = Curves.easeOutBack;
}

/// Глубина «бумажной аппликации»: сплошной сдвинутый край вместо размытия.
///
/// 🔴 Размытая серая тень `rgba(0,0,0,.1)` под каждой карточкой — признак
/// шаблонного макета. Здесь под элементом лежит второй лист того же цвета,
/// сдвинутый на пару пикселей: так выглядит вырезанная и наклеенная бумага,
/// и так тень остаётся видимой при включённой высокой контрастности.
abstract final class Paper {
  static List<BoxShadow> cut(Color edge, {double depth = 3}) =>
      <BoxShadow>[BoxShadow(color: edge, offset: Offset(0, depth))];

  /// Край для белой поверхности на бумажном фоне.
  static const Color edge = Color(0xFFD3DBEC);
}

ThemeData buildAppTheme() {
  const String family = AppType.family;
  const ColorScheme scheme = ColorScheme.light(
    primary: AppColors.primary,
    onPrimary: Colors.white,
    secondary: AppColors.savings,
    onSecondary: Colors.white,
    surface: AppColors.surface,
    onSurface: AppColors.ink,
    error: Color(0xFFB3261E),
    onError: Colors.white,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.paper,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    fontFamily: family,
    // §3.6.4 требует не менее 16 sp для основного текста. Это требование
    // заказчика, а не норматив Android: официальной нормы «16 sp» у Material 3
    // нет, 16 — это размер bodyLarge в типошкале. Так и написано в документации.
    textTheme: const TextTheme(
      displaySmall: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w800,
          height: 1.1,
          letterSpacing: -0.5,
          color: AppColors.ink),
      headlineMedium: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w800,
          height: 1.15,
          letterSpacing: -0.3,
          color: AppColors.ink),
      headlineSmall: TextStyle(
          fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.ink),
      titleLarge: TextStyle(
          fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.ink),
      titleMedium: TextStyle(
          fontSize: 18, fontWeight: FontWeight.w600, color: AppColors.ink),
      bodyLarge: TextStyle(fontSize: 20, height: 1.5, color: AppColors.ink),
      bodyMedium: TextStyle(fontSize: 18, height: 1.5, color: AppColors.ink),
      labelLarge: TextStyle(
          fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.ink),
    ),
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      backgroundColor: AppColors.paper,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      // 🔴 Семейство указывается здесь явно: ThemeData.fontFamily применяется
      // к textTheme, но не к отдельным TextStyle внутри тем компонентов.
      // Без этого заголовок экрана рисовался другим шрифтом, чем всё остальное.
      titleTextStyle: TextStyle(
          fontFamily: family,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
          color: AppColors.ink),
      iconTheme: IconThemeData(color: AppColors.ink, size: 28),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.envelope),
        side: const BorderSide(color: AppColors.line),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(TapSize.primary),
        textStyle: const TextStyle(
            fontFamily: family, fontSize: 18, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.button)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(TapSize.min),
        foregroundColor: AppColors.ink,
        side: const BorderSide(color: AppColors.line, width: 2),
        textStyle: const TextStyle(
            fontFamily: family, fontSize: 18, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.button)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(TapSize.min, TapSize.min),
        textStyle: const TextStyle(
            fontFamily: family, fontSize: 18, fontWeight: FontWeight.w600),
      ),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.line, thickness: 1),
  );
}

/// Гарнитура приложения.
///
/// Вынесена отдельно, потому что смена шрифта — это одна строка здесь и
/// раздел `fonts:` в pubspec, а не правка полутора сотен мест.
abstract final class AppType {
  static const String family = 'Onest';
}

/// 🔴 Про кегль. §3.6.4 требует «не менее 16 sp», и это пол, а не норма.
/// Единственный типографский параметр с сильной доказательной базой у детей —
/// именно размер: Wilkins и др. (2009) на детях 7–9 лет получили +9 % скорости
/// понимания от увеличения кегля на 19 %, а Hughes & Wilkins (2000) показали,
/// что на мелком тексте растёт число ошибок во всех возрастах. Поэтому основной
/// текст здесь 18–20 sp, а не 16.
///
/// Обратное решение, тоже по данным: **межбуквенный интервал не трогаем**.
/// Разрядка помогает только детям с дислексией, а Galliussi и др. (2020) на 128
/// детях показали, что увеличенный межбуквенный без межсловного — худший из
/// четырёх вариантов и замедляет всех. Значение по умолчанию оставлено как есть.
