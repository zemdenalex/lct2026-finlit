import 'package:finlit/core/world_theme.dart';
import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/features/world/shop/shop_kit.dart';
import 'package:finlit/features/world/shop/world_shop_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/test_fonts.dart';
import '../../support/world_harness.dart';

// Ловит (портретный смоук кода, 29.09): на карточках магазина 360 dp при
// шрифте 1,3 названия блюд рвались посреди слова — «Котлета с карто|шкой»,
// «Сырник|и с ягодами». Каждое слово названия — на одной строке, не больше
// двух строк, шрифт не меньше 16. Экран — в WorldTheme, как в приложении:
// шрифт названий там шире, чем в теме по умолчанию.
void main() {
  setUpAll(loadAppFonts);

  // Ловит: подбор размера не уменьшает шрифт, когда слово не влезает в
  // ширину (тогда Text рвёт слово посреди), или опускается ниже 16 sp.
  testWidgets('fitWordsFontSize: слово не влезает — мельче, но не ниже 16',
      (WidgetTester tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: Builder(builder: (BuildContext c) {
              ctx = c;
              return const SizedBox();
            }))));
    double wordWidth(double size) {
      final TextPainter tp = TextPainter(
        text: TextSpan(
            text: 'картошкой',
            style: DefaultTextStyle.of(ctx)
                .style
                .merge(kitTitle)
                .copyWith(fontSize: size)),
        textDirection: TextDirection.ltr,
        textScaler: const TextScaler.linear(1.3),
      )..layout();
      return tp.width;
    }

    const String t = 'Котлета с картошкой';
    expect(fitWordsFontSize(ctx, t, kitTitle, wordWidth(20) + 1), 20);
    expect(fitWordsFontSize(ctx, t, kitTitle, wordWidth(18) + 1), 18);
    expect(fitWordsFontSize(ctx, t, kitTitle, wordWidth(16) + 1), 16);
    expect(fitWordsFontSize(ctx, t, kitTitle, 10), 16);
  });

  for (final (String name, Size size) in <(String, Size)>[
    ('портрет 360×640', portrait),
    ('альбомная 640×360', landscape),
  ]) {
    testWidgets('названия блюд не рвутся посреди слова: $name, ×1,3',
        (WidgetTester tester) async {
      final World w = worldKinds.last.make(); // мир из content/
      ok(w.startWeek());
      ok(w.plan(needs: w.snapshot.unallocated, wants: 0, goal: 0));
      await tester.runAsync(() async {
        await pumpWorldScreen(
            tester, const WorldTheme(child: WorldShopScreen()),
            world: w, textScale: 1.3, size: size);
        for (int i = 0; i < 10; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 30));
          await tester.pump();
        }
      });
      final List<WorldCatalogItem> food = <WorldCatalogItem>[
        for (final WorldCatalogItem i in w.catalog)
          if (i.category == WorldCatalogCategory.food) i,
      ];
      expect(food, hasLength(greaterThan(5)));
      for (final WorldCatalogItem f in food) {
        final Finder t = find.byKey(ValueKey<String>('title:${f.id}'));
        await tester.ensureVisible(t);
        await tester.pump();
        final RenderParagraph p = tester.renderObject<RenderParagraph>(
            find.descendant(of: t, matching: find.byType(RichText)));
        expect(p.text.style?.fontSize ?? 20, greaterThanOrEqualTo(16),
            reason: f.id);
        int start = 0;
        for (final String word in f.title.split(' ')) {
          final List<TextBox> boxes = p.getBoxesForSelection(TextSelection(
              baseOffset: start, extentOffset: start + word.length));
          expect(<double>{for (final TextBox b in boxes) b.top}, hasLength(1),
              reason: '${f.id}: «$word» разорвано');
          start += word.length + 1;
        }
      }
      expect(tester.takeException(), isNull);
    });
  }
}
