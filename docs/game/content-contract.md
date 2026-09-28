---
id: "content-contract"
title: "Контракт контента: content/*.json, симулятор, замена старой схемы"
status: "🟡"
depends_on: []
related: ["state-model", "code-map-keep-replace", "events", "jobs-board", "open-questions"]
tz: ["2.5.14.1", "3.2.3", "2.5.8.4"]
content: ["economy.json", "jobs.json", "events.json", "sim/economy_sim.py", "README.md"]
code: ["replace: app/finlit/assets/content/economy.json", "затронут: app/finlit/lib/data/content_loader.dart", "extend: app/finlit/lib/domain/economy/economy_config.dart", "extend: app/finlit/test/content_valid_test.dart"]
---

# Контракт контента

## Что это

Все числа, id и тексты игры живут в трёх JSON-файлах в корне репозитория `content/`. Код читает
ключи и **не пишет чисел** (ТЗ 3.2.3, 2.5.14). Файлы ведёт отдельный агент — эта документация их
не правит. **Если имя ключа в узле и в файле расходится, прав файл.**

## Правила

| Файл | Что внутри | Главные ключи |
|---|---|---|
| `content/economy.json` | вся экономика | `pocket_money`, `week`, `energy`, `happiness`, `food`, `homes`, `pets`, `transport`, `clothing`, `leisure`, `jobs`, `shortfall_rule`, `growth`, `purchases_index` |
| `content/jobs.json` | содержание мини-игр, уровень 1 | `jobs.consultant`, `jobs.cashier`, `jobs.gardener`, `jobs.courier`, `jobs.programmer` |
| `content/events.json` | 11 событий недели | `_effects_schema`, `_rules`, `events[]`, `_flags` |
| `content/sim/economy_sim.py` | симулятор баланса: 10 недель × 4 стиля, проверка контента, 10 000 прогонов автомата | код выхода 1 при проблемах — можно ставить в CI |
| `content/README.md` | решения Дениса 26.09, правила симулятора, итоговая таблица | — |

- Ключи, начинающиеся с `_`, — комментарии. Игра и симулятор их пропускают, но читать их полезно:
  там смысл параметра.
- 🔴 **Оплата и ⚡ смен — только в `content/economy.json → jobs`.** `jobs.json` ссылается на те же id.
- События ссылаются на id из `economy.json` (досуг, одежда, профессии) и своей цены не имеют.
- Числа начинаются маленькими и растут: `pocket_money.index_curve` умножает всё из
  `pocket_money.indexed` (карманные, еда, жильё, корм, оплата смен, досуг, перекус). Разовые цели
  и одежда (`pocket_money.not_indexed`) не индексируются — поэтому со временем становятся ближе.

### Смысловые имена спеки → реальные ключи

`spec-igry.md` §3.4 писал параметры смысловыми именами («таблица — смысл, а не имена»). Узлы графа
используют реальные ключи. Словарь для тех, кто читает старую спеку:

