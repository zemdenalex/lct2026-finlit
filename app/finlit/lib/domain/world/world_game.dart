import 'dart:math' as math;

import '../ledger/ledger_entry.dart' show LedgerKind;
import 'contract.dart';
import 'week_bills.dart';
import 'world_config.dart';
import 'world_entry.dart';
import 'world_fold.dart';

/// Мир Финни на журнале (карточки A2–A4).
///
/// 🔴 Хранится только append-only [journal]. Деньги, ⚡, 😊, фаза недели,
/// владение — свёртка журнала ([WorldState.fold]). Любое действие = одна
/// или несколько записей с причиной; других способов изменить число нет.
///
/// Числа — из [WorldConfig] (по умолчанию Настя v13). Загрузчик контента (A1)
/// передаёт конфиг снаружи: домен файлов не читает.
///
/// Работа, покупки, досуг и очки роста здесь — паритет с `FakeWorld`, чтобы
/// поток B видел то же поведение. Их доводят карточки A5–A8.
///
/// Работа (P1, пересмотр 27.09): ставка известна до игры; хорошая смена
/// (оценка ≥ `goodScoreMin`) — бонус до 20 % (P6), +1 опыт, сверх карточки
/// +0,5 ⚡ и −1 😊; обычная — ровно ставка без опыта. Числа — `WorldConfig`.
class WorldGame implements World {
  WorldGame({
    this.config = const WorldConfig(),
    Iterable<WorldEntry> journal = const <WorldEntry>[],
  }) : _journal = List<WorldEntry>.of(journal) {
    _state = WorldState.fold(_journal, config);
  }

  /// Восстановить мир из сохранённого журнала (перезапуск, ТЗ 2.5.13.1).
  /// Записи неизвестного вида пропускаются — их число в [unreadable].
  factory WorldGame.fromJson(List<Object?> json,
      {WorldConfig config = const WorldConfig()}) {
    final List<WorldEntry> entries = <WorldEntry>[];
    int bad = 0;
    for (final Object? raw in json) {
      final WorldEntry? e =
          raw is Map ? WorldEntry.fromJson(raw.cast<String, Object?>()) : null;
      if (e == null) {
        bad++;
      } else {
        entries.add(e);
      }
    }
    return WorldGame(config: config, journal: entries)..unreadable = bad;
  }

  final WorldConfig config;
  final List<WorldEntry> _journal;
  late WorldState _state;

  /// Сколько записей не удалось прочитать при восстановлении.
  int unreadable = 0;

  static const double _eps = 1e-9;

  /// Журнал — только для чтения. Писать может лишь сам мир.
  List<WorldEntry> get journal => List<WorldEntry>.unmodifiable(_journal);

  List<Map<String, Object?>> toJson() =>
      _journal.map((WorldEntry e) => e.toJson()).toList();

  /// Свёрнутое состояние — для итогов недели и отладки. Свежая свёртка, а не
  /// живой объект: правка снаружи не должна менять мир мимо журнала.
  WorldState get state => WorldState.fold(_journal, config);

  void _write(
    Enum kind,
    String reasonCode, {
    int need = 0,
    int want = 0,
    int goal = 0,
    int free = 0,
    int unallocated = 0,
    double energy = 0,
    int happiness = 0,
    Map<String, Object?> args = const <String, Object?>{},
    int? weekNo,
  }) {
    final WorldEntry e = WorldEntry(
      seq: _journal.length,
      weekNo: weekNo ?? _state.weekNo,
      kind: kind,
      reasonCode: reasonCode,
      need: need,
      want: want,
      goal: goal,
      free: free,
      unallocated: unallocated,
      energy: energy,
      happiness: happiness,
      args: args,
    );
    _journal.add(e);
    _state.apply(e);
  }

  /// Изменение 😊, которое реально случится с учётом границ 0–100.
  int _happinessDelta(int raw) =>
      (_state.happiness + raw).clamp(config.happinessMin, config.happinessMax) -
      _state.happiness;

  // ─────────────────────────────── чтение ───────────────────────────────

  @override
  ResourceSnapshot get snapshot => _state.snapshot;

