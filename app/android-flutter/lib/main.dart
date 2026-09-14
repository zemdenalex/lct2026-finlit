import 'package:flutter/material.dart';

import 'routes.dart';
import 'theme.dart';

void main() => runApp(const FinlitApp());

/// Application shell.
///
/// Deliberately holds no feature logic. The ТЗ lands 15.09 00:00 and can still
/// change the age range, the platform requirements and the mechanics, so
/// anything the ТЗ could overturn — lesson content, budget models, reward
/// mechanics, real screens — is NOT written yet. What is here is only what the
/// ТЗ cannot overturn: an app that launches, navigates and is themed in one place.
class FinlitApp extends StatelessWidget {
  const FinlitApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Финграмотность',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      darkTheme: buildAppTheme(brightness: Brightness.dark),
      initialRoute: AppRoutes.onboarding,
      routes: appRoutes,
    );
  }
}