| Смысловое имя в спеке | Ключ в `economy.json` |
|---|---|
| `pocketMoney` | `pocket_money.base` × `pocket_money.index_curve` |
| `energy.base`, `energy.min`, `energy.max` | `energy.base_per_week` (min / max в файле нет) |
| `energy.overheadPerAction` | `energy.living_drain_per_action` |
| `sleep.carryEnergy`, `sleep.happiness` | `energy.sleep.carry_next_week`, `energy.sleep.happiness` (+ `min_left_for_bonus`) |
| `happiness.start`, `.neutral`, `.weeklyDecay` | `happiness.start`, `happiness.neutral`, `happiness.weekly_decay.{base,k}` |
| `happiness.payBonusMax`, `.energyDiscountMax` | `happiness.pay_mult`, `happiness.energy_cost_mult` (`per_point`, `min`, `max`) |
| `food.{simple,normal,tasty}.{price,happiness,energyNextWeek}` | `food.options[]` (`food_simple`, `food_regular`, `food_tasty`; `energy_next_week`) |
| `home.{id}.{price,rent,energyBonus,happinessPerWeek}` | `homes.options[]` (`price`, `weekly_cost`, `energy_per_week`, `happiness_per_week`); старт `homes.start` |
| `transport.price`, `transport.energyDiscount` | `transport.price`, `transport.effects[shift_energy_delta]` |
| `shortfall_rule.*`, `family_help.happiness` | `shortfall_rule.order[]`, шаг `family_help` → `happiness` |
| `jobs.perWeekMax` | `week.max_shifts_per_week` + `week.max_shifts_per_job_per_week` |
| `jobs.{id}.basePay`, `jobs.{id}.energyCost` | `jobs.{id}.pay` / `energy` или `jobs.{id}.tiers[]` |
| `leisure.{park,cinema,cafe,petPlay}.{energy,price,happiness}` | `leisure.options[]` (`park`, `cinema`, `cafe`, `pet_play`) |
| `goalReachedHappiness` | `happiness.goal_reached_bonus` |
| `snack.{price,energy}` | `energy.snack.{price,energy_now,max_per_week}` |
| `planTolerance`, `wishThreshold` | переносятся из старого файла (`keep`) |
| `growth.*` | `growth.points`, `growth.stages[]`, `growth.saved_regularly_min_share` |
| `features.courierParcelCheck` | ⚠ нет в файле — [open-questions](open-questions.md) |
| `parentBonus.amount`, `parentBonusCap` | не нужны: К4 решён 28.09 — бонус не монетами, а +1 смена на неделю (в коде) |
| `item.happiness`, `pet.upkeep`, `pet.happinessPerWeek` | `clothing.items[].fade`, `pets.roster[].food_per_week`, `.happiness_per_week` |

### Замена старой схемы (К13 закрыт)

🔴 Новая схема заменяет `app/finlit/assets/content/economy.json` (схема Саши: `pocketMoney`,
`decay`, `trust`…). При сборке файлы из `content/` копируются в `app/finlit/assets/content/`,
старый `economy.json` удаляется. Из него переносятся **только** `planTolerance`, `wishThreshold`
и тексты `unexpectedEvents` (кандидаты в `events.json`, решает владелец файла).

Остальные файлы Саши в `assets/content/` (`copy.json`, `glossary.json`, `goals.json`,
`catalog.json`, `tasks/*.json`) — см. [code-map-keep-replace](code-map-keep-replace.md).

### Как запустить симулятор

```
python content/sim/economy_sim.py              # 10 недель + проверка автомата
python content/sim/economy_sim.py --weeks 5    # демо-горизонт
python content/sim/economy_sim.py --verbose    # журнал каждой недели
```

Нужен только Python 3.10+. Упрощения симулятора: события в прогон не входят (проверяются схема,
ссылки, метки); мини-игры считаются пройденными; в нехватке каждый стиль берёт из копилки.
Поля `recurring` и условия по меткам (`_flags`) исполняет **код игры**, не симулятор.

## Данные/JSON

Код добавляет к загрузчику схему новых файлов. `content_valid_test` проверяет:
схему каждого файла, что каждый id-ссылка из `events.json` существует в `economy.json`, у
каждого лабиринта курьера есть путь (BFS), у каждой метки из `_flags` есть читатель.

## Приёмка

- [ ] В `lib/` нет чисел экономики и строк контента (поиском; ТЗ 3.2.3).
- [ ] Новое событие или уровень добавляется правкой JSON, `content_valid_test` зелёный, код не меняется (ТЗ 2.5.14.1).
- [ ] Старый `assets/content/economy.json` удалён, `planTolerance` и `wishThreshold` читаются из нового места.
- [ ] Числа в пределах `scale`, фразы 1–2 предложения (ТЗ 2.5.8.4; ревью текстов).
- [ ] `python content/sim/economy_sim.py` — «Проблем баланса не найдено».

## Не делать

- Не держать две модели экономики одновременно (старую `trust`-схему и новую) — обновить всё, что читает старую.
- Не править `content/*.json` из задачи по коду: нужна правка — написать владельцу файла.
- Не копировать JSON-блоки из `spec-igry.md` как схему: они помечены «иллюстрация».

## Ссылки

- [state-model](state-model.md) · [code-map-keep-replace](code-map-keep-replace.md) · [events](events.md) · [jobs-board](jobs-board.md) · [open-questions](open-questions.md)
