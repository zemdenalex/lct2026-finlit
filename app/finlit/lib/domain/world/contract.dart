/// Контракт нового мира Финни (карточка A0.5, `docs/zadachi-agentam-29-09.md`).
///
/// 🔴 Один файл, против которого пишут все: домен (A1–A9) реализует [World]
/// на журнале, экраны (поток B) строятся против [World] с `FakeWorld`, потом
/// подмена одной строкой. Меняется этот файл — договариваются оба потока.
///
/// Миграция добавлением: старый мир (`Game`, `PetMeters`, `PetSpecies`,
/// `LedgerKind`) не трогается, пока поток B не переключит экраны.
///
/// Чистый Dart — проверяется `test/domain/layering_test.dart`.
library;

/// Стадия роста = где живёт Финни (open-questions T3: деревня → пригород →
/// Москва). 🟡 Названия на экране ещё обсуждаются командой — в коде только id.
///
/// Пороги очков (0 / 4 / 9, T2) и небольшая ступень оплаты после переезда
/// (P1, `growth.stages[].pay_step`) — данные `economy.json`, а не поля
/// перечисления.
enum WorldStage { village, town, moscow }

/// Этап игровой недели (`docs/game/week-loop.md`).
///
/// Называется WeekPhase, а не PeriodPhase: старый `PeriodPhase` из `game.dart`
/// живёт до переключения экранов, и одинаковые имена дали бы неоднозначный
/// импорт в любом файле, который видит оба.
enum WeekPhase {
  /// Первый запуск или сброс: ещё не было ни одной недели.
  onboarding,

  /// Начало недели 2+: карманные, запас ⚡, события. Сразу переходит в
  /// [planning] — отдельным состоянием держится ради защиты от двойного
  /// начисления при перезапуске.
  weekStart,

  /// Раскладка карманных по НУЖНО / ХОЧУ / ЦЕЛЬ. Без подтверждённого плана
  /// работа, покупки и досуг недоступны (ТЗ 2.5.5.1).
  planning,

  /// Неделя идёт: любые действия в любом порядке.
  living,

  /// Неделя кончилась (⚡ не хватает ни на одно действие или «Спать»):
  /// счета, правило нехватки, итоги, очки роста.
  review,
}

/// Чем кончилась неделя.
enum WeekEnd {
  /// ⚡ не хватает ни на одно действие. Не наказание, просто без бонуса сна.
  energyOut,

  /// Ребёнок нажал «Спать».
  sleep,
}

/// Новые виды записей журнала для нового мира (`docs/game/state-model.md`).
///
/// 🔴 Отдельное перечисление, а не новые значения `LedgerKind`: в
/// `LedgerFold.factOfPeriod` исчерпывающий `switch` по `LedgerKind`, и любое
/// новое значение там ломает анализатор и старые экраны.
///
/// Старые виды (`pocketMoney`, `planConfirmed`, `purchase`,
/// `purchaseDeclined`, `envelopeMove`, `savingsDeposit`, `savingsWithdraw`,
/// `periodClosed`, `wish*`, `goalFulfilled`) остаются в `LedgerKind` и
/// используются новым миром как есть. Как запись несёт вид нового мира —
/// решает реализация журнала (A2).
enum WorldLedgerKind {
  /// Начало недели: запас ⚡ и счета недели.
  weekStarted,

  /// Стартовый подарок в ЦЕЛЬ при первом запуске (P2, 200 монет).
  startGift,

  /// Обязательный счёт оплачен (еда, корм, жильё).
  billPaid,

  /// Счёт не закрыт своими деньгами — для учёта.
  billMissed,

  /// Карточка смены показана, оплата зафиксирована в `args.pay`.
  jobStarted,

  /// Оплата смены в кошелёк заработка `free`.
  jobPayout,

  /// Ползунок «на цель» после смены: `free` → ЦЕЛЬ.
  goalSliderDeposit,