  @override
  WeekPhase get phase => _state.phase;

  double get _energyMult {
    final double m = 1 -
        config.energyCostMultPerPoint *
            (_state.happiness - config.happinessNeutral);
    return m.clamp(config.energyCostMultMin, config.energyCostMultMax);
  }

  double get _payMult {
    final double m = 1 +
        config.payMultPerPoint * (_state.happiness - config.happinessNeutral);
    return m.clamp(config.payMultMin, config.payMultMax);
  }

  /// Цена работы в ⚡ целиком: база × настроение − транспорт + «на жизнь».
  double _jobEnergy(WorldJob job) {
    double cost = job.energy * _energyMult;
    if (_state.hasTransport) {
      cost = math.max(
          config.transportMinJobEnergy, cost - config.transportDiscount);
    }
    return roundEnergy(cost + config.livingDrainPerAction);
  }

  double _leisureEnergy(WorldLeisure l) =>
      roundEnergy(l.energy * _energyMult + config.livingDrainPerAction);

  double _payPerk(String jobId) {
    double m = 1;
    config.payPerks.forEach((String owner, ({String jobId, double mult}) p) {
      if (p.jobId == jobId && _state.owned.containsKey(owner)) m *= p.mult;
    });
    return m;
  }

  String? _lockedReason(WorldJob job) {
    final String? needs = job.needs;
    if (needs == null) return null;
    if (needs == 'transport') {
      return _state.hasTransport
          ? null
          : 'Нужен транспорт: велосипед, самокат или скейт';
    }
    if (_state.owned.containsKey(needs)) return null;
    return 'Откроется, когда появится ${_titleOf(needs).toLowerCase()}';
  }

  JobOffer _offerFor(WorldJob job) {
    final double growth =
        math.pow(config.experienceGrowth, _state.experience).toDouble();
    final double step = _state.stageStep;
    final int pay =
        (job.pay * growth * step * _payMult * _payPerk(job.id)).round();
    final int left = math.max(
        0,
        math.min(config.maxShiftsPerWeek - _state.shiftsThisWeek,
            config.maxShiftsPerJobPerWeek - (_state.shiftsByJob[job.id] ?? 0)));
    return JobOffer(
      jobId: job.id,
      variant: job.variant,
      title: job.title,
      basePay: job.pay,
      experiencePercent: ((growth - 1) * 100).round(),
      stageStep: step,
      pay: pay,
      efficiencyBonusMax: (pay * config.efficiencyShare).round(),
      energyCost: _jobEnergy(job),
      shiftsLeft: left,
      goodScoreMin: config.goodScoreMin,
      goodEnergyExtra: config.goodShiftEnergyExtra,
      goodHappiness: config.goodShiftHappiness,
      lockedReason: _lockedReason(job),
    );
  }

  @override
  List<JobOffer> get jobBoard => config.jobs.map(_offerFor).toList();

  @override
  JobOffer? offer(String jobId, {String? variant}) {
    final WorldJob? job = config.job(jobId, variant);
    return job == null ? null : _offerFor(job);
  }

  /// Самое дешёвое по ⚡ действие, доступное сейчас.
  double get cheapestActionEnergy {
    double best = double.infinity;
    for (final WorldLeisure l in config.leisure) {
      if (l.id == 'pet_play' && !_state.hasAnyPet) continue;
      best = math.min(best, _leisureEnergy(l));
    }
    for (final JobOffer o in jobBoard) {
      if (!o.locked && o.shiftsLeft > 0) best = math.min(best, o.energyCost);
    }
    return best;
  }

  /// Что будет со счетами, если закрыть неделю сейчас. Экран показывает
  /// это до «Спать» и в диалоге «взять из копилки?» (превью «было / станет»).
  WeekBills billsPreview({bool takeFromGoal = false}) => WeekBills.compute(
        config: config,
        need: _state.need,
        want: _state.want,
        free: _state.free,
        goal: _state.goal,
        petFood: _state.petFoodBill,
        foodId: _state.foodId,
        rent: _state.rentBill,
        takeFromGoal: takeFromGoal,
      );

