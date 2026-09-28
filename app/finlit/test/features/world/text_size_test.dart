import 'package:finlit/domain/world/contract.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';
import '../../support/world_screens.dart';

/// Кегль, который видит ребёнок: размер шрифта × масштаб шрифта системы ×
/// сжатие `FittedBox` и прочих трансформаций над абзацем.
double _shownSize(RenderParagraph p) {
  double smallest = double.infinity;
  void visit(InlineSpan span, double inherited) {
    final double size = span.style?.fontSize ?? inherited;
    if (span is TextSpan) {
      if ((span.text ?? '').contains(_readable)) {
        smallest = size < smallest ? size : smallest;
      }
      for (final InlineSpan c in span.children ?? const <InlineSpan>[]) {
        visit(c, size);
      }
    }
  }

  visit(p.text, 14);
  if (smallest == double.infinity) return smallest;
  final double squeeze = p.getTransformTo(null).getMaxScaleOnAxis();
  return p.textScaler.scale(smallest) * squeeze;
}

/// Буква или цифра: абзац из одних эмодзи или знаков — значок, а не текст.
final RegExp _readable = RegExp(r'[0-9A-Za-zА-Яа-яЁё]');

/// ТЗ 3.6.4 и `docs/design-system.md` §3: читаемый текст ≥ 16 sp, 14 —
/// только подпись, которая дублирует иконку или число. Ниже 14 на экранах
/// нового мира не бывает ничего.
///
/// Ловит и то, чего не видно поиском по `fontSize`: подпись, которую
/// `FittedBox` ужал на узком экране, и стиль темы по умолчанию Material
/// (`labelSmall` — 11, `titleSmall` — 14), взятый без своего размера.
const double _floor = 14;

void main() {
  setUp(rootBundle.clear);

  forEachWorld((WorldKind kind) {
    for (final MapEntry<String, Size> o in bothOrientations.entries) {
      for (final MapEntry<String, (Widget, World Function())> s
          in worldScreens(kind).entries) {
        testWidgets('${s.key} · ${o.key}: текст не мельче $_floor sp',
            (WidgetTester tester) async {
          await pumpListedScreen(tester, s.key, s.value, size: o.value);
          expect(tester.takeException(), isNull);
          final List<String> small = <String>[];
          for (final Element e in find.byType(RichText).evaluate()) {
            final RenderParagraph p = e.renderObject! as RenderParagraph;
            if (!p.attached || !p.hasSize) continue;
            final double shown = _shownSize(p);
            if (shown < _floor - 0.05) {
              small.add('«${p.text.toPlainText()}» — '
                  '${shown.toStringAsFixed(1)} sp');
            }
          }
          expect(small, isEmpty, reason: 'мелкий текст: $small');
        });
      }
    }
  });
}