  /// Досуг: парк, кафе, кино, игра с питомцем.
  leisure,

  /// «Спать»: неделя закрыта ребёнком.
  sleep,

  /// ⚡ кончилась: неделя закрыта сама.
  energyOut,

  /// Событие недели показано.
  eventShown,

  /// Выбор в событии и его последствия.
  eventChoice,

  /// Куплен питомец (цель).
  petBought,

  /// Куплен транспорт (цель).
  transportBought,

  /// Куплено жильё (цель).
  homeBought,

  /// Вещь осталась у Финни: одежда, декор.
  itemOwned,

  /// Сменён активный питомец.
  activePetChanged,

  /// 😊 за первый тап по питомцу в игровой день.
  petTapHappiness,

  /// Нехватку на обязательное покрыла семья: −😊, без очка роста.
  familyHelp,

  /// Симуляция «понарошку» без денег (вместо автомата, К1).
  simulationRun,

  /// Дополнительное задание от взрослого (К4).
  parentBonus,

  /// Финни перешёл на новую стадию.
  stageChanged,
}

/// Снимок ресурсов. Не хранится — выводится из журнала (у фейка — из полей).
///
/// Все суммы монет целые; ⚡ дробная (на экране — полоса с шагом 0,5).
class ResourceSnapshot {
  const ResourceSnapshot({
    required this.weekNo,
    required this.need,
    required this.want,
    required this.goal,
    required this.free,
    required this.unallocated,
    required this.energy,
    required this.happiness,
    required this.growthPoints,
    required this.stage,
    required this.experience,
    required this.shiftsThisWeek,
    required this.weeklyBill,
    required this.owned,
    this.activeGoalId,
    this.activePetId,
    this.endedBy,
  });

  /// Номер игровой недели, с 1. До первой недели — 0.
  final int weekNo;

  /// Конверт НУЖНО: зарезервировано на счета недели.
  final int need;

  /// Конверт ХОЧУ.
  final int want;

  /// Конверт ЦЕЛЬ = накоплено (ТЗ 2.5.3.1). В доступное не входит.
  final int goal;

  /// Кошелёк заработка: оплата смен и неразложенный остаток плана (К10).
  final int free;

  /// Карманные, которые ждут плана.
  final int unallocated;

  /// ⚡ 0..14, в начале недели 10 + бонусы.
  final double energy;

  /// 😊 0..100, старт 50.
  final int happiness;

  /// Очки роста за все недели. Никогда не уменьшаются.
  final int growthPoints;

  final WorldStage stage;

  /// Опыт = число **хорошо** сделанных смен за всю игру (P1, пересмотр
  /// 27.09): оценка мини-игры не ниже [JobOffer.goodScoreMin].
  final int experience;

  final int shiftsThisWeek;

  /// Сумма обязательных счетов, которые спишутся в конце этой недели:
  /// еда + корм питомцам + жильё. Питомец, купленный на этой неделе, ест
  /// со следующей.
  final int weeklyBill;

  /// id всего, чем Финни владеет: питомцы, транспорт, жильё, вещи.
  final Set<String> owned;

  final String? activeGoalId;
  final String? activePetId;

  /// Чем кончилась неделя — только в [WeekPhase.review].
  final WeekEnd? endedBy;

  /// Доступно сейчас (💰 в HUD) = НУЖНО + ХОЧУ + заработок + неразложенное.
  int get available => need + want + free + unallocated;

  /// Накоплено на цель.
  int get saved => goal;
}

/// Итог любого действия: получилось ли, и **почему** — человеческой фразой.
///
/// 🔴 Называется WorldResult, а не ActionResult: `game.dart` уже экспортирует
/// `ActionResult`, и файл, который видит оба (экраны, `app_state`), получил
/// бы неоднозначный импорт — тот же класс ошибок, что с `Feedback` и `Split`.
///
/// Отказ — не исключение: действие не выполнено, ничего не изменилось, а
/// [reason] объясняет, чего не хватило, и [nextStep] — что можно сделать
/// (ТЗ 2.5.9.3–4).
class WorldResult {
  const WorldResult({
    required this.ok,
    required this.reasonCode,
    required this.reason,
    this.nextStep,
    this.coins = 0,
    this.goal = 0,
    this.energy = 0,
    this.happiness = 0,
  });

