---
id: "events"
title: "События недели: ситуация с выбором и последствиями (темы планирование и сбережения)"
status: "🟡"
depends_on: ["actions-living", "money-envelopes-wallet"]
related: ["slot-machine-sim", "jobs-board", "screen-city-iso", "screen-home-room", "adult-section", "demo-mode", "content-contract", "open-questions"]
tz: ["2.5.8.1", "2.5.8.2", "2.5.8.3", "2.5.8.4", "2.6.tasks"]
content: ["events.json → events[]", "events.json → _effects_schema", "events.json → _rules", "events.json → _flags"]
code: ["extend: app/finlit/lib/domain/economy/economy_config.dart (unexpectedEvents → events.json)", "new: экран события S10 в app/finlit/lib/features/", "затронут: app/finlit/test/domain/unexpected_events_test.dart"]
---

# События недели

## Что это

Закрывают темы ТЗ «планирование бюджета» и «сбережения» (CONCEPT §7a). Это ситуация с выбором и
последствиями, а не тест с одним ответом (ТЗ 2.5.8.2). 1–2 события в неделю. Появляются маркером
«!» на здании города и карточкой «Сейчас» на главном; на экране «Задания» — сверху, открываются сразу.

## Правила

| Правило | Значение |
|---|---|
| Частота | `_rules.frequency`: 1–2 в неделю; одно и то же событие не чаще раза в 4 недели |
| Когда появляется | по `events[].conditions` (`min_week`, `has_pet`, `no_transport`, `savings_min_share_of_goal`, `energy_min`/`energy_max`, `flag_any`) |
| Детерминизм | спека: **по расписанию, не случайно** (`keep` довод решения 23.09: предсказуемость проверяется тестом и одинакова у эксперта и ребёнка). Файл задаёт условия и частоту, но не порядок выбора среди подходящих — 🔴 [open-questions](open-questions.md) |
| Недоступный вариант | `_rules.affordability`: вариант, на который не хватает денег или ⚡, показан, но неактивен — Финни говорит, чего и сколько не хватает (ТЗ 2.5.6.4). В каждом событии есть вариант без трат денег |
| Эффекты | только из `_effects_schema`: `money_pocket_x`, `savings_pocket_x`, `required_extra_pocket_x`, `happiness`, `energy`, `energy_next_week`, `goal_discount`, `flag`, `leisure`, `buy`, `shift`, `recurring`, `simulation` |
| Суммы | относительно карманных этой недели (`*_pocket_x`) — поэтому растут вместе с индексом |
| Ссылки | `leisure`, `buy`, `shift` — id из `economy.json`; цена, ⚡ и 😊 берутся оттуда, у события своей цены нет |
| Метки | `flag` пишется в журнал; у каждой метки есть читатель (`_flags`: подсказка плана, продолжение события, раздел взрослого) |
| `recurring` | эффект повторяется в начале следующих N недель — исполняет код игры |
| Объяснение | `options[].finni` показывается **после любого выбора** (ТЗ 2.5.8.3), голос Финни; `next_step` — что дальше |
| Демо | `_rules.demo`: все события доступны сразу, условия можно пропустить (ТЗ 2.5.8.5) |
| Записи | `eventShown` при показе, `eventChoice{eventId, choiceId}` + денежные записи при выборе |
| Доход | событие-доход — ребёнок выбирает: в `free` или в ЦЕЛЬ |

### Набор к 29.09 — 11 событий (`events.json → events[].id`)

| Тема (`topic`) | id |
|---|---|
| `planning` (в ТЗ — «планирование бюджета») | `cinema_vs_pet_food` · `backpack_broke` · `friend_birthday` → `friend_birthday_day` · `want_cafe_empty_want` · `tired_but_good_shift` · `clothes_sale` |
| `savings` | `bike_sale_today` · `grandma_gift` · `slot_machine_sim` · `piggy_challenge` |

Вместе с консультантом и кассиром выходит ≥ 6 заданий по 3 темам (ТЗ 2.6). Спека писала
`vending_machine` и `cinema_vs_petfood` — в файле `slot_machine_sim` и `cinema_vs_pet_food`.
Тексты непредвиденных событий Саши (`rain`, `lamp`, `mitten`) — кандидаты в `events.json`, решает
владелец файла. Задания-квизы Саши «Финни ошибается», «подарили монетки», «успеть к празднику» —
кандидаты в события (К7).

## Данные/JSON

```json
{ "id": "cinema_vs_pet_food", "topic": "planning", "conditions": { "has_pet": true, "min_week": 2 },
  "title": "…", "situation": "…",
  "options": [ { "id": "go", "label": "…", "effects": { "leisure": "cinema" },
                 "finni": "… {nick} …", "next_step": "…" } ] }
```

Поля спеки `tone` (`good` / `ok` / `risky`), `building`, `schedule`, `requires`, `cost` в файле
отсутствуют. `tone` в спеке нужен для раздела взрослого («пройденные темы») и **ребёнку не
показывается**; `building` — для маркера «!» на карте. Оба — 🔴 open-questions.

## Экраны/UX

**S10 Событие** (`new`): текст, 2–3 варианта с ценой, после выбора — последствие и объяснение Финни.
Реплика 1–2 фразы, «мы», на «ты», без морали.

## Приёмка

- [ ] Событие меняет деньги, ⚡ или 😊 и влияет на следующие недели (счёт, цель, метка) (2.5.8.2).
- [ ] После **любого** выбора есть объяснение (2.5.8.3).
- [ ] Недоступный вариант подписан, чего не хватает; бесплатный вариант есть всегда.
- [ ] ≥ 4 события на планирование и сбережения: пройти верный и неверный вариант (ТЗ 2.6).
- [ ] Новое событие добавляется только JSON (ТЗ 2.5.14.1), `content_valid_test` проверяет ссылки и метки.
- [ ] Прогон одной и той же последовательности действий даёт одни и те же события (тест).

## Не делать

- Не показывать ребёнку оценку выбора.
- Не писать цены досуга / одежды / смен в событии.
- Не выбирать события случайно: спека — «по расписанию, не случайно» (решение 23.09); правило порядка среди подходящих — Р3 в [open-questions](open-questions.md).

## Ссылки

- [slot-machine-sim](slot-machine-sim.md) · [jobs-board](jobs-board.md) · [screen-city-iso](screen-city-iso.md) · [screen-home-room](screen-home-room.md) · [adult-section](adult-section.md) · [demo-mode](demo-mode.md) · [content-contract](content-contract.md) · [open-questions](open-questions.md)
