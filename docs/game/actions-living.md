---
id: "actions-living"
title: "Действия в living: что стоит ⚡, 💰, 😊 и какие записи пишет"
status: "🟡"
depends_on: ["week-loop", "resources-energy-happiness"]
related: ["jobs-board", "leisure", "pets", "shop-purchases", "goals-savings", "events", "money-envelopes-wallet"]
tz: ["2.5.9.1", "2.5.9.2"]
content: ["economy.json → energy.living_drain_per_action", "economy.json → energy.snack", "economy.json → leisure.options[]", "economy.json → pets.daily_touch_happiness", "economy.json → happiness.goal_reached_bonus", "economy.json → energy.sleep"]
code: ["keep: app/finlit/lib/domain/game.dart (ActionResult)", "keep: app/finlit/lib/app_state.dart (act)", "keep: app/finlit/lib/core/feel.dart"]
---

# Действия в `living`

## Что это

Каталог всех действий ребёнка внутри недели. Каждое действие — одна или несколько записей журнала
и `ActionResult{title, text, nextStep}` (`keep`): что изменилось, почему и что дальше
(ТЗ 2.5.9.1–2). Порядок действий свободный.

## Правила

| Действие | ⚡ | 💰 | 😊 | Записи | Узел |
|---|---|---|---|---|---|
| Смена на работе | −`jobEnergy(job)` | +`jobPay(job)` в `free` | — | `jobStarted`, `jobPayout`, `goalSliderDeposit` | [jobs-board](jobs-board.md) |
| Досуг: парк | −`leisure.options[park].energy` | 0 | +`…happiness` | `leisure` | [leisure](leisure.md) |
| Досуг: кино или кафе | −`…energy` | −`…price` из ХОЧУ | +`…happiness` | `leisure`, `purchase` | [leisure](leisure.md) |
| Игра с питомцем (в комнате) | −`leisure.options[pet_play].energy` | 0 | +`…happiness` | `leisure` | [leisure](leisure.md) |
| Выбрать еду недели (простая / обычная / вкусная) | 0 | резерв в НУЖНО | по уровню еды | — (списание в конце недели, `billPaid`) | [bills-shortfall](bills-shortfall.md) |
| Тап по активному питомцу | 0 | 0 | +`pets.daily_touch_happiness` только за **первый тап в игровой день** | `petTapHappiness` (только при начислении) | [pets](pets.md) |
| Сменить активного питомца | 0 | 0 | — | `activePetChanged` | [pets](pets.md) |
| Купить товар или одежду | 0 | −цена | +😊 вещи (`clothing.items[].fade`) | `purchase`, `itemOwned` | [shop-purchases](shop-purchases.md) |
| Купить цель | 0 | −цена из ЦЕЛИ | +`happiness.goal_reached_bonus` | `goalFulfilled`, `petBought` / `transportBought` / `homeBought` | [goals-savings](goals-savings.md) |
| Переложить между конвертами | 0 | 0 | — | `envelopeMove` (`keep`) | [money-envelopes-wallet](money-envelopes-wallet.md) |
| Отложить в ЦЕЛЬ / снять | 0 | 0 | — | `savingsDeposit` / `savingsWithdraw` (снятие с подтверждением, `keep`) | [goals-savings](goals-savings.md) |
| Выбор в событии | по выбору | по выбору | по выбору | `eventChoice` | [events](events.md) |
| Перекус (разовая еда) | +`energy.snack.energy_now` | −`energy.snack.price` | — | `purchase` | этот узел |
| «Спать» | — | — | +`energy.sleep.happiness` | `sleep`; +`energy.sleep.carry_next_week` к следующей неделе | [week-loop](week-loop.md) |

- **«Каждый день понемногу на жизнь»** (CONCEPT §3): каждое действие = игровой день и сверх своей
  цены съедает `energy.living_drain_per_action` ⚡. Какие действия считаются «днём» (все из
  таблицы или только смены и досуг) — в файле: «каждое действие»; в README контента: «смена или
  досуг». 🔴 Уточнить — [open-questions](open-questions.md).
- Перекус ограничен `energy.snack.max_per_week`.
- Тап по питомцу: питомец реагирует на **каждый** тап (анимация + короткая реплика о себе), 😊 —
  только первый за игровой день; счётчик общий на всех питомцев.

### Обратная связь после действия

| Что | Правило |
|---|---|
| Анимация | число изменения 💰, накоплено, ⚡ / 😊 летит к HUD (ТЗ 2.5.9.1); выключается в настройках |
| Текст | `ActionResult`: что изменилось, почему, следующий шаг (ТЗ 2.5.9.2); 1–2 фразы голосом Финни |
| Звук | монета / покупка / успех / объяснение — см. [ui-sound-style](ui-sound-style.md) |
| Нехватка | действие не выполняется, показывается «не хватает N» и варианты — [bills-shortfall](bills-shortfall.md) |

## Приёмка

- [ ] Каждое действие из таблицы пишет указанные записи и возвращает `ActionResult` с тремя полями.
- [ ] После любого действия видно число изменения 💰 / накоплено / ⚡ / 😊.
- [ ] Первый тап по питомцу за игровой день даёт 😊, второй — только реакцию; смена питомца не сбрасывает счётчик.
- [ ] «На жизнь» списывается с каждого «дня» поверх цены действия.

## Не делать

- Не менять ⚡ / 😊 / 💰 без записи журнала.
- Не делать действие без объяснения (даже бесплатное: тап, смена питомца).

## Ссылки

- [week-loop](week-loop.md) · [resources-energy-happiness](resources-energy-happiness.md) · [jobs-board](jobs-board.md) · [leisure](leisure.md) · [pets](pets.md) · [shop-purchases](shop-purchases.md) · [goals-savings](goals-savings.md) · [events](events.md) · [money-envelopes-wallet](money-envelopes-wallet.md)
