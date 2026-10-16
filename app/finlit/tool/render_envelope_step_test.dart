// Рендер страницы вариантов раскладки плана (проход демо 16.10, п. 2):
// docs/final/envelope-step/ (H004). Настоящая сценка плана знакомства,
// варианты — переключатель [planLook].
//   flutter test tool/render_envelope_step_test.dart  → build/envelope/*.png
import 'dart:io';
import 'dart:ui' as ui;

import 'package:finlit/core/theme.dart';
import 'package:finlit/core/world_theme.dart';
import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/features/world/onboarding/onboarding_script.dart';
import 'package:finlit/features/world/onboarding/onboarding_steps.dart';
import 'package:finlit/features/world/onboarding/world_onboarding_screen.dart';
import 'package:finlit/features/world/world_routes.dart';
import 'package:finlit/features/world/world_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../test/support/world_harness.dart' show contentScript, contentWorld;
import 'test_fonts.dart';

/// Знакомство: ник и облик выбраны, неделя 1 ждёт плана.
World _scenes() {
  final World w = contentWorld(
      onboarding: const OnboardingProgress(
          step: OnboardingProgress.stepMoney,
          nickname: 'Звёздочка',
          finniSpecies: 'finni-a2',
          finniLook: 3));
  w.startWeek();
  return w;
}

/// Кадр: что нажать после «Пропустить» (до сценки плана).
final Map<String, List<String>> _frames = <String, List<String>>{
  '1-start': <String>[],
  '2-plus3': <String>['plus:need', 'plus:need', 'plus:need'],
  '3-even': <String>['plan:even'],
};

void main() {
  setUpAll(loadAppFonts);
  setUp(rootBundle.clear);
  tearDown(() => planLook = PlanLook.asIs);
  for (final PlanLook look in PlanLook.values) {
    for (final MapEntry<String, List<String>> f in _frames.entries) {
      final bool quick = look == PlanLook.quick || look == PlanLook.step50Quick;
      if (f.key == '3-even' && !quick) continue;
      final String name = '${look.name}-${f.key}';
      testWidgets(name, (WidgetTester tester) async {
        planLook = look;
        tester.view.physicalSize = const Size(360, 640) * 2;
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        final GlobalKey key = GlobalKey();
        await tester.runAsync(() async {
          final World w = _scenes();
          await tester.pumpWidget(RepaintBoundary(
            key: key,
            child: Provider<OnboardingScript>.value(
              value: contentScript,
              child: ChangeNotifierProvider<WorldState>.value(
                value: WorldState(w),
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: buildAppTheme(),
                  routes: worldRoutes,
                  home: const WorldTheme(child: WorldOnboardingScreen()),
                ),
              ),
            ),
          ));
          Future<void> settle() async {
            for (int i = 0; i < 6; i++) {
              await Future<void>.delayed(const Duration(milliseconds: 40));
              await tester.pump(const Duration(milliseconds: 400));
            }
          }

          await settle();
          for (final String tap in <String>['onboarding:skip', ...f.value]) {
            final Finder t = find.byKey(ValueKey<String>(tap));
            await tester.ensureVisible(t);
            await tester.pump();
            await tester.tap(t);
            await settle();
          }
          final RenderRepaintBoundary b =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final ui.Image img = await b.toImage(pixelRatio: 2);
          final ByteData? png =
              await img.toByteData(format: ui.ImageByteFormat.png);
          final File out = File('build/envelope/$name.png');
          await out.create(recursive: true);
          await out.writeAsBytes(png!.buffer.asUint8List());
        });
      });
    }
  }
}