  const WorldResult.refused(this.reasonCode, this.reason, {this.nextStep})
      : ok = false,
        coins = 0,
        goal = 0,
        energy = 0,
        happiness = 0;

  /// Действие выполнено.
  final bool ok;

  /// Ключ текста в `copy.json` — для истории и озвучки.
  final String reasonCode;

  /// Что изменилось и почему, одной-двумя фразами голосом Финни.
  final String reason;

  /// Что делать дальше, если есть что предложить.
  final String? nextStep;

  /// Изменение доступных монет (💰 в HUD).
  final int coins;

  /// Изменение накоплений.
  final int goal;

  /// Изменение ⚡.
  final double energy;

  /// Изменение 😊.
  final int happiness;

  @override
  String toString() => 'WorldResult(${ok ? 'ok' : 'refused'} $reasonCode: '
      '$reason; coins $coins goal $goal energy $energy happiness $happiness)';
}

/// Карточка смены на доске «Требуется…» (S6).
///
/// 🔴 Оплата считается при показе и не меняется от времени и ошибок (P4):
/// [pay] = база × 1,03^опыт × ступень стадии × настроение × перки.
///
/// P1 (пересмотр 27.09): после игры оценка 0..1. **Хорошая смена** (оценка
/// ≥ [goodScoreMin]) даёт +1 опыт и бонус за эффективность ([bonusFor], до
/// [efficiencyBonusMax] = 20 % ставки, P6), но стоит сверх карточки
/// [goodEnergyExtra] ⚡ и [goodHappiness] 😊. **Обычная** — ровно [pay], без
/// опыта и бонуса, ⚡ ровно [energyCost].
class JobOffer {
  const JobOffer({
    required this.jobId,
    required this.title,
    required this.basePay,
    required this.experiencePercent,
    required this.stageStep,
    required this.pay,
    required this.efficiencyBonusMax,
    required this.energyCost,
    required this.shiftsLeft,
    required this.goodScoreMin,
    required this.goodEnergyExtra,
    required this.goodHappiness,
    this.variant,
    this.lockedReason,
  });

  /// id работы из `economy.json → jobs`.
  final String jobId;

  /// Уровень у курьера и программиста (`tiers[].id`), иначе null.
  final String? variant;

  final String title;

  /// Базовая ставка из файла.
  final int basePay;

  /// «Опыт +X %» на доске: (1,03^опыт − 1) × 100, округлено.
  final int experiencePercent;

  /// Ступень стадии после переезда (`growth.stages[].pay_step`), сейчас
  /// ×1 / ×1,25 / ×1,5. 🔴 Дробная с 27.09 (была `int` при ×1 / ×3 / ×10):
  /// на экране — через форматтер, иначе интерполяция покажет «×2.0».
  final double stageStep;

  /// Сколько заплатят — известно до начала игры.
  final int pay;

  /// «+ за эффективность»: максимум сверху при оценке 1 (хорошая смена).
  final int efficiencyBonusMax;

  /// Цена в ⚡ целиком: база × настроение − транспорт + 1 «на жизнь».
  /// Столько нужно, чтобы начать; хорошая смена стоит ещё [goodEnergyExtra].
  final double energyCost;

  /// Сколько смен этой работы ещё можно взять на этой неделе.
  final int shiftsLeft;

  /// Порог «хорошо сделано» для оценки 0..1 (`good_score_min`).
  final double goodScoreMin;

  /// ⚡ сверх [energyCost] за хорошую смену (`good_shift_energy_extra`).
  /// Списывается после игры и не больше, чем осталось: смена не отменяется.
  final double goodEnergyExtra;

