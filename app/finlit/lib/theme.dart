import 'package:flutter/material.dart';

/// Design tokens for the app.
///
/// Every colour here is a PLACEHOLDER. The palette is Alina's call and comes out
/// of her competitor/market pass — see docs/zhurnal-resheniy.md. They live in one
/// file precisely so swapping them is one commit and not a hunt through widgets.
///
/// Direction agreed on the 13.09 call: bright, warm, cartoonish — the tone of
/// "Фиксики"/"Три кота", never a textbook. No third-party characters or meme
/// assets: that is a licensing ban, not a style preference.
abstract final class AppColors {
  static const seed = Color(0xFF2F6BFF);
  static const success = Color(0xFF1FA971);
  static const warning = Color(0xFFF5A524);
  static const danger = Color(0xFFE5484D);
}

/// Spacing scale. Used instead of bare numbers so the two age presentations can
/// be tightened or loosened in one place.
abstract final class AppSpacing {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 40.0;
}

ThemeData buildAppTheme({Brightness brightness = Brightness.light}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.seed,
    brightness: brightness,
  );

  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    // Larger default touch targets: the younger audience starts at 7 years old,
    // and Material's 48dp minimum is tuned for adult thumbs.
    materialTapTargetSize: MaterialTapTargetSize.padded,
    appBarTheme: AppBarTheme(
      centerTitle: true,
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.md),
        ),
      ),
    ),
  );
}
