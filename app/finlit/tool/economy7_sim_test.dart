// Экономика 7 дней на настоящем движке: стратегии игрока и их числа.
//
// Запуск (из app/finlit): flutter test tool/economy7_sim_test.dart
//   SIM_SEEDS=200  зёрен на стратегию (по умолчанию 10 — быстро)
//   SIM_WEEKS=10   недель
//   SIM_OUT=путь.json — сводка в файл
// Зерно задаёт случайность игрока (оценка смены, выбор работы); случайность
// мира (события, везение) детерминирована журналом.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:finlit/data/world_config_from_content.dart';
import 'package:finlit/data/world_content.dart';
import 'package:finlit/domain/world/contract.dart';
import 'package:finlit/domain/world/world_autopilot.dart';
import 'package:finlit/domain/world/world_config.dart';
import 'package:finlit/domain/world/world_entry.dart';
import 'package:finlit/domain/world/world_game.dart';
import 'package:flutter_test/flutter_test.dart';

String _read(String f) =>
    File('${WorldContentLoader.base}/$f').readAsStringSync();
int _envInt(String k, int d) => int.parse(Platform.environment[k] ?? '$d');

/// SIM_PROFILE=soft|mid|strict — профиль баланса поверх файла.
String _economy() {
  final String? p = Platform.environment['SIM_PROFILE'];
  if (p == null) return _read('economy.json');
  final Map<String, Object?> e =
      jsonDecode(_read('economy.json')) as Map<String, Object?>;
  e['balance_profile'] = p;
  return jsonEncode(e);
}

WorldConfig _config() => worldConfigFromContent(WorldContent.parse(
      economy: _economy(),
      jobs: _read('jobs.json'),
      events: _read('events.json'),
    ));

/// Что стратегия делает в течение одного дня (до «Спать»).
typedef DayPlan = void Function(WorldGame w, math.Random rng);

JobOffer? _job(WorldGame w, math.Random rng) {
  final List<JobOffer> ok = w.jobBoard
      .where((JobOffer o) =>
          w.canDo(WorldAction.job, id: o.jobId, variant: o.variant) == null)
      .toList();
  if (ok.isEmpty) return null;
  // Самая выгодная по монетам за ⚡, при равенстве — случайная.
  ok.sort((JobOffer a, JobOffer b) =>
      (b.pay / b.energyCost).compareTo(a.pay / a.energyCost));
  final List<JobOffer> top = ok
      .where((JobOffer o) =>
          (o.pay / o.energyCost) >= ok.first.pay / ok.first.energyCost - 1e-9)
      .toList();
  return top[rng.nextInt(top.length)];
}

void _shift(WorldGame w, JobOffer o, math.Random rng) {
  // Ребёнок играет то хорошо, то средне: оценка 0,5–1.
  w.completeJob(o.jobId, variant: o.variant, score: 0.5 + rng.nextDouble() / 2);
  if (w.pendingLesson case final LessonOffer l) {
    // Урок — случайный доступный вариант (первый часто тратит 150 — при
    // оплате смены ~140 это смещало бы итог).
    final List<LessonChoiceView> av =
        l.choices.where((LessonChoiceView c) => c.available).toList();
    w.resolveLesson((av.isEmpty
            ? l.choices
            : av)[rng.nextInt(av.isEmpty ? l.choices.length : av.length)]
        .id);
  }
}

void _eat(WorldGame w) {
  final String? f = w.snapshot.foodId;
  if (f != null && w.canDo(WorldAction.eat, id: f) == null) w.eat(f);
}

/// Выбор в событии — случайный среди доступных (ребёнок, а не оптимизатор:
/// жадный выбор «больше монет» делал события главным доходом, ≈ 310 в неделю).
math.Random _eventRng = math.Random(0);

void _events(WorldGame w) {
  for (int i = 0; i < 3 && w.pendingEvent != null; i++) {
    final PendingEvent e = w.pendingEvent!;
    final List<PendingEventChoice> av =
        e.choices.where((PendingEventChoice c) => c.available).toList();
    if (av.isEmpty) return;
    w.resolveEvent(av[_eventRng.nextInt(av.length)].id);
  }
}

final Map<String, DayPlan> strategies = <String, DayPlan>{
  // Тратит всё: еда, смены, пока хватает ⚡.
  'spender': (WorldGame w, math.Random rng) {
    _eat(w);
    for (int i = 0; i < 6; i++) {
      final JobOffer? o = _job(w, rng);
      if (o == null) break;
      _shift(w, o, rng);
      _events(w);
      if (w.phase != WeekPhase.living) return;
    }
  },
  // Копит энергию: не работает, пока ⚡ < 18, потом — сколько выйдет.
  'hoarder': (WorldGame w, math.Random rng) {
    _eat(w);
    if (w.snapshot.energy + 1e-9 < 18) return;
    for (int i = 0; i < 6; i++) {
      final JobOffer? o = _job(w, rng);
      if (o == null) break;
      _shift(w, o, rng);
      _events(w);
      if (w.phase != WeekPhase.living) return;
    }
  },
  // Ленивый: только обязательное и «Спать».
  'lazy': (WorldGame w, math.Random rng) {},
};