  // ────────────────────────────── действия ──────────────────────────────

  WorldResult _wrongPhase(String what) => WorldResult.refused(
        'phase.$what',
        switch (_state.phase) {
          WeekPhase.onboarding => 'Сначала начнём первую неделю.',
          WeekPhase.weekStart ||
          WeekPhase.planning =>
            'Сначала план недели: разложи карманные по конвертам.',
          WeekPhase.living => 'Неделя ещё идёт.',
          WeekPhase.review => 'Неделя уже кончилась — посмотрим итоги.',
        },
      );

  @override
  WorldResult startWeek() {
    final WeekPhase p = _state.phase;
    if (p == WeekPhase.review && !_state.billsPaid) {
      return const WorldResult.refused(
          'week.bills_first', 'Сначала закроем счета этой недели.');
    }
    if (p != WeekPhase.onboarding && p != WeekPhase.review) {
      return _wrongPhase('startWeek');
    }
    final bool first = p == WeekPhase.onboarding;
    final int weekNo = _state.weekNo + 1;
    final double homeEnergy = config.home(_state.homeId)?.energyPerWeek ?? 0;
    final double energy = roundEnergy(math.min(config.energyMax,
        config.energyBasePerWeek + homeEnergy + _state.carryNextWeek));
    _write(WorldLedgerKind.weekStarted, first ? 'week.first' : 'week.start',
        weekNo: weekNo,
        energy: roundEnergy(energy - _state.energy),
        args: <String, Object?>{'energyStart': energy});
    _write(LedgerKind.pocketMoney, 'week.pocket_money',
        unallocated: config.pocketMoney,
        args: <String, Object?>{'amount': config.pocketMoney});
    if (first && config.startGift > 0) {
      _write(WorldLedgerKind.startGift, 'week.start_gift',
          goal: config.startGift,
          args: <String, Object?>{'amount': config.startGift});
    }
    final int gift = first ? config.startGift : 0;
    return WorldResult(
      ok: true,
      reasonCode: first ? 'week.first' : 'week.start',
      reason: first
          ? 'Финни переехал! Стипендия за учёбу — ${config.pocketMoney}'
              '${gift > 0 ? ', и подарок $gift уже в копилке' : ''}.'
          : 'Неделя $weekNo. Пришла стипендия — ${config.pocketMoney}.',
      nextStep:
          'Счёт недели от ${_state.weeklyBill} — разложи монеты по конвертам',
      coins: config.pocketMoney,
      goal: gift,
      energy: energy,
    );
  }

  @override
  WorldResult plan(
      {required int needs, required int wants, required int goal}) {
    if (_state.phase != WeekPhase.planning) return _wrongPhase('plan');
    if (needs < 0 || wants < 0 || goal < 0) {
      return const WorldResult.refused(
          'plan.negative', 'В конверт нельзя положить меньше нуля.');
    }
    final int have = _state.unallocated;
    final int total = needs + wants + goal;
    if (total > have) {
      return WorldResult.refused('plan.too_much',
          'Разложено $total, а есть $have. Убери ${total - have}.');
    }
    final int rest = have - total;
    _write(LedgerKind.planConfirmed, 'plan.confirmed',
        unallocated: -have,
        need: needs,
        want: wants,
        goal: goal,
        free: rest,
        args: <String, Object?>{
          'need': needs,
          'want': wants,
          'goal': goal,
          'free': rest,
        });
    final int bill = _state.weeklyBill;
    return WorldResult(
      ok: true,
      reasonCode: 'plan.confirmed',
      reason: 'План готов: нужно $needs, хочу $wants, цель $goal.',
      nextStep: needs < bill
          ? 'На счета не хватает ${bill - needs} — можно взять смену'
          : null,
      coins: -goal,
      goal: goal,
    );
  }

  bool _isGoalItem(String id) =>
      config.pet(id) != null ||
      config.transports.containsKey(id) ||
      (config.home(id)?.isGoal ?? false);

  bool _alreadyHas(String id) =>
      _state.owned.containsKey(id) ||
      (config.transports.containsKey(id) && _state.hasTransport);

