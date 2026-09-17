import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:finlit/core/finni_art.dart';
import 'package:finlit/domain/models/pet.dart';
import 'package:finlit/domain/models/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_fonts.dart';

/// Лист превью питомца для визуальной проверки. Не тест поведения:
/// он существует, чтобы на рисунок можно было ПОСМОТРЕТЬ, а не рассуждать
/// о нём по коду.
void main() {
  testWidgets('лист превью Финни', (WidgetTester tester) async {
    await loadAppFonts();
    const List<PetMeters> moods = <PetMeters>[
      PetMeters(fullness: 2, cleanliness: 3, mood: 2),
      PetMeters(fullness: 6, cleanliness: 6, mood: 5),
      PetMeters(fullness: 10, cleanliness: 9, mood: 9),
    ];

    final Widget sheet = ColoredBox(
      color: const Color(0xFFF5F7FC),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final PetSpecies sp in PetSpecies.values)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final PetStage st in PetStage.values)
                    for (final PetMeters m in moods)
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          FinniView(
                            species: sp,
                            palette: PetPalette
                                .values[sp.index % PetPalette.values.length],
                            stage: st,
                            meters: m,
                            accessories: st == PetStage.planner
                                ? const <String>{'hat'}
                                : const <String>{},
                            size: 118,
                          ),
                          Text('${st.name} · ${m.mood}',
                              style: const TextStyle(
                                  fontSize: 11, color: Color(0xFF5A6486))),
                        ],
                      ),
                ],
              ),
          ],
        ),
      ),
    );

    tester.view.physicalSize = const Size(3300, 1300);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(key: const ValueKey<String>('sheet'), child: sheet),
      ),
    ));
    await tester.pumpAndSettle();

    final RenderRepaintBoundary boundary =
        tester.renderObject(find.byKey(const ValueKey<String>('sheet')));
    final ByteData? png = await (await boundary.toImage(pixelRatio: 2.0))
        .toByteData(format: ui.ImageByteFormat.png);
    final File out = File('build/finni-sheet.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
    // ignore: avoid_print
    print('лист: ${out.absolute.path}');
  });
}
