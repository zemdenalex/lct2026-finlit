import 'package:finlit/features/world/home/day_energy_looks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Смена дня видна в HUD (Настя 20.10): дата сменилась с прошлого показа —
/// 2 с золотая рамка у чипа даты, потом её нет. Тот же день — рамки нет.
/// Уронит: чип перестал замечать новый день (рамки нет) или рамка не гаснет.
void main() {
  Widget chip(DayView v) => MaterialApp(
      home: Scaffold(body: Center(child: DayTimeChip(v))));
  final Finder pulse = find.byKey(const ValueKey<String>('hud:date-pulse'));

  testWidgets('новый день — рамка 2 с; тот же день — нет',
      (WidgetTester tester) async {
    DayTimeChip.lastShown = null;
    await tester.pumpWidget(chip(const DayView(day: 1, days: 7)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(pulse, findsNothing, reason: 'первый показ — не смена дня');

    // Новый экран (комната утром) с другой датой.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(chip(const DayView(day: 2, days: 7)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(pulse, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2100));
    expect(pulse, findsNothing);

    await tester.pumpWidget(chip(const DayView(day: 2, days: 7)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(pulse, findsNothing);
  });
}