class Stats {
  final Map<int, int> shiftsPerDay = <int, int>{};
  int days = 0;
  int hungryMornings = 0;
  int weeks = 0;
  int familyWeeks = 0;
  int minHappy = 100;
  int maxHappy = 0;
  double swingSum = 0;
  int swingN = 0;
  int finalSavings = 0;
  int finalStage = 0;
  int runs = 0;
  final List<int> week1Earned = <int>[];
  final List<int> bills = <int>[];
  double bedEnergySum = 0;
  int bedN = 0;
  // По прогону: день, когда «можно купить» рыбку (400) и собаку (3200) —
  // копилка + кошелёк дошли до цены или питомец уже куплен.
  int runDay = 0;
  int? reachFish;
  int? reachDog;
  final List<int?> daysFish = <int?>[];
  final List<int?> daysDog = <int?>[];
  int shiftIncome = 0;
  int eventMoney = 0;
  int familyMoney = 0;

  static Object? _median(List<int?> xs) {
    final List<int> got = xs.whereType<int>().toList()..sort();
    return <String, Object?>{
      'reached_share': got.length / xs.length,
      'median_days': got.isEmpty ? null : got[got.length ~/ 2],
    };
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'runs': runs,
        'days': days,
        'shifts_per_day': <String, double>{
          for (final int k in (shiftsPerDay.keys.toList()..sort()))
            '$k': shiftsPerDay[k]! / days,
        },
        'avg_shifts_per_day': shiftsPerDay.entries
                .fold(0, (int a, MapEntry<int, int> e) => a + e.key * e.value) /
            days,
        'hungry_morning_share': hungryMornings / days,
        'family_help_week_share': familyWeeks / weeks,
        'happiness_min': minHappy,
        'happiness_max': maxHappy,
        'happiness_daily_swing_avg': swingN == 0 ? 0 : swingSum / swingN,
        'bed_energy_avg': bedN == 0 ? 0 : bedEnergySum / bedN,
        'avg_final_savings': finalSavings / runs,
        'avg_final_stage': finalStage / runs,
        'week1_earned_avg': week1Earned.isEmpty
            ? 0
            : week1Earned.reduce((int a, int b) => a + b) / week1Earned.length,
        'shift_income_per_week': weeks == 0 ? 0 : shiftIncome / weeks,
        'event_money_per_week': weeks == 0 ? 0 : eventMoney / weeks,
        'family_money_per_week': weeks == 0 ? 0 : familyMoney / weeks,
        'days_to_fish_400': _median(daysFish),
        'days_to_dog_3200': _median(daysDog),
        'bill_avg': bills.isEmpty
            ? 0
            : bills.reduce((int a, int b) => a + b) / bills.length,
      };
}

void _morningStats(WorldGame w, Stats st, int prevHappy) {
  final ResourceSnapshot s = w.snapshot;
  st.runDay++;
  final int worth = s.goal + s.free + s.want;
  if (st.reachFish == null && (worth >= 400 || s.owned.contains('pet_fish'))) {
    st.reachFish = st.runDay;
  }
  if (st.reachDog == null && (worth >= 3200 || s.owned.contains('pet_dog'))) {
    st.reachDog = st.runDay;
  }
  if (s.hungry) st.hungryMornings++;
  st.minHappy = math.min(st.minHappy, s.happiness);
  st.maxHappy = math.max(st.maxHappy, s.happiness);
  st.swingSum += (s.happiness - prevHappy).abs();
  st.swingN++;
}