  @override
  WorldResult chooseGoal(String goalId) {
    if (!_isGoalItem(goalId)) {
      return WorldResult.refused('goal.unknown', 'Такой цели нет: $goalId.');
    }
    if (_alreadyHas(goalId)) {
      return const WorldResult.refused('goal.owned', 'Это у Финни уже есть.');
    }
    _write(WorldChoiceKind.goalChosen, 'goal.chosen',
        args: <String, Object?>{'goalId': goalId});
    return WorldResult(
      ok: true,
      reasonCode: 'goal.chosen',
      reason: 'Копим на цель: ${_titleOf(goalId)}, ${_priceOf(goalId)}.',
    );
  }

  @override
  WorldResult chooseFood(String foodId) {
    final WorldFood? food = config.food(foodId);
    if (food == null) {
      return WorldResult.refused('food.unknown', 'Такой еды нет: $foodId.');
    }
    if (_state.phase != WeekPhase.planning &&
        _state.phase != WeekPhase.living) {
      return _wrongPhase('chooseFood');
    }
    _write(WorldChoiceKind.foodChosen, 'food.chosen',
        args: <String, Object?>{'foodId': foodId});
    return WorldResult(
      ok: true,
      reasonCode: 'food.chosen',
      reason: '${food.title} на неделю — ${food.price}. '
          'Счёт недели: ${_state.weeklyBill}.',
    );
  }

  /// Конец недели по ⚡ после действия, которое её тратит: ⚡ не хватает ни
  /// на одно действие (`economy.json → week._note`). Ровно 0 — тоже сюда.
  String _afterEnergySpent() {
    if (_state.energy + _eps >= cheapestActionEnergy) return '';
    _write(WorldLedgerKind.energyOut, 'week.energy_out',
        happiness: _happinessDelta(config.exhaustedHappiness));
    return ' Силы кончились — Финни устал и лёг спать.';
  }

  @override
  WorldResult completeJob(String jobId,
      {String? variant, required double score}) {
    if (_state.phase != WeekPhase.living) return _wrongPhase('job');
    final WorldJob? job = config.job(jobId, variant);
    if (job == null) {
      return WorldResult.refused('job.unknown', 'Такой работы нет: $jobId.');
    }
    final JobOffer o = _offerFor(job);
    if (o.locked) return WorldResult.refused('job.locked', o.lockedReason!);
    if (o.shiftsLeft == 0) {
      return const WorldResult.refused(
          'job.limit', 'На этой неделе смен здесь больше нет.',
          nextStep: 'Попробуй другую работу или отдохни');
    }
    if (_state.energy + _eps < o.energyCost) {
      return WorldResult.refused('job.energy',
          'Нужно ⚡ ${o.energyCost}, есть ${roundEnergy(_state.energy)}.',
          nextStep: 'Перекус, досуг подешевле или «Спать»');
    }
    // P1: хорошая смена — бонус (P6), +1 опыт и чуть дороже: сверх карточки
    // ⚡ и 😊. ⚡ сверху — не больше, чем осталось: игра уже сыграна, смену
    // не отменяем и в минус не уходим. Обычная — ровно ставка.
    final double s = score.clamp(0.0, 1.0);
    final bool good = o.isGoodScore(s);
    final int bonus = o.bonusFor(s);
    final int pay = o.pay + bonus;
    final double extra = good
        ? math.max(
            0.0, math.min(o.goodEnergyExtra, _state.energy - o.energyCost))
        : 0.0;
    final double spent = roundEnergy(o.energyCost + extra);
    final int dh = good ? _happinessDelta(o.goodHappiness) : 0;
    final Map<String, Object?> args = <String, Object?>{
      'jobId': jobId,
      if (variant != null) 'variant': variant,
      'pay': o.pay,
    };
    _write(WorldLedgerKind.jobStarted, 'job.started', args: args);
    _write(WorldLedgerKind.jobPayout, 'job.payout',
        free: pay,
        energy: -spent,
        happiness: dh,
        args: <String, Object?>{
          ...args,
          'bonus': bonus,
          'score': score,
          'good': good,
        });
    final String tail = _afterEnergySpent();
    return WorldResult(
      ok: true,
      reasonCode: 'job.payout',
      reason: good
          ? '${o.title}: хорошая работа! Заплатили ${o.pay}'
              '${bonus > 0 ? ' и $bonus за эффективность' : ''}, опыт +1.$tail'
          : '${o.title}: заплатили ${o.pay}. Опыт и бонус — за хорошо '
              'сделанную смену.$tail',
      nextStep: _state.activeGoalId == null
          ? 'Выбери цель в Копилке — и сможешь откладывать с заработка'
          : 'Сколько отложить на цель?',
      coins: pay,
      energy: -spent,
      happiness: dh,
    );
  }

