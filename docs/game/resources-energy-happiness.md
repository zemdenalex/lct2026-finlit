---
id: "resources-energy-happiness"
title: "Три ресурса: 💰 ⚡ 😊 и формулы между ними"
status: "🟡"
depends_on: ["state-model", "content-contract"]
related: ["week-loop", "actions-living", "jobs-board", "bills-shortfall", "open-questions"]
tz: ["2.5.10.3", "3.4.7"]
content: ["economy.json → energy.base_per_week", "economy.json → energy.living_drain_per_action", "economy.json → energy.sleep", "economy.json → energy.exhausted", "economy.json → energy.snack", "economy.json → happiness.start", "economy.json → happiness.neutral", "economy.json → happiness.pay_mult", "economy.json → happiness.energy_cost_mult", "economy.json → happiness.weekly_decay", "economy.json → happiness.leisure_weekly_cap", "economy.json → happiness.goal_reached_bonus", "economy.json → food.options[].energy_now", "economy.json → homes.options[].energy_per_week", "economy.json → pets.happiness_total_cap"]
code: ["extend: app/finlit/lib/domain/ledger/ledger_fold.dart", "replace: app/finlit/lib/domain/models/pet.dart (PetMeters)"]
---

# Три ресурса 💰 ⚡ 😊

## Что это

| Ресурс | Откуда | Куда |
|---|---|---|
| 💰 деньги | карманные раз в неделю · смены | обязательное · хочу · цель · ⚡ (перекус) · 😊 (досуг, вещи) |
| ⚡ энергия | запас на неделю · сон · еда · дом | смены → 💰 · досуг → 😊 · каждый день «на жизнь» |
| 😊 счастье 0–100 | еда · досуг · питомцы · дом · сон · достигнутая цель | действия дешевле по ⚡ · смены приносят больше 💰 |

```
⚡ ── работа ──► 💰 ── покупки ──► ⚡ / 😊
⚡ ── досуг  ──► 😊 ── ⚡ дешевле, 💰 больше
```

Все три — derived из журнала (`LedgerFold`), см. [state-model](state-model.md). Заменяют
`PetMeters` Саши (сытость, чистота, настроение 0–10) — К12.

## Правила

Формулы ниже — **по файлу** `economy.json` (он главнее спеки для чисел и правил-параметров).
Где спека формулировала иначе — пометка ⚠ и строка в [open-questions](open-questions.md).

| Величина | Формула |
|---|---|
| ⚡ на неделю | `energy.base_per_week + homes.options[homeId].energy_per_week + food.options[домашнее меню].energy_now × невыбранные приёмы прошлой недели + (прошлая неделя закрыта «Спать» с бонусом ? energy.sleep.carry_next_week : 0)` + перки питомцев (`sleep_carry_delta`) |
| «На жизнь» | каждое действие = игровой день, −`energy.living_drain_per_action` сверх цены |
| Множитель ⚡-цены от 😊 | `clamp(1 − happiness.energy_cost_mult.per_point × (h − happiness.neutral), .min, .max)`; «на жизнь» не меняется |
| Множитель оплаты от 😊 | `clamp(1 + happiness.pay_mult.per_point × (h − happiness.neutral), .min, .max)` |
| 😊 | `clamp(happiness.min, happiness.max)`, старт `happiness.start` |
| Остывание 😊 в конце недели | `happiness.weekly_decay.base + happiness.weekly_decay.k × (h − neutral)`; выше 50 падает быстрее, ниже — тянется вверх |
| Недельное изменение 😊 | еда уровня недели + Σ `pets.roster[].happiness_per_week` накормленных (не больше `pets.happiness_total_cap`) + `homes.options[].happiness_per_week` + Σ досуг (не больше `happiness.leisure_weekly_cap`) + сон + `happiness.goal_reached_bonus` за купленную цель + одежда (`fade`) − остывание + (семья помогала ? `shortfall_rule.order[family_help].happiness` : 0) |
| Перекус | +`energy.snack.energy_now` ⚡ за `energy.snack.price`, не больше `energy.snack.max_per_week` |
| ⚡ дробная | внутри дробная, на экране полоса с шагом 0,5 (`energy._note`) |

⚠ Отличия от спеки: спека считала бонус только выше нейтрали (`k(h)` от 0 до 1), файл —
симметрично: ниже 50 оплата падает до `pay_mult.min`, ⚡-цена растёт до `energy_cost_mult.max`.
Спека: постоянное остывание; файл — зависит от 😊. Спека: ⚡ целые и `round half up`; файл: ⚡
дробная. Код следует файлу, до решения команды.

<details><summary>Формулы спеки в исходном виде (смысловые имена, до сверки с файлом)</summary>

| Величина | Как было в `spec-igry.md` §3.4 |
|---|---|
| ⚡ на неделю | `energyStart = energy.base + home[homeId].energyBonus + food[prevFoodTier].energyNextWeek + (prevEndedBySleep ? sleep.carryEnergy : 0)`, с ограничением `[energy.min, energy.max]` |
| Бонус от 😊 | `k(h) = clamp((h − happiness.neutral) / (100 − happiness.neutral), 0, 1)` — плавно, без ступенек |
| 😊 за неделю | `clamp(0, 100)`; `food[tier].happiness + Σ pet.happinessPerWeek (накормленные) + home.happinessPerWeek + Σ leisure + (sleep ? sleep.happiness : 0) + (goalReached ? goalReachedHappiness : 0) − happiness.weeklyDecay + (familyHelped ? shortfall_rule.family_help.happiness : 0)` |
| Счета недели | `food[chosenTier].price` + `Σ pet.upkeep` + `home[homeId].rent` |
| Сон | `carryEnergy = 1` (CONCEPT §4) |

</details>

Все суммы монет — целые. Округление монет — `pocket_money.rounding` (`nearest_coin`).

### Настроение и его причина

`Finni.mood = Resources.happiness`. `moodReason` — последняя запись с `happiness ≠ 0` → текст из
`copy.json` (ТЗ 2.5.10.3). Показывается по тапу на Финни и в итогах недели (S11). Всегда иконка +
лицо + число + текст, не только цвет (ТЗ 3.6.5).

## Приёмка

- [ ] Все формулы покрыты тестами с параметрами из JSON (ТЗ 3.4.7), чисел в тестах нет — только ключи.
- [ ] 😊 не выходит за 0–100; досуг и питомцы не превышают свои колпаки.
- [ ] Тап по Финни — причина настроения одной фразой (ТЗ 2.5.10.3).
- [ ] HUD показывает ⚡ полосой с шагом 0,5 и числом.

## Не делать

- Не хардкодить множители и колпаки.
- Не делать 😊 ступеньками — изменение плавное.
- Не показывать 😊 только цветом.

## Ссылки

- [state-model](state-model.md) · [week-loop](week-loop.md) · [actions-living](actions-living.md) · [jobs-board](jobs-board.md) · [bills-shortfall](bills-shortfall.md) · [open-questions](open-questions.md)
