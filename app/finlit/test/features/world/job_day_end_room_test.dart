import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/world_game.dart';
import 'package:finlit/features/world/home/room_screen.dart';
import 'package:finlit/features/world/jobs/job_play_screen.dart';
import 'package:finlit/features/world/world_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/world_harness.dart';

/// Новый день начинается в комнате (Настя 20.10). Защищает: смена закончила
/// день — главная кнопка итога говорит «Утро — домой» и ведёт в комнату, а
/// не к доске работ. Уронит: кнопка снова «К доске работ» и ведёт к доске
/// после конца дня. Обычная смена (день не кончился) — как раньше.
WorldGame _living() {
  final WorldGame w = contentDayWorld();
  ok(w.startWeek());
  ok(w.plan(needs: 300, wants: 300, goal: 0));
  if (w.pendingEvent case final PendingEvent e) {
    ok(w.resolveEvent(
        e.choices.firstWhere((PendingEventChoice c) => c.available).id));
  }
  return w;
}

Future<void> _shift(WidgetTester tester, WorldGame w) async {
  ok(w.demoUnlockAllJobs());
  await pumpWorldScreen(
      tester, const JobPlayScreen(args: JobPlayArgs('dog_walker')),
      world: w, size: const Size(360, 800), games: contentJobGamesDogStub);
  await tester.pumpAndSettle();
  final Finder start = find.byKey(const ValueKey<String>('job:start'));
  final Finder pick = start.evaluate().isNotEmpty
      ? start
      : find.byKey(ValueKey<String>(
          'job:choice:${w.offer('dog_walker')!.choice!.options.last.id}'));
  await tester.ensureVisible(pick);
  await tester.pumpAndSettle();
  await tester.tap(pick);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey<String>('game:placeholder:do')));
  await tester.pumpAndSettle();
  // Урок после смены обязателен — ответить, тогда кнопки ведут дальше.
  if (w.pendingLesson case final LessonOffer l) {
    final Finder c =
        find.byKey(ValueKey<String>('lesson:${l.choices.first.id}'));
    await tester.ensureVisible(c);
    await tester.pumpAndSettle();
    await tester.tap(c);
    await tester.pumpAndSettle();
  }
}

void main() {
  final Finder toBoard = find.byKey(const ValueKey<String>('job:toBoard'));

  testWidgets('смена закончила день: «Утро — домой» ведёт в комнату',
      (WidgetTester tester) async {
    final WorldGame w = _living();
    final double cost = w.offer('dog_walker')!.energyCost;
    while (w.snapshot.energy - cost >= w.cheapestActionEnergy &&
        w.snapshot.energy - 4 >= cost) {
      ok(w.leisure('park'));
    }
    final int day = w.snapshot.dayInWeek;
    await _shift(tester, w);
    expect(w.snapshot.dayInWeek, day + 1, reason: 'смена закончила день');
    expect(find.descendant(of: toBoard, matching: find.text('Утро — домой')),
        findsOneWidget);
    await tester.ensureVisible(toBoard);
    await tester.pumpAndSettle();
    await tester.tap(toBoard);
    await tester.pumpAndSettle();
    expect(find.byType(RoomScreen), findsOneWidget);
    expect(find.byType(JobPlayScreen), findsNothing);
  });

  testWidgets('день не кончился: кнопка «К доске работ», как раньше',
      (WidgetTester tester) async {
    final WorldGame w = _living();
    final int day = w.snapshot.dayInWeek;
    await _shift(tester, w);
    expect(w.snapshot.dayInWeek, day, reason: 'день ещё идёт');
    expect(find.descendant(of: toBoard, matching: find.text('К доске работ')),
        findsOneWidget);
  });
}