  @override
  WorldResult depositToGoal(int amount) {
    if (_state.phase == WeekPhase.onboarding) return _wrongPhase('deposit');
    if (amount <= 0) {
      return const WorldResult.refused(
          'goal.deposit_zero', 'Ничего не отложено — это тоже выбор.');
    }
    if (amount > _state.free) {
      return WorldResult.refused(
          'goal.deposit_too_much', 'В кошельке только ${_state.free}.');
    }
    _write(WorldLedgerKind.goalSliderDeposit, 'goal.deposit',
        free: -amount, goal: amount, args: <String, Object?>{'amount': amount});
    return WorldResult(
      ok: true,
      reasonCode: 'goal.deposit',
      reason: 'Отложено на цель $amount. В кошельке осталось ${_state.free}.',
      coins: -amount,
      goal: amount,
    );
  }

  String _titleOf(String id) =>
      config.pet(id)?.title ??
      config.transports[id] ??
      config.home(id)?.title ??
      config.cloth(id)?.title ??
      config.decorItem(id)?.title ??
      (id == config.snackId ? 'Перекус' : id);

  int _priceOf(String id) =>
      config.pet(id)?.price ??
      (config.transports.containsKey(id) ? config.transportPrice : null) ??
      config.home(id)?.price ??
      config.cloth(id)?.price ??
      config.decorItem(id)?.price ??
      (id == config.snackId ? config.snackPrice : 0);

  /// Разбивка цены на ХОЧУ, затем заработок. null — не хватает.
  ({int want, int free})? _fromWantThenFree(int price) {
    if (_state.want + _state.free < price) return null;
    final int w = math.min(_state.want, price);
    return (want: w, free: price - w);
  }

