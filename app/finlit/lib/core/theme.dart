import 'package:flutter/material.dart';

import '../domain/models/envelope.dart';

/// Токены оформления.
///
/// 🔴 Тема только светлая. Тёмная означала бы второй набор цветов и второй
/// прогон проверки контраста — при том, что дети играют днём, а §3.6
/// требует единообразного контраста, а не двух тем. Это осознанный отказ,
/// записанный в журнал решений.
abstract final class AppColors {
  static const Color bg = Color(0xFFFFF8EF);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF1F2430);
  static const Color inkSoft = Color(0xFF5A6472);
  static const Color line = Color(0xFFE6DFD4);

  static const Color primary = Color(0xFF1D5FCB);

  /// У каждого конверта свой цвет — но цвет **никогда не единственный**
  /// носитель смысла (§3.6.5): рядом всегда иконка и подпись словами.
  static const Color needs = Color(0xFF1B7F4B);
  static const Color wants = Color(0xFFC2410C);
  static const Color savings = Color(0xFF6D28D9);

  static const Color needsBg = Color(0xFFE8F5EE);
  static const Color wantsBg = Color(0xFFFDEEE6);
  static const Color savingsBg = Color(0xFFF0EAFB);

  static const Color coin = Color(0xFFB8860B);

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

  static IconData iconOf(Envelope e) => switch (e) {
        Envelope.needs => Icons.restaurant,
        Envelope.wants => Icons.sports_soccer,
        Envelope.savings => Icons.savings,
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

/// Минимальные размеры интерактивных элементов.
///
/// §3.6.3 рекомендует 48×48 dp. Для семилетки этого мало: берём 56 как
/// минимум и 64 для главных игровых кнопок. Это выше и требования ТЗ,
/// и уровня AAA WCAG.
abstract final class TapSize {
  static const double min = 56;
  static const double primary = 64;
}

ThemeData buildAppTheme() {
  const String family = 'Roboto';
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
    scaffoldBackgroundColor: AppColors.bg,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    fontFamily: family,
    // §3.6.4 требует не менее 16 sp для основного текста. Это требование
    // заказчика, а не норматив Android: официальной нормы «16 sp» у Material 3
    // нет, 16 — это размер bodyLarge в типошкале. Так и написано в документации.
    textTheme: const TextTheme(
      displaySmall: TextStyle(
          fontSize: 30, fontWeight: FontWeight.w800, color: AppColors.ink),
      headlineMedium: TextStyle(
          fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.ink),
      headlineSmall: TextStyle(
          fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.ink),
      titleLarge: TextStyle(
          fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.ink),
      titleMedium: TextStyle(
          fontSize: 18, fontWeight: FontWeight.w600, color: AppColors.ink),
      bodyLarge: TextStyle(fontSize: 18, height: 1.35, color: AppColors.ink),
      bodyMedium: TextStyle(fontSize: 16, height: 1.35, color: AppColors.ink),
      labelLarge: TextStyle(
          fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.ink),
    ),
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      backgroundColor: AppColors.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      // 🔴 Семейство указывается здесь явно: ThemeData.fontFamily применяется
      // к textTheme, но не к отдельным TextStyle внутри тем компонентов.
      // Без этого заголовок экрана рисовался другим шрифтом, чем всё остальное.
      titleTextStyle: TextStyle(
          fontFamily: family,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: AppColors.ink),
      iconTheme: IconThemeData(color: AppColors.ink, size: 28),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.line),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(TapSize.primary),
        textStyle: const TextStyle(
            fontFamily: family, fontSize: 18, fontWeight: FontWeight.w700),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(TapSize.min),
        foregroundColor: AppColors.ink,
        side: const BorderSide(color: AppColors.line, width: 2),
        textStyle: const TextStyle(
            fontFamily: family, fontSize: 18, fontWeight: FontWeight.w600),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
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
