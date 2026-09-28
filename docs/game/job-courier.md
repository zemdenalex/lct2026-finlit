---
id: "job-courier"
title: "Мини-игра: курьер (заказ → проверка посылки → лабиринт), после транспорта"
status: "🟡"
depends_on: ["jobs-board", "goals-savings"]
related: ["demo-mode", "content-contract", "open-questions"]
tz: ["2.5.8.3"]
content: ["jobs.json → jobs.courier.orders[]", "jobs.json → jobs.courier.walls", "jobs.json → jobs.courier.orders[].map", "jobs.json → jobs.courier.wrong_turn_rule", "economy.json → jobs.courier.tiers[]", "economy.json → jobs.courier.unlocked_by", "economy.json → transport.effects[]"]
code: ["new: экран мини-игры в app/finlit/lib/features/", "extend: app/finlit/test/content_valid_test.dart (BFS путь в лабиринте)"]
---

# Курьер 🟢 к 29.09 (К5 закрыт), с проверкой посылки

## Что это

Открывается записью `transportBought` (`economy.json → jobs.courier.unlocked_by: transport`). Все три
вида транспорта стоят одинаково и открывают профессию на равных; отличаются видом и анимацией.
В демо-режиме курьер открыт сразу. Учит: дальше и сложнее — дороже (**в этих заказах**).

## Правила

| Шаг | Правило |
|---|---|
| 1 | Три заказа: ближний / через район / дальний (`orders[].id`: `near`, `district`, `far`), оплата видна до выбора — `economy.json → jobs.courier.tiers[]` по полю `tier` |
| 2 | Проверка посылки (флаг `features.courierParcelCheck`, по умолчанию включён): карточка заказа (`order_card`: куда, что, особое) → выбрать одну из 3 посылок (`parcels[]`); неверно — объяснение (`parcels[].why`), выбрать заново |
| 3 | Лабиринт на сетке: движение на соседнюю клетку тапом или свайпом, «шаг назад» без ограничений. Карта — `orders[].map`, стены — буквы из `walls` (дома, парк, забор, дорожные работы). Тупик — `wrong_turn_rule`. Таймера нет |
| 4 | Дошёл до дома клиента → оплата → S7r |

| Сложность | Карта | Особенности (`orders[]`) |
|---|---|---|
| Лёгкая | 5×5 | `dead_ends`, `obstacles` — мало |
| Средняя | 7×7 | несколько тупиков, одно препятствие |
| Высокая | 9×9 | перекрытия, длинный путь |

- ⚡-цена — до скидки транспорта; скидка `transport.effects[shift_energy_delta]`, не ниже `min_cost`.
- `time_hint_sec` в файле — только ориентир для людей; таймера в игре нет, оплата не зависит от времени.
- Формулировка урока — только точная: «**в этих заказах** более дальняя доставка оплачивается выше».

⚠ Флаг `features.courierParcelCheck` есть в спеке, в `economy.json` ключа `features` нет. 🔴
[open-questions](open-questions.md).
⚠ Лабиринт: в файле только размер `maze: [w, h]` + `dead_ends` + `obstacles`, **стен нет**. Спека
показывала явные стены. Генерировать ли лабиринт кодом (с seed) или добавить стены в файл — 🔴
open-questions. В любом случае: у каждого лабиринта путь от старта до цели существует (BFS в
`content_valid_test` или в генераторе).

## Данные/JSON

```json
{ "id": "near", "tier": "near", "title": "…", "maze": [5, 5], "dead_ends": 1, "obstacles": 0,
  "time_hint_sec": [30, 45], "order_card": { "to": "…", "what": "…", "special": "…" },
  "parcels": [ { "id": "p1", "label": "…", "correct": true },
               { "id": "p2", "label": "…", "correct": false, "why": "…" } ] }
```

## Приёмка

- [ ] До покупки транспорта карточка курьера закрыта с условием «нужен транспорт»; после — открыта.
- [ ] Можно выбрать неверную посылку и получить объяснение (2.5.8.3).
- [ ] «Шаг назад» без ограничений; тупик ничего не отнимает.
- [ ] Путь существует в каждом лабиринте (тест).
- [ ] Оплата видна до выбора заказа и не меняется.

## Не делать

- Не вводить таймер и штраф за время.
- Не формулировать урок как универсальное правило.
- Не делать несколько доставок и особые посылки (после 29.09).

## Ссылки

- [jobs-board](jobs-board.md) · [goals-savings](goals-savings.md) · [demo-mode](demo-mode.md) · [content-contract](content-contract.md) · [open-questions](open-questions.md)