  @override
  WorldResult buy(String itemId) {
    if (_state.phase != WeekPhase.living) return _wrongPhase('buy');
    final String title = _titleOf(itemId);
    final int price = _priceOf(itemId);

    if (_isGoalItem(itemId)) {
      if (_alreadyHas(itemId)) {
        return const WorldResult.refused('buy.owned', 'Это у Финни уже есть.');
      }
      if (_state.goal < price) {
        return WorldResult.refused(
            'buy.goal_short', 'Не хватает ${price - _state.goal} в копилке.',
            nextStep: 'Смена на работе или отложить с заработка');
      }
      final WorldLedgerKind kind = config.pet(itemId) != null
          ? WorldLedgerKind.petBought
          : config.transports.containsKey(itemId)
              ? WorldLedgerKind.transportBought
              : WorldLedgerKind.homeBought;
      final int dh = _happinessDelta(config.goalReachedBonus);
      _write(kind, 'buy.goal',
          goal: -price,
          happiness: dh,
          args: <String, Object?>{'itemId': itemId, 'price': price});
      final WorldPet? pet = config.pet(itemId);
      final String food = pet != null
          ? ' Корм +${pet.foodPerWeek} к счёту со следующей недели.'
          : '';
      return WorldResult(
        ok: true,
        reasonCode: 'buy.goal',
        reason: 'Цель достигнута: $title!$food',
        goal: -price,
        happiness: dh,
      );
    }

    if (itemId == config.snackId) {
      if (_state.snacksThisWeek >= config.snackMaxPerWeek) {
        return const WorldResult.refused(
            'buy.snack_limit', 'Перекусов на этой неделе хватит.');
      }
      final ({int want, int free})? pay = _fromWantThenFree(price);
      if (pay == null) {
        return WorldResult.refused(
            'buy.short', 'Не хватает ${price - _state.want - _state.free}.');
      }
      final double gain = roundEnergy(
          math.min(config.energyMax, _state.energy + config.snackEnergyNow) -
              _state.energy);
      _write(LedgerKind.purchase, 'buy.snack',
          want: -pay.want,
          free: -pay.free,
          energy: gain,
          args: <String, Object?>{'itemId': itemId, 'price': price});
      return WorldResult(
        ok: true,
        reasonCode: 'buy.snack',
        reason: 'Перекус: +$gain ⚡.',
        coins: -price,
        energy: gain,
      );
    }

    final WorldItem? item = config.cloth(itemId) ?? config.decorItem(itemId);
    if (item == null) {
      return WorldResult.refused(
          'buy.unknown', 'Такого в магазине нет: $itemId.');
    }
    if (_state.owned.containsKey(itemId)) {
      return const WorldResult.refused('buy.owned', 'Это у Финни уже есть.');
    }
    final ({int want, int free})? pay = _fromWantThenFree(price);
    if (pay == null) {
      return WorldResult.refused(
          'buy.short', 'Не хватает ${price - _state.want - _state.free}.',
          nextStep: 'Смена на работе или подождать неделю');
    }
    final int dh = _happinessDelta(item.happinessByWeek.first);
    _write(WorldLedgerKind.itemOwned, 'buy.item',
        want: -pay.want,
        free: -pay.free,
        happiness: dh,
        args: <String, Object?>{'itemId': itemId, 'price': price});
    return WorldResult(
      ok: true,
      reasonCode: 'buy.item',
      reason: 'Куплено: $title.',
      coins: -price,
      happiness: dh,
    );
  }

  @override
  WorldResult leisure(String kind) {
    if (_state.phase != WeekPhase.living) return _wrongPhase('leisure');
    final WorldLeisure? l = config.leisureKind(kind);
    if (l == null) {
      return WorldResult.refused(
          'leisure.unknown', 'Такого отдыха нет: $kind.');
    }
    final int pets = config.pets
        .where((WorldPet p) => _state.owned.containsKey(p.id))
        .length;
    if (kind == 'pet_play' && pets == 0) {
      return const WorldResult.refused(
          'leisure.no_pet', 'Сначала нужен питомец.');
    }
    final double cost = _leisureEnergy(l);
    if (_state.energy + _eps < cost) {
      return WorldResult.refused('leisure.energy',
          'Нужно ⚡ $cost, есть ${roundEnergy(_state.energy)}.');
    }
    final ({int want, int free})? pay = _fromWantThenFree(l.price);
    if (pay == null) {
      return WorldResult.refused('leisure.short',
          'Не хватает ${l.price - _state.want - _state.free}.');
    }
    final int raw = l.happiness + (kind == 'pet_play' ? pets - 1 : 0);
    final int capped = math.max(
        0,
        math.min(
            raw, config.leisureWeeklyCap - _state.leisureHappinessThisWeek));
    final int dh = _happinessDelta(capped);
    _write(WorldLedgerKind.leisure, 'leisure.done',
        want: -pay.want,
        free: -pay.free,
        energy: -cost,
        happiness: dh,
        args: <String, Object?>{'kind': kind, 'price': l.price});
    final String tail = _afterEnergySpent();
    return WorldResult(
      ok: true,
      reasonCode: 'leisure.done',
      reason: capped < raw
          ? '${l.title}. Весело, но на этой неделе отдых радует уже меньше.$tail'
          : '${l.title} — Финни отдохнул.$tail',
      coins: -l.price,
      energy: -cost,
      happiness: dh,
    );
  }

