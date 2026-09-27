/// Автопилот демо-режима нового мира (S16, `docs/game/demo-mode.md`).
///
/// 🔴 Только публичный [World]: те же действия, что делает ребёнок на
/// экранах, — план, смена, взнос, покупка цели, «Спать», счета. Формул очков
/// и стадий здесь нет, баланс напрямую не меняется. Когда домен (A8) даст
/// свой автопилот, этот файл заменяется им — экран S16 читает только
/// [AutopilotWeek] / [AutopilotReport].
///
/// Чистый Dart: без Flutter.
library;

import 'dart:math' as math;

import '../../../domain/world/contract.dart';

/// Одна проигранная неделя: что сделано и чем кончилось.
class AutopilotWeek {
  const AutopilotWeek({
    required this.weekNo,
    required this.lines,
    required this.stage,
    required this.growthPoints,
    required this.pointsGained,
    required this.minAvailable,
    required this.minGoal,
  });

  final int weekNo;

  /// Что произошло, по шагам — `reason` каждого удачного действия.
  final List<String> lines;

  final WorldStage stage;
  final int growthPoints;
  final int pointsGained;

  /// Самые низкие «доступно» и «накоплено» за неделю (после каждого шага).
  final int minAvailable;
  final int minGoal;
}

/// Итог прогона.
class AutopilotReport {
  const AutopilotReport({
    required this.weeks,
    required this.stage,
    required this.growthPoints,
    required this.balanceNeverNegative,
    this.stoppedBecause,
  });

  final List<AutopilotWeek> weeks;
  final WorldStage stage;
  final int growthPoints;

  /// Ни один конверт, кошелёк и копилка ни на одном шаге не ушли в минус.
  final bool balanceNeverNegative;

  /// Почему прогон остановился раньше — отказ мира, которого автопилот не
  /// ждал. null — все недели сыграны.
  final String? stoppedBecause;
}

/// Проигрывает недели через [World].
///
/// Неделя автопилота: (счета прошлой недели) → [World.startWeek] → простая
/// еда → план «на счета сколько нужно, остальное в ЦЕЛЬ» → самая дешёвая по
/// ⚡ открытая смена (ещё смены — пока не хватает на счета) с оценкой 0 →
/// лишнее сверх счёта в ЦЕЛЬ → покупка активной цели, если накоплено →
/// «Спать» → [World.payBills]. Неделя остаётся в [WeekPhase.review] со
/// закрытыми счетами: следующий прогон начнётся с [World.startWeek].
class WorldAutopilot {
  const WorldAutopilot({
    this.goalOrder = defaultGoalOrder,
    this.foodId = 'food_simple',
    this.minShifts = 1,
    this.maxShifts = 5,
  });

  /// Цели по порядку: берётся первая, которую [World.chooseGoal] примет.
  static const List<String> defaultGoalOrder = <String>[
    'pet_fish',
    'pet_hamster',
    'pet_turtle',
    'transport_bike',
    'pet_kitten',
    'pet_dog',
    'home_flat',
    'home_house',
  ];

  final List<String> goalOrder;
  final String foodId;

  /// Смен в неделю минимум (демо-режим: одна самая дешёвая).
  final int minShifts;

  /// Потолок смен в неделю — пока денег на счета не хватает.
  final int maxShifts;

  /// Сыграть [weeks] недель.
  AutopilotReport run(World w, int weeks) =>
      _play(w, (int played) => played >= weeks);

  /// Играть, пока Финни не дойдёт до [stage], но не дольше [maxWeeks].
  AutopilotReport playToStage(World w, WorldStage stage, {int maxWeeks = 20}) {
    return _play(
        w,
        (int played) =>
            played >= maxWeeks || w.snapshot.stage.index >= stage.index);
  }

  AutopilotReport _play(World w, bool Function(int played) done) {
    final List<AutopilotWeek> out = <AutopilotWeek>[];
    bool nonNegative = true;
    String? stopped;
    while (!done(out.length)) {
      final _Week wk = _Week(w);
      stopped = _playWeek(w, wk);
      nonNegative = nonNegative && wk.nonNegative;
      out.add(wk.result());
      if (stopped != null) break;
    }
    return _report(w, out, nonNegative, stopped);
  }

  AutopilotReport _report(World w, List<AutopilotWeek> weeks, bool nonNegative,
          String? stopped) =>
      AutopilotReport(
        weeks: weeks,
        stage: w.snapshot.stage,
        growthPoints: w.snapshot.growthPoints,
        balanceNeverNegative: nonNegative,
        stoppedBecause: stopped,
      );

