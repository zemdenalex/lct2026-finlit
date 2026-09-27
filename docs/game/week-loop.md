---
id: "week-loop"
title: "Игровая неделя: state machine onboarding → weekStart → planning → living → review"
status: "🟡"
depends_on: ["state-model"]
related: ["actions-living", "money-envelopes-wallet", "bills-shortfall", "resources-energy-happiness", "onboarding", "screens-other"]
tz: ["2.5.4.2", "2.5.5.1", "2.5.5.3", "3.4.7"]
content: ["economy.json → week.required_charged_at", "economy.json → week.max_shifts_per_week", "economy.json → week.max_shifts_per_job_per_week", "economy.json → energy.base_per_week", "economy.json → energy.sleep", "economy.json → energy.exhausted"]
code: ["extend: app/finlit/lib/domain/game.dart", "keep: app/finlit/lib/domain/economy/period_rules.dart", "extend: app/finlit/lib/domain/demo_autopilot.dart"]
---

# Игровая неделя — state machine

## Что это

**Неделя — это запас энергии, а не календарь** (CONCEPT §4). ⚡ кончилась или ребёнок нажал
«Спать» — начинается новая неделя. Пока ребёнок не действует, ничего не происходит (`keep`,
решение 15.09). Сейчас в коде `enum PeriodPhase { planning, living, closing }` в `game.dart` —
расширяем до состояний ниже.

## Правила

```
onboarding ─► weekStart ─► planning ─► living ─┬─ ⚡ = 0 ───────────┐
                  ▲                             └─ «Спать» (подтв.) ─┤
                  └──────────────── review ◄─────────────────────────┘
```

| Состояние | Вход | Что происходит | Выход |
|---|---|---|---|
| `onboarding` | первый запуск или сброс | S0 ([onboarding](onboarding.md)). 🔴 Шаг 5 онбординга **и есть** `weekStart` + `planning` недели 1 (карманные начисляются здесь один раз); шаг 6 — выбор цели. Отложенное в ЦЕЛЬ до выбора цели копится и засчитывается в выбранную | выбрана первая цель → `living` недели 1 |
| `weekStart` | начало недели 2+ | записи: `pocketMoney` (в `unallocated`), `weekStarted` (⚡ = `energyStart`, счета недели), `eventShown` (события недели). Защита от двойного начисления — `keep` `pocketMoneyReceived` | сразу `planning` |
| `planning` | — | S3: раскладка карманных по НУЖНО / ХОЧУ / ЦЕЛЬ. Сумма ≤ доступного, остаток виден, план меняется до подтверждения (ТЗ 2.5.5) | «Подтвердить» → `planConfirmed` → `living` |
| `living` | план подтверждён | любые действия из [actions-living](actions-living.md) в любом порядке | ⚡ ≤ 0 после действия → `energyOut` → `review`; «Спать» + подтверждение → `sleep` → `review` |
| `review` | конец недели | счета и правило нехватки ([bills-shortfall](bills-shortfall.md)), затем S11: план против факта, очки роста, 😊 с причинами, стадия, следующий шаг. Запись `periodClosed` | «Новая неделя» → `weekStart(n+1)` |

- Пока план не подтверждён, в `living` не пускаем: работа, покупки и досуг показывают «Сначала план
  недели» с кнопкой к S3. Смотреть город и комнату можно.
- `review` показывается один раз и потом доступен из истории (`keep`: `outcomeOfPeriod`
  пересчитывает итог).
- Конец по ⚡: `economy.json → week._note` — неделя кончается, когда ⚡ **не хватает ни на одно
  действие** (формулировка файла шире, чем «⚡ = 0»; см. [open-questions](open-questions.md)).
- Конец по ⚡ = 0 — мягкий экран «Финни устал и лёг спать» → итоги. Не наказание, нет бонуса сна.
  ⚠ Файл даёт `energy.exhausted.happiness` (отрицательное) — расхождение со спекой, в open-questions.
- «Спать» раньше: бонус (`energy.sleep.happiness`, `energy.sleep.carry_next_week` к следующей
  неделе) даётся, только если осталось не меньше `energy.sleep.min_left_for_bonus`.
- «Спать» при нехватке денег на обязательное — Финни предупреждает и предлагает смену
  (`shortfall_rule.warn_before_early_sleep`); решает ребёнок, это не блокировка.

## Данные/JSON

```dart
class Week {
  int no; WeekPhase phase; Plan? plan; int energyStart;
  List<Bill> bills; List<String> eventIds; int jobsDone;
  WeekEnd? endedBy;          // energyOut | sleep
}
class Plan { int need; int want; int goal; }                     // keep: `Allocation`
class Bill { String id; BillKind kind; int amount; bool paid; }  // kind: food | petFood | rent
```

Счета списываются **в конце недели** (`week.required_charged_at = week_end`): в течение недели
сумма зарезервирована в НУЖНО и видна ребёнку.

## Приёмка

- [ ] Неделя без подтверждённого плана не начинается (ТЗ 2.5.5.1).
- [ ] Начало недели → +карманные в истории; смена → +оплата (ТЗ 2.5.4.2).
- [ ] Двойного начисления карманных нет при перезапуске на `weekStart`.
- [ ] Неделя закрывается и по ⚡, и по «Спать»; `review` доступен из истории.
- [ ] Тесты state machine: все переходы из таблицы, запрет `living` без плана (ТЗ 3.4.7).

## Не делать

- Никакой привязки к календарю, таймеров, «следующая неделя через 7 дней».
- Не закрывать неделю молча — всегда через экран итогов.

## Ссылки

- [state-model](state-model.md) · [actions-living](actions-living.md) · [money-envelopes-wallet](money-envelopes-wallet.md) · [bills-shortfall](bills-shortfall.md) · [resources-energy-happiness](resources-energy-happiness.md) · [onboarding](onboarding.md) · [screens-other](screens-other.md)