  @override
  WorldResult petTap(String petId) {
    final WorldPet? pet = config.pet(petId);
    if (pet == null || !_state.owned.containsKey(petId)) {
      return const WorldResult.refused('pet.none', 'Такого питомца пока нет.');
    }
    if (_state.lastTapDay == _state.day) {
      return WorldResult(
          ok: true,
          reasonCode: 'pet.tap_again',
          reason: '${pet.title} рад тебе!');
    }
    final int dh = _happinessDelta(config.petTapHappiness);
    _write(WorldLedgerKind.petTapHappiness, 'pet.tap',
        happiness: dh, args: <String, Object?>{'petId': petId});
    return WorldResult(
      ok: true,
      reasonCode: 'pet.tap',
      reason: '${pet.title} рад тебе — Финни веселее.',
      happiness: dh,
    );
  }

  @override
  WorldResult sleep() {
    if (_state.phase != WeekPhase.living) return _wrongPhase('sleep');
    final bool bonus = _state.energy + _eps >= config.sleepMinLeftForBonus;
    int gain = 0;
    double carry = 0;
    if (bonus) {
      gain = config.sleepHappiness;
      carry = config.sleepCarryNextWeek;
      config.sleepHappinessPerks.forEach((String owner, int d) {
        if (_state.owned.containsKey(owner)) gain += d;
      });
      config.sleepCarryPerks.forEach((String owner, double d) {
        if (_state.owned.containsKey(owner)) carry += d;
      });
    }
    final int dh = _happinessDelta(gain);
    _write(WorldLedgerKind.sleep, bonus ? 'sleep.bonus' : 'sleep.plain',
        happiness: dh, args: <String, Object?>{'bonus': bonus, 'carry': carry});
    final int money = _state.pockets;
    final int bill = _state.weeklyBill;
    return WorldResult(
      ok: true,
      reasonCode: bonus ? 'sleep.bonus' : 'sleep.plain',
      reason: bonus
          ? 'Финни выспался: +$dh 😊 и +$carry ⚡ на следующую неделю.'
          : 'Финни лёг спать.',
      nextStep: money < bill
          ? 'На счета не хватает ${bill - money} — посмотрим, что можно сделать'
          : null,
      happiness: dh,
    );
  }

  @override
  WorldResult payBills({bool takeFromGoal = false}) {
    if (_state.phase != WeekPhase.review) return _wrongPhase('payBills');
    if (_state.billsPaid) {
      return const WorldResult.refused(
          'bills.paid', 'Счета этой недели уже закрыты.');
    }
    final int happinessBefore = _state.happiness;
    final WeekBills bills = billsPreview(takeFromGoal: takeFromGoal);
    final List<String> steps = <String>[];

    if (bills.downgraded) steps.add('взяли простую еду');

    // Шаг 3: из накоплений — одной записью, с согласия ребёнка.
    final int withdrawn = bills.fromGoal;
    if (withdrawn > 0) {
      _write(LedgerKind.savingsWithdraw, 'bills.from_goal',
          goal: -withdrawn,
          free: withdrawn,
          args: <String, Object?>{'amount': withdrawn, 'reason': 'bills'});
      steps.add('$withdrawn из копилки');
    }

    // Шаги 1–2: по записи на счёт, корм первым.
    for (final BillPayment p in bills.payments) {
      if (p.amount == 0) continue;
      _write(WorldLedgerKind.billPaid, 'bills.${p.kind.name}',
          need: -p.fromNeed,
          free: -(p.fromFree + p.fromGoal),
          want: -p.fromWant,
          args: <String, Object?>{
            'bill': p.kind.name,
            'amount': p.amount,
            'fromPockets': p.fromPockets,
            'fromGoal': p.fromGoal,
            'fromFamily': p.fromFamily,
            if (p.kind == BillKind.food) 'foodId': bills.eatenFood?.id,
            if (p.kind == BillKind.rent) 'homeId': _state.rentHomeId,
          });
    }

    // Шаг 4: остаток — «семья помогает».
    final int family = bills.fromFamily;
    if (family > 0) {
      _write(WorldLedgerKind.familyHelp, 'bills.family_help',
          happiness: _happinessDelta(config.familyHelpHappiness),
          args: <String, Object?>{'amount': family});
      steps.add('семья помогла с $family');
    }

    // Недельное 😊: еда, питомцы, дом, одежда − остывание.
    final int weekly = _weeklyHappiness(bills.eatenFood);

    // Очки роста (T1).
    final List<String> why = <String>[];
    if (!bills.familyHelped) why.add('required_covered');
    if (!bills.hadShortfall) why.add('plan_kept');
    final int deposits = _state.depositsThisWeek;
    if (deposits > 0 &&
        deposits >= _state.incomeThisWeek * config.savedRegularlyMinShare) {
      why.add('saved_regularly');
    }
    final WorldStage stageBefore = _state.stage;
    _write(LedgerKind.periodClosed, 'week.closed',
        happiness: _happinessDelta(weekly),
        args: <String, Object?>{
          'points': why.length,
          'why': why,
          'due': bills.total,
          'fromPockets': bills.fromPockets,
          'fromGoal': withdrawn,
          'fromFamily': family,
          'downgraded': bills.downgraded,
          'foodEnergyNext': bills.eatenFood?.energyNextWeek ?? 0,
        });
    final bool grew = _state.stage != stageBefore;
    if (grew) {
      _write(WorldLedgerKind.stageChanged, 'stage.changed',
          args: <String, Object?>{'stage': _state.stage.name});
    }

    const Map<String, String> whyText = <String, String>{
      'required_covered': 'обязательное закрыто своими деньгами',
      'plan_kept': 'без нехватки',
      'saved_regularly': 'отложено не меньше 10 % дохода',
    };
    final String shortfall =
        steps.isEmpty ? '' : ' Не хватало: ${steps.join(', ')}.';
    return WorldResult(
      ok: true,
      reasonCode: bills.familyHelped ? 'bills.family_help' : 'bills.paid',
      reason: 'Счета недели — ${bills.total}.$shortfall '
          'Очки роста: +${why.length}'
          '${why.isEmpty ? '' : ' (${why.map((String w) => whyText[w]).join(', ')})'}.'
          '${grew ? ' Финни переезжает дальше!' : ''}',
      nextStep: 'Новая неделя',
      coins: -bills.fromPockets,
      goal: -withdrawn,
      happiness: _state.happiness - happinessBefore,
    );
  }