void runStrategy(WorldConfig cfg, String name, int seed, int weeks, Stats st) {
  final math.Random rng = math.Random(seed);
  _eventRng = math.Random(seed * 31 + 7);
  final WorldGame w = WorldGame(config: cfg);
  st.runs++;
  st.runDay = 0;
  st.reachFish = null;
  st.reachDog = null;
  if (name == 'correct') {
    final WorldAutopilot ap = WorldAutopilot(w);
    int lastKey = -1;
    int prevHappy = w.snapshot.happiness;
    int guard = 0;
    while (w.weekHistory.length < weeks && guard++ < 4000) {
      final ResourceSnapshot s = w.snapshot;
      final int key = s.weekNo * 10 + s.dayInWeek;
      if (w.phase == WeekPhase.living && key != lastKey) {
        _morningStats(w, st, prevHappy);
        prevHappy = s.happiness;
        lastKey = key;
      }
      if (w.pendingLesson case final LessonOffer l) {
        final List<LessonChoiceView> av =
            l.choices.where((LessonChoiceView c) => c.available).toList();
        w.resolveLesson((av.isEmpty
                ? l.choices
                : av)[rng.nextInt(av.isEmpty ? l.choices.length : av.length)]
            .id);
        continue;
      }
      if (w.phase == WeekPhase.review &&
          w.canDo(WorldAction.payBills) == null) {
        st.bills.add(w.snapshot.weeklyBill);
      }
      ap.step();
    }
  } else {
    final DayPlan day = strategies[name]!;
    int prevHappy = w.snapshot.happiness;
    while (w.weekHistory.length < weeks) {
      if (w.phase == WeekPhase.onboarding || w.phase == WeekPhase.weekStart) {
        w.startWeek();
      }
      if (w.phase == WeekPhase.planning) {
        final ResourceSnapshot s = w.snapshot;
        final int need = math.min(s.unallocated, s.weeklyBill);
        w.plan(needs: need, wants: 0, goal: s.unallocated - need);
        if (s.activeGoalId == null) w.chooseGoal('pet_fish');
      }
      _events(w);
      // Дни недели.
      while (w.phase == WeekPhase.living) {
        _morningStats(w, st, prevHappy);
        prevHappy = w.snapshot.happiness;
        day(w, rng);
        _events(w);
        if (w.phase != WeekPhase.living) break;
        st.bedEnergySum += w.snapshot.energy;
        st.bedN++;
        w.sleep();
        _events(w);
      }
      if (w.phase == WeekPhase.review) {
        st.bills.add(w.snapshot.weeklyBill);
        if (w.canDo(WorldAction.payBills) == null) w.payBills();
        w.startWeek();
      }
    }
  }
  // Смены по игровым дням — по журналу: день кончается записью dayEnded
  // (сон или ⚡ кончилась), неделя — weekStarted. Так считается и тогда,
  // когда движок сам закрыл день посреди хода стратегии.
  int today = 0;
  bool open = false;
  void closeDay() {
    if (!open) return;
    st.shiftsPerDay[today] = (st.shiftsPerDay[today] ?? 0) + 1;
    st.days++;
    today = 0;
  }

  for (final WorldEntry e in w.journal) {
    if (e.kind == WorldLedgerKind.weekStarted ||
        e.kind == WorldLedgerKind.dayEnded) {
      closeDay();
      open = true;
    } else if (e.kind == WorldLedgerKind.sleep ||
        e.kind == WorldLedgerKind.energyOut) {
      closeDay();
      open = false;
    } else if (e.kind == WorldLedgerKind.jobPayout) {
      today++;
    }
  }
  if (Platform.environment['SIM_DUMP'] == name) {
    for (final WorldEntry e in w.journal) {
      if (e.weekNo > 2) break;
      final int money = e.need + e.want + e.goal + e.free + e.unallocated;
      if (money != 0) {
        stdout.writeln('DUMP w${e.weekNo} ${e.kind.name} ${e.reasonCode} '
            'need ${e.need} want ${e.want} goal ${e.goal} free ${e.free} '
            'un ${e.unallocated}');
      }
    }
  }
  st.weeks += w.weekHistory.length;
  st.daysFish.add(st.reachFish);
  st.daysDog.add(st.reachDog);
  for (final WorldEntry e in w.journal) {
    if (e.kind == WorldLedgerKind.jobPayout) st.shiftIncome += e.free;
    if (e.kind == WorldLedgerKind.eventChoice) {
      st.eventMoney += e.need + e.want + e.goal + e.free;
    }
    if (e.kind == WorldLedgerKind.familyHelp) {
      st.familyMoney += e.need + e.want + e.goal + e.free;
    }
  }
  st.familyWeeks += <int>{
    for (final WorldEntry e in w.journal)
      if (e.kind == WorldLedgerKind.familyHelp) e.weekNo,
  }.length;
  if (w.weekHistory.isNotEmpty) {
    st.week1Earned.add(w.weekHistory.first.shifts
        .fold(0, (int a, WeekItem i) => a + i.amount));
  }
  st.finalSavings += w.snapshot.goal;
  st.finalStage += w.snapshot.stage.index;
}

void main() {
  test('economy 7d sim', () {
    final WorldConfig cfg = _config();
    final int seeds = _envInt('SIM_SEEDS', 10);
    final int weeks = _envInt('SIM_WEEKS', 10);
    final Map<String, Object?> out = <String, Object?>{
      'params': <String, Object?>{
        'days': cfg.daysPerWeek,
        'energy_max': cfg.energyMax,
        'pocket': cfg.pocketMoney,
        'profile': Platform.environment['SIM_PROFILE'],
        'seeds': seeds,
        'weeks': weeks,
      },
    };
    for (final String name in <String>[
      'correct',
      'spender',
      'hoarder',
      'lazy'
    ]) {
      final Stats st = Stats();
      for (int s = 0; s < seeds; s++) {
        runStrategy(cfg, name, s, weeks, st);
      }
      out[name] = st.toJson();
      stdout.writeln('$name: ${jsonEncode(st.toJson())}');
    }
    final String? path = Platform.environment['SIM_OUT'];
    if (path != null) {
      File(path)
          .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
    }
  }, timeout: Timeout.none);
}
