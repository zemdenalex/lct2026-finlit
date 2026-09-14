import 'package:flutter/material.dart';

import 'features/onboarding/onboarding_screen.dart';
import 'features/shell/home_shell.dart';

/// Route names.
///
/// Plain `Navigator` with a named route table, on purpose — no `go_router`.
/// go_router earns its keep with deep links and nested shell routes, and a
/// kids' app built in 14 days is unlikely to need either. A dependency that
/// does not pay for itself is also a second thing to learn for whoever is
/// picking up Dart as they go.
///
/// If deep linking turns out to be required by the ТЗ, swapping this file for
/// go_router is a contained change: nothing outside it knows how routing works.
abstract final class AppRoutes {
  static const onboarding = '/';
  static const home = '/home';
}

final Map<String, WidgetBuilder> appRoutes = <String, WidgetBuilder>{
  AppRoutes.onboarding: (_) => const OnboardingScreen(),
  AppRoutes.home: (_) => const HomeShell(),
};
