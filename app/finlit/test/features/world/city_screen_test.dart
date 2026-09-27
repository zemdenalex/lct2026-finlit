import 'package:finlit/core/theme.dart';
import 'package:finlit/features/world/city/city_screen.dart';
import 'package:finlit/features/world/world_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ловит: здание на карте или кнопка запасного списка ведёт не туда, «!»
/// стоит не над тем зданием, экран не влезает в 360 × 640 при шрифте 1,3.
///
/// Маршруты — заглушки с записью имени: проверяется сам переход, а не
/// чужие экраны, которые ещё в работе.
void main() {
  late List<RouteSettings> pushed;

  Future<void> pumpCity(WidgetTester tester,
      {String? eventBuildingId,
      double textScale = 1,
      Size size = const Size(360, 640)}) async {
    pushed = <RouteSettings>[];
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        theme: buildAppTheme(),
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: CityScreen(eventBuildingId: eventBuildingId),
        onGenerateRoute: (RouteSettings s) {
          pushed.add(s);
          return MaterialPageRoute<void>(
            settings: s,
            builder: (_) => Scaffold(body: Text('route ${s.name}')),
          );
        },
      ));
      // Реестр, картинки и альфа спрайтов читаются из бандла.
      for (int i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    await tester.pump();
  }

  for (final Size size in <Size>[const Size(360, 640), const Size(640, 360)]) {
    testWidgets('тап по каждому зданию на карте ведёт в его экран · $size',
        (WidgetTester tester) async {
      await pumpCity(tester, size: size);
      // Спрайт прочитан: зона касания — размер картинки, а не коробка-заглушка.
      expect(
          tester.getSize(
              find.byKey(const ValueKey<String>('city:building:park'))),
          const Size(106, 62));
      for (final CityBuilding b in cityBuildings) {
        await pumpCity(tester, size: size);
        final Rect r = tester
            .getRect(find.byKey(ValueKey<String>('city:building:${b.id}')));
        // Тело здания, а не угол коробки: там силуэт непрозрачен.
        await tester.tapAt(Offset(r.center.dx, r.top + r.height * 0.6));
        await tester.pumpAndSettle();
        expect(pushed.map((RouteSettings s) => s.name), <String>[b.route],
            reason: b.id);
        if (b.id != 'home') expect(pushed.single.arguments, b.id);
      }
    });

    testWidgets('каждая кнопка запасного списка ведёт в экран здания · $size',
        (WidgetTester tester) async {
      for (final CityBuilding b in cityBuildings) {
        await pumpCity(tester, size: size);
        final Finder btn = find.byKey(ValueKey<String>('city:button:${b.id}'));
        await tester.ensureVisible(btn);
        await tester.pumpAndSettle();
        expect(tester.getSize(btn).height, greaterThanOrEqualTo(48));
        await tester.tap(btn);
        await tester.pumpAndSettle();
        expect(pushed.map((RouteSettings s) => s.name), <String>[b.route],
            reason: b.id);
      }
    });
  }

  testWidgets('«!» только над зданием с событием и ведёт в событие',
      (WidgetTester tester) async {
    await pumpCity(tester);
    expect(find.byWidgetPredicate(_eventKey), findsNothing);

    await pumpCity(tester, eventBuildingId: 'pet-shop');
    expect(find.byWidgetPredicate(_eventKey), findsNWidgets(2));
    expect(find.byKey(const ValueKey<String>('city:event:pet-shop')),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('city:button-event:pet-shop')),
        findsOneWidget);

    final Rect marker = tester
        .getRect(find.byKey(const ValueKey<String>('city:event:pet-shop')));
    final Rect shop = tester
        .getRect(find.byKey(const ValueKey<String>('city:building:pet-shop')));
    expect(marker.size, const Size(48, 48));
    expect(marker.center.dx, closeTo(shop.center.dx, 1));
    expect(marker.bottom, lessThanOrEqualTo(shop.top + 8));

    await tester.tap(find.byKey(const ValueKey<String>('city:event:pet-shop')));
    await tester.pumpAndSettle();
    expect(pushed.single.name, WorldRoutes.event);
    expect(pushed.single.arguments, 'pet-shop');
  });

  testWidgets('360 × 640, шрифт 1,3: без переполнений, цели ≥ 48 dp',
      (WidgetTester tester) async {
    final SemanticsHandle sem = tester.ensureSemantics();
    await pumpCity(tester, eventBuildingId: 'park', textScale: 1.3);
    expect(tester.takeException(), isNull);
    final Rect map =
        tester.getRect(find.byKey(const ValueKey<String>('city:map')));
    expect(map.left, greaterThanOrEqualTo(0));
    expect(map.right, lessThanOrEqualTo(360));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    sem.dispose();
  });

  // Ловит: в альбомной карта снова уезжает под прокрутку (масштаб по
  // ширине, а не по высоте) или список мест оказывается под картой.
  for (final double scale in <double>[1, 1.3]) {
    testWidgets('640 × 360, шрифт $scale: карта во всю высоту, список справа',
        (WidgetTester tester) async {
      await pumpCity(tester,
          eventBuildingId: 'park',
          textScale: scale,
          size: const Size(640, 360));
      expect(tester.takeException(), isNull);
      final Rect map =
          tester.getRect(find.byKey(const ValueKey<String>('city:map')));
      expect(map.top, greaterThanOrEqualTo(0));
      expect(map.bottom, lessThanOrEqualTo(360));
      expect(map.left, greaterThanOrEqualTo(0));
      // Целый масштаб: карта 258 × 266 при 1×.
      expect(map.width % 258, 0);
      final Rect list =
          tester.getRect(find.byKey(const ValueKey<String>('city:list')));
      expect(list.left, greaterThanOrEqualTo(map.right));
      expect(list.right, lessThanOrEqualTo(640));
      final Rect back =
          tester.getRect(find.byKey(const ValueKey<String>('city:back')));
      expect(back.topLeft, const Offset(0, 0));
      expect(find.byKey(const ValueKey<String>('city:help')), findsOneWidget);
    });
  }
}

bool _eventKey(Widget w) {
  final Key? k = w.key;
  return k is ValueKey<String> &&
      (k.value.startsWith('city:event:') ||
          k.value.startsWith('city:button-event:'));
}