  /// Одна неделя. Возвращает причину остановки или null.
  String? _playWeek(World w, _Week wk) {
    // Закончить то, что осталось от прошлой недели.
    if (w.phase == WeekPhase.living) {
      if (!wk.step(w.sleep())) return wk.refusal;
    }
    if (w.phase == WeekPhase.review) {
      // Повторный вызов на закрытых счетах — отказ без изменений, не ошибка.
      wk.step(w.payBills(), quiet: true);
    }
    if (w.snapshot.activeGoalId == null) _chooseGoal(w, wk);

    if (w.phase == WeekPhase.onboarding || w.phase == WeekPhase.review) {
      if (!wk.step(w.startWeek())) return wk.refusal;
    }
    wk.weekNo = w.snapshot.weekNo;
    wk.step(w.chooseFood(foodId), quiet: true);

    if (w.phase == WeekPhase.planning) {
      final ResourceSnapshot s = w.snapshot;
      final int bill = math.max(0, s.weeklyBill - s.need - s.free - s.want);
      final int needs = math.min(s.unallocated, bill);
      if (!wk
          .step(w.plan(needs: needs, wants: 0, goal: s.unallocated - needs))) {
        return wk.refusal;
      }
    }

    // Смены: минимум [minShifts], дальше — пока не хватает на счета.
    int shifts = 0;
    while (w.phase == WeekPhase.living && shifts < maxShifts) {
      final ResourceSnapshot s = w.snapshot;
      final int money = s.need + s.want + s.free;
      if (shifts >= minShifts && money >= s.weeklyBill) break;
      final JobOffer? job = _cheapestJob(w);
      if (job == null) break;
      if (!wk.step(w.completeJob(job.jobId, variant: job.variant, score: 0))) {
        break;
      }
      shifts++;
    }

    // Лишнее сверх счёта недели — в ЦЕЛЬ.
    final ResourceSnapshot s = w.snapshot;
    final int spare = math.min(s.free, s.need + s.want + s.free - s.weeklyBill);
    if (spare > 0) wk.step(w.depositToGoal(spare));

    // Накоплено на цель — покупаем (отказ ничего не меняет).
    final String? goal = w.snapshot.activeGoalId;
    if (goal != null && w.phase == WeekPhase.living) {
      if (wk.step(w.buy(goal), quiet: true)) _chooseGoal(w, wk);
    }

    if (w.phase == WeekPhase.living) {
      if (!wk.step(w.sleep())) return wk.refusal;
    }
    if (w.phase == WeekPhase.review) {
      if (!wk.step(w.payBills())) return wk.refusal;
    }
    return null;
  }

  void _chooseGoal(World w, _Week wk) {
    for (final String id in goalOrder) {
      if (wk.step(w.chooseGoal(id), quiet: true)) return;
    }
  }

  /// Открытая смена с наименьшей ценой в ⚡, на которую хватает сил.
  JobOffer? _cheapestJob(World w) {
    final double energy = w.snapshot.energy;
    JobOffer? best;
    for (final JobOffer o in w.jobBoard) {
      if (o.locked || o.shiftsLeft <= 0 || o.energyCost > energy + 1e-9) {
        continue;
      }
      if (best == null ||
          o.energyCost < best.energyCost ||
          (o.energyCost == best.energyCost && o.pay > best.pay)) {
        best = o;
      }
    }
    return best;
  }
}

/// Накопитель одной недели.
class _Week {
  _Week(World w)
      : _w = w,
        _pointsBefore = w.snapshot.growthPoints,
        weekNo = w.snapshot.weekNo {
    _check();
  }

  final World _w;
  final int _pointsBefore;
  int weekNo;
  final List<String> lines = <String>[];
  int minAvailable = 1 << 30;
  int minGoal = 1 << 30;
  bool nonNegative = true;
  String? refusal;

  void _check() {
    final ResourceSnapshot s = _w.snapshot;
    minAvailable = math.min(minAvailable, s.available);
    minGoal = math.min(minGoal, s.goal);
    if (s.need < 0 ||
        s.want < 0 ||
        s.free < 0 ||
        s.goal < 0 ||
        s.unallocated < 0) {
      nonNegative = false;
    }
  }

  /// Записать итог действия. [quiet] — отказ ожидаем и в лог не идёт.
  bool step(WorldResult r, {bool quiet = false}) {
    _check();
    if (r.ok) {
      lines.add(r.reason);
    } else if (!quiet) {
      refusal = r.reason;
      lines.add('Не вышло: ${r.reason}');
    }
    return r.ok;
  }

  AutopilotWeek result() {
    final ResourceSnapshot s = _w.snapshot;
    return AutopilotWeek(
      weekNo: weekNo,
      lines: List<String>.unmodifiable(lines),
      stage: s.stage,
      growthPoints: s.growthPoints,
      pointsGained: s.growthPoints - _pointsBefore,
      minAvailable: minAvailable,
      minGoal: minGoal,
    );
  }
}
