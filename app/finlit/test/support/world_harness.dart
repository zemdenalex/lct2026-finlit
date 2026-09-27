import 'package:finlit/core/theme.dart';
import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/features/world/world_routes.dart';
import 'package:finlit/features/world/world_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Размеры, на которых проверяются экраны нового мира: альбомная —
/// основная, портрет от 360 dp обязан работать (`world_layout.dart`).
const Size landscape = Size(640, 360);
const Size portrait = Size(360, 640);
const Map<String, Size> bothOrientations = <String, Size>{
  'альбомная 640×360': landscape,
  'портрет 360×640': portrait,
};

/// Экран нового мира с [WorldState] над ним — без AppState и диска.
///
/// [world] по умолчанию — FakeWorld. Маршруты нового мира подключены,
/// так что переходы между экранами тоже проверяются.
Future<WorldState> pumpWorldScreen(
  WidgetTester tester,
  Widget screen, {
  World? world,
  WorldState? state,
  Size size = const Size(360, 640),
  double textScale = 1,
}) async {
  final WorldState ws = state ?? WorldState(world);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider<WorldState>.value(
      value: ws,
      child: MaterialApp(
        theme: buildAppTheme(),
        routes: worldRoutes,
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: screen,
      ),
    ),
  );
  await tester.pump();
  return ws;
}
