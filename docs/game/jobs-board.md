---
id: "jobs-board"
title: "Работа: доска «Требуется…», общий контракт мини-игры, оплата, ползунок «на цель»"
status: "🟡"
depends_on: ["actions-living", "resources-energy-happiness", "money-envelopes-wallet"]
related: ["job-consultant", "job-cashier", "job-gardener", "job-courier", "job-programmer", "goals-savings", "events", "demo-mode"]
tz: ["2.5.4.2", "2.5.4.3", "2.5.7.3", "2.5.8.3", "2.5.8.4", "2.5.9.3", "2.5.14.1"]
content: ["economy.json → jobs", "economy.json → week.max_shifts_per_week", "economy.json → week.max_shifts_per_job_per_week", "economy.json → happiness.pay_mult", "economy.json → happiness.energy_cost_mult", "economy.json → transport.effects[shift_energy_delta]", "economy.json → pets.roster[].perk (pay_mult)", "jobs.json → jobs"]
code: ["new: доска работ S6 и результат смены S7r в app/finlit/lib/features/", "new: Game.completeJob(jobId) в app/finlit/lib/domain/game.dart", "keep: app/finlit/lib/features/savings/coin_stepper.dart (образец ползунка)", "keep: app/finlit/lib/domain/models/task.dart (идея GameTask.forWeek)"]
---

# Работа: доска и общий контракт

## Что это

Доска «Требуется…» в доме работы (из города) = экран «Задания» (с главного). Пять профессий по
одному уровню к 29.09. Оплата известна до начала, ошибку можно исправить, накопленное не отнимается.
После смены — **ползунок «на цель»** со стартом 0.

## Правила

```
Доска (S6): карточка с зафиксированной оплатой и ⚡
  → бриф: заказ, «заплатят N»
  → игра: ошибку можно исправить, таймера оплаты нет
  → проверка: неверно → объяснение причины → исправить; верно → объяснение
  → оплата: jobPayout (+N в free), −⚡ только сейчас
  → S7r: ползунок «на цель»
```

| Правило | Значение |
|---|---|
| Когда списывается ⚡ | **при оплате**. Вышел из игры до конца — ничего не потрачено и ничего не заплачено |
| Накопленное | никогда не отнимается (командный документ) |
| Ошибочный вариант | ребёнок может отправить неверный ответ и получить объяснение (ТЗ 2.5.8.3, 2.6); объяснение **для каждого** неверного выбора, не одно «неправильно» |
| Оплата | `economy.json → jobs.{id}.pay` или `jobs.{id}.tiers[].pay` (курьер, программист) |
| ⚡-цена | `jobs.{id}.energy` / `tiers[].energy` × множитель от 😊 (`happiness.energy_cost_mult`), минус скидка транспорта (`transport.effects[shift_energy_delta]`, не ниже `min_cost`), плюс `energy.living_drain_per_action` |
| Множитель оплаты | `happiness.pay_mult` × перки (`pets.roster[].perk.type = pay_mult` для своей профессии) |
| Фиксация оплаты | 🔴 считается **при показе карточки** и фиксируется в `jobStarted.args.pay`; время и ошибки её не меняют |
| Лимит | не больше `week.max_shifts_per_week` всего и `week.max_shifts_per_job_per_week` на профессию; сверх лимита карточки неактивны: «На этой неделе смен больше нет» |
| Уровни | в `content/jobs.json`; новый уровень — новый объект в JSON, без кода (ТЗ 2.5.14). По кругу по неделям (`keep` идея `GameTask.forWeek`) — только наборы консультанта (`sets`) и покупки кассира (`purchases`). Курьер: три заказа сразу, на выбор. Программист: как выбирать задачу — 🔴 Р11 |
| Демо | автопилот делает смену через доменный `Game.completeJob(jobId)` — те же `jobStarted` / `jobPayout`, ползунок = 0 |

Формулы спеки в исходном виде (имена смысловые; ключи — в строках выше; порядок операций — 🔴 Р7/Р10 в open-questions):
`jobEnergy = max(1, round((job.energyCost − transport.energyDiscount) × (1 − happiness.energyDiscountMax × k(h)))) + energy.overheadPerAction` ·
`jobPay = round(job.basePay × (1 + happiness.payBonusMax × k(h)) × Π perk.payMultiplier[jobId])`.
Варианты уровня: в спеке `variants`, в файле — `sets`, `purchases`, `orders`, `tasks`.

| Профессия | Открыта | Тема ТЗ | Узел |
|---|---|---|---|
| Продавец-консультант | со старта | платежи и покупки | [job-consultant](job-consultant.md) |
| Кассир | со старта | платежи и покупки | [job-cashier](job-cashier.md) |
| Садовник | со старта | — (отдых от счёта) | [job-gardener](job-gardener.md) |
| Курьер | после транспорта (`unlocked_by: transport`) | — | [job-courier](job-courier.md) |
| Программист | со старта | — | [job-programmer](job-programmer.md) |

### Ползунок «на цель» (S7r)

Минимум 0, максимум вся оплата, **старт с 0**, шаг 1 монета. Всегда видны «На цель: x» и «Останется
в кошельке: N − x». Подтверждение отдельной кнопкой. Нет активной цели — ползунка нет: «Выбери
цель в Копилке — и сможешь откладывать с заработка». Записи: `jobPayout(free +N)`,
`goalSliderDeposit(free −x, goal +x)`.

## Экраны/UX

| # | Экран | Что видно | Выбор |
|---|---|---|---|
| S6 | «Задания» = Дом работы | сверху — события недели, ждущие выбора (открываются сразу, без похода в город); ниже доска: оплата (зафиксирована), ⚡-цена, чему учит. Закрытые — с условием («нужен транспорт»). Счётчик «смен осталось» | какую смену взять или не брать |
| S7 | Мини-игра | см. узел профессии | ходы |
| S7r | Результат смены | +N (источник: профессия), активная цель с прогрессом, ползунок | сколько на цель |

## Приёмка

- [ ] Оплата на карточке = оплата после игры, независимо от времени и ошибок.
- [ ] Выход из игры до конца — ни ⚡, ни монет не изменилось.
- [ ] Лимит смен работает (тест), сверх лимита карточки неактивны с подписью.
- [ ] Ползунок стартует с 0; без цели — подсказка вместо ползунка.
- [ ] После любой проверки в мини-игре есть объяснение (2.5.8.3).
- [ ] В истории у оплаты источник — профессия и число (2.5.4.3).

## Не делать

- Не уменьшать оплату за время или ошибки; не делать таймер оплаты.
- Не хранить оплату и ⚡ в `jobs.json`.
- Не выставлять ползунок по умолчанию на «всё в цель».

## Ссылки

- [actions-living](actions-living.md) · [goals-savings](goals-savings.md) · [events](events.md) · [demo-mode](demo-mode.md) · [job-consultant](job-consultant.md) · [job-cashier](job-cashier.md) · [job-gardener](job-gardener.md) · [job-courier](job-courier.md) · [job-programmer](job-programmer.md)