  /// Недельное изменение 😊 в итогах. Остывание — от 😊 на **начало** недели:
  /// так сходится пример Насти «неделя 1 → 😊 64» (v13, слайд 17).
  int _weeklyHappiness(WorldFood? eaten) {
    int weekly = eaten?.happiness ?? 0;
    final List<WorldPet> feeding = _state.feedingPets.toList();
    weekly += math.min(config.petsHappinessCap,
        feeding.fold<int>(0, (int a, WorldPet p) => a + p.happinessPerWeek));
    weekly += config.home(_state.rentHomeId)?.happinessPerWeek ?? 0;
    for (final WorldItem c in config.clothes) {
      final int? bought = _state.owned[c.id];
      if (bought == null) continue;
      final int age = _state.weekNo - bought;
      if (age >= 1 && age < c.happinessByWeek.length) {
        weekly += c.happinessByWeek[age];
      }
    }
    double decay = config.weeklyDecayBase +
        config.weeklyDecayK *
            (_state.happinessAtWeekStart - config.happinessNeutral);
    for (final WorldPet p in feeding) {
      decay += config.decayPerks[p.id] ?? 0;
    }
    return weekly - decay.round();
  }

  @override
  WorldResult withdrawFromGoal(int amount) {
    if (_state.phase == WeekPhase.onboarding) return _wrongPhase('withdraw');
    if (amount <= 0 || amount > _state.goal) {
      return WorldResult.refused('goal.withdraw_bad',
          'В копилке ${_state.goal} — столько снять не выйдет.');
    }
    final int before = _state.goal;
    _write(LedgerKind.savingsWithdraw, 'goal.withdraw',
        goal: -amount, free: amount, args: <String, Object?>{'amount': amount});
    return WorldResult(
      ok: true,
      reasonCode: 'goal.withdraw',
      reason: 'Снято из копилки $amount. Было $before, стало ${_state.goal}.',
      coins: amount,
      goal: -amount,
    );
  }
}
