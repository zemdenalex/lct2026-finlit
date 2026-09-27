---
id: "goals-savings"
title: "Цели и накопления: конверт ЦЕЛЬ, копилка S9, срок, снятие с превью"
status: "🟢"
depends_on: ["money-envelopes-wallet"]
related: ["pets", "jobs-board", "bills-shortfall", "screen-home-room", "onboarding", "job-courier"]
tz: ["2.5.7.1", "2.5.7.2", "2.5.7.3", "2.5.7.4", "2.5.7.5", "3.6.8", "2.6.goals", "A.8"]
content: ["economy.json → pets.roster[].price", "economy.json → transport.price", "economy.json → transport.options[]", "economy.json → transport.effects[]", "economy.json → homes.options[].price", "economy.json → homes.options[].is_goal", "economy.json → happiness.goal_reached_bonus", "economy.json → purchases_index.goals"]
code: ["extend: app/finlit/lib/features/savings/savings_screen.dart", "keep: app/finlit/lib/domain/economy/savings_rules.dart (forecast, previewWithdraw)", "extend: app/finlit/assets/content/goals.json", "затронут: app/finlit/lib/domain/custom_goal.dart"]
---

# Цели и накопления

## Что это

Одна активная цель (`Profile.activeGoalId`), первую выбирает ребёнок (шаг 6 онбординга). Конверт
ЦЕЛЬ = накоплено. Цель покупается целиком из ЦЕЛИ, когда накоплено ≥ цены.

## Правила

| Цель | Ключи | Что даёт |
|---|---|---|
| 5 питомцев | `pets.roster[]` (`tier: demo`) | 😊, перк, коллекция — [pets](pets.md) |
| Транспорт: велосипед, самокат, скейт | одна цена `transport.price`; `transport.options[]` | открывает курьера (`unlocks_job`) и удешевляет смены (`shift_energy_delta`, `min_cost`). Различаются только видом и анимацией |
| Дом получше | `homes.options[]` с `is_goal: true` | больше ⚡ и 😊 в неделю, но выше плата — урок стоимости владения. Со стадией не связан |

Всего целей в файле 8 (`purchases_index.goals`) — минимум ТЗ ≥ 3 закрыт.

| Как пополнить | Запись |
|---|---|
| План недели кладёт в ЦЕЛЬ | `planConfirmed` |
| Ползунок «на цель» после смены | `goalSliderDeposit` — [jobs-board](jobs-board.md) |
| «Отложить из кошелька» в S9 | `savingsDeposit` |
| Событие-доход, выбор «в цель» | `eventChoice` — [events](events.md) |

| Величина | Правило |
|---|---|
| Срок до цели | `keep` `SavingsRules.forecast`: остаток / средний взнос за последние 3 недели с взносом, **включая ползунок** (ТЗ 2.5.7.4). До первого взноса — объяснение вместо срока |
| Снятие | `keep` `SavingsRules.previewWithdraw`: до подтверждения «было / станет» и новый срок → отдельное подтверждение (ТЗ 2.5.7.5); запись `savingsWithdraw` |
| Покупка цели | с подтверждением (ТЗ 3.6.8); `goalFulfilled` + `petBought` / `transportBought` / `homeBought`; +`happiness.goal_reached_bonus` |
| Смена цели | в S9, накопленное остаётся в ЦЕЛИ |
| До выбора первой цели | отложенное в ЦЕЛЬ копится и засчитывается в выбранную |

## Экраны/UX

**S9 Копилка** (`extend` `savings_screen`): список целей (питомцы, транспорт, дом), активная цель,
накоплено / остаток / срок, «отложить из кошелька», «снять» (с превью). Выбор: сменить цель,
отложить, снять.
**Главный**: карточка цели — цена · накоплено · осталось · срок ([screen-home-room](screen-home-room.md)).
Образец степпера — `coin_stepper.dart`.

## Приёмка

- [ ] S9: ≥ 3 цели с ценой (питомцы, транспорт, дом) (2.5.7.1).
- [ ] S9 и главный: цена, накоплено, осталось (2.5.7.2).
- [ ] План кладёт в ЦЕЛЬ; ползунок после смены кладёт в ЦЕЛЬ (2.5.7.3).
- [ ] Срок = остаток / средний взнос за 3 недели; до первого взноса — объяснение (2.5.7.4).
- [ ] «Снять» → превью «было / станет» и новый срок → отдельное подтверждение (2.5.7.5).
- [ ] Покупка цели — с подтверждением (3.6.8).
- [ ] Выбор цели, пополнение, прогресс — для каждой из 3 групп (ТЗ 2.6).

## Не делать

- Не выбирать первую цель за ребёнка (кроме демо-профиля).
- Не делать разные цены трём видам транспорта.
- Не связывать дом со стадией роста.

## Ссылки

- [money-envelopes-wallet](money-envelopes-wallet.md) · [pets](pets.md) · [jobs-board](jobs-board.md) · [bills-shortfall](bills-shortfall.md) · [screen-home-room](screen-home-room.md) · [onboarding](onboarding.md) · [job-courier](job-courier.md)