  /// 😊 за хорошую смену (`good_shift_happiness`, отрицательное).
  final int goodHappiness;

  /// Почему закрыта («нужен транспорт»), или null, если открыта.
  final String? lockedReason;

  bool get locked => lockedReason != null;

  /// Хорошо ли сделана смена с такой оценкой.
  bool isGoodScore(double score) => score >= goodScoreMin - 1e-9;

  /// Бонус за эффективность при оценке [score]: 0 за обычную смену, иначе
  /// [efficiencyBonusMax] × оценка, до монеты.
  int bonusFor(double score) {
    final double s = score.clamp(0.0, 1.0);
    return isGoodScore(s) ? (efficiencyBonusMax * s).round() : 0;
  }
}

/// Мир Финни — всё, что экраны читают и делают.
///
/// Действия не бросают исключений на игровые ситуации: нехватка денег,
/// ⚡, не та фаза недели — это [WorldResult.refused] с причиной.
abstract class World {
  /// Текущие ресурсы.
  ResourceSnapshot get snapshot;

  /// Этап недели.
  WeekPhase get phase;

  /// Доска «Требуется…»: все работы и уровни, включая закрытые.
  List<JobOffer> get jobBoard;

  /// Карточка одной работы или null, если такой нет.
  JobOffer? offer(String jobId, {String? variant});

  /// Новая неделя: карманные в неразложенное, запас ⚡. Из [WeekPhase.onboarding]
  /// — первая неделя и стартовый подарок в ЦЕЛЬ; из [WeekPhase.review] —
  /// только после [payBills].
  WorldResult startWeek();

  /// План недели: раскладка неразложенных карманных. Сумма не больше
  /// доступного; остаток уходит в кошелёк заработка. Переводит в [WeekPhase.living].
  WorldResult plan({required int needs, required int wants, required int goal});

  /// Выбрать активную цель накопления (шаг 6 онбординга, копилка S9).
  WorldResult chooseGoal(String goalId);

  /// Выбрать уровень еды недели (`food.options[].id`). Меняет счёт недели.
  WorldResult chooseFood(String foodId);

  /// Смена сделана. Оплата — как на карточке [offer]; ошибки ставку не
  /// снижают. Хорошая смена ([JobOffer.isGoodScore]) — плюс бонус
  /// [JobOffer.bonusFor], +1 опыт, сверх цены [JobOffer.goodEnergyExtra] ⚡ и
  /// [JobOffer.goodHappiness] 😊. ⚡ списывается только здесь: вышел из
  /// игры — ничего не потрачено.
  WorldResult completeJob(String jobId,
      {String? variant, required double score});

  /// Ползунок «на цель» после смены: из кошелька заработка в ЦЕЛЬ.
  WorldResult depositToGoal(int amount);

  /// Купить: цель — из ЦЕЛИ целиком; вещь, декор, перекус — из ХОЧУ, затем
  /// из заработка. Не хватает — отказ «Не хватает N», ничего не списано.
  WorldResult buy(String itemId);

  /// Досуг: `park`, `cafe`, `cinema`, `pet_play`.
  WorldResult leisure(String kind);

  /// Тап по питомцу: реакция всегда, 😊 — за первый тап в игровой день (T7).
  WorldResult petTap(String petId);

  /// «Спать»: неделя кончается сейчас. Бонус сна — если ⚡ осталось.
  WorldResult sleep();

  /// Счета конца недели и правило нехватки: корм первым → простая еда →
  /// (если [takeFromGoal]) из накоплений → «семья помогает». Баланс никогда
  /// не уходит в минус. Затем итоги недели и очки роста.
  WorldResult payBills({bool takeFromGoal = false});

  /// Снять из копилки в кошелёк заработка. Экран сначала показывает превью
  /// «было / станет» и спрашивает подтверждение (ТЗ 2.5.7.5).
  WorldResult withdrawFromGoal(int amount);
}
