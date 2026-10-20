import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/world_game.dart';
import 'package:finlit/features/world/home/game_calendar.dart';
import 'package:finlit/features/world/leisure/leisure_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';

/// Саша 20.10: «в парке нажал "сходить", показатели изменились, нажал ещё
/// раз, не понял, что произошло; оказалось, уже два дня прошло». Защищает:
/// после отдыха сразу плашка с силами и настроением, а если отдых закончил
/// день — «Прошёл день: Вт, 6 окт → Ср, 7 окт»; повторное касание
/// в ту же секунду не
/// засчитывается. Уронит: плашки нет; двойное касание снова тратит два
/// отдыха (и второй день).
WorldGame _tired() {
  final WorldGame w = contentDayWorld();
  ok(w.startWeek());
  ok(w.plan(needs: 300, wants: 300, goal: 0));
  if (w.pendingEvent case final PendingEvent e) {
    ok(w.resolveEvent(
        e.choices.firstWhere((PendingEventChoice c) => c.available).id));
  }
  ok(w.completeJob('consultant', score: 0));
  if (w.pendingLesson case final LessonOffer l) {
    ok(w.resolveLesson(l.choices.first.id));
  }
  while (w.snapshot.energy - 4 >= w.cheapestActionEnergy) {
    ok(w.leisure('park'));
  }
  return w;
}

void main() {
  testWidgets('парк: плашка «Прошёл день», второе касание не тратит день',
      (WidgetTester tester) async {
    final WorldGame w = _tired();
    final int day = w.snapshot.dayInWeek;
    final int week = w.snapshot.weekNo;
    await pumpWorldScreen(tester, const LeisureScreen(place: 'park'),
        world: w, size: const Size(360, 800));
    await tester.pumpAndSettle();
    final Finder go = find.byKey(const ValueKey<String>('leisure:go:park'));
    await tester.ensureVisible(go);
    await tester.pumpAndSettle();
    await tester.tap(go);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(w.snapshot.dayInWeek, day + 1);
    final Finder toast = find.byKey(const ValueKey<String>('leisure:toast'));
    expect(toast, findsOneWidget);
    final String text = tester
        .widget<Text>(find.descendant(of: toast, matching: find.byType(Text)))
        .data!;
    expect(text, contains('⚡ −'));
    expect(text, contains('😊 '));
    expect(
        text,
        contains('Прошёл день: ${GameCalendar.short(week: week, day: day)} → '
            '${GameCalendar.short(week: week, day: day + 1)}.'));
    expect(text, isNot(contains('недел')));

    final double energy = w.snapshot.energy;
    final int journal = w.journal.length;
    await tester.ensureVisible(go);
    await tester.tap(go, warnIfMissed: false);
    await tester.pump();
    expect(w.snapshot.dayInWeek, day + 1, reason: 'второй день не прошёл');
    expect(w.snapshot.energy, energy);
    expect(w.journal.length, journal);
    await tester.pumpAndSettle(const Duration(seconds: 4));
  });

  test('текст плашки без смены дня — только силы и настроение', () {
    final String t = leisureToast(
        title: 'Парк',
        energy: -2,
        happiness: 5,
        dateBefore: 'Ср, 7 окт',
        dateAfter: 'Ср, 7 окт');
    expect(t, 'Парк: ⚡ −2 · 😊 +5.');
  });
}

