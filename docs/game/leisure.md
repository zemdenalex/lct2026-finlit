---
id: "leisure"
title: "Досуг: парк, кино, кафе, игра с питомцем"
status: "🟢"
depends_on: ["actions-living", "resources-energy-happiness"]
related: ["pets", "screen-city-iso", "events", "slot-machine-sim", "shop-purchases"]
tz: []
content: ["economy.json → leisure.options[]", "economy.json → happiness.leisure_weekly_cap", "economy.json → energy.living_drain_per_action"]
code: ["new: экран S8 (парк / кино и кафе) в app/finlit/lib/features/"]
---

# Досуг

## Что это

Досуг стоит ⚡ (плюс «на жизнь»), даёт 😊 (CONCEPT §8). Это альтернатива смене: на что потратить
силы — работу или отдых, решает ребёнок. Опрос: «с друзьями рядом» 6 из 7 → досуг с друзьями.

## Правила

| id (`leisure.options[]`) | Где | Цена | Особенности |
|---|---|---|---|
| `park` | Парк (город) | бесплатно (`price = 0`) | «отдых не обязан стоить денег» |
| `cafe` | Кино и кафе (город) | из ХОЧУ, затем по выбору `free` | с друзьями |
| `cinema` | Кино и кафе (город) | из ХОЧУ, затем по выбору `free` | с друзьями, дороже по ⚡ |
| `pet_play` | Комната (S1) | бесплатно | `requires: any_pet`; +😊 за каждого питомца сверх первого (`per_extra_pet`) |

- Все значения — `leisure.options[].price`, `.energy`, `.happiness`.
- 😊 от досуга за неделю не больше `happiness.leisure_weekly_cap` («пятый поход в кино не радует
  так же, как первый»).
- Сверх цены действия — `energy.living_drain_per_action`.
- Записи: `leisure` (+ `purchase` для платного).
- Цена ⚡ досуга тоже умножается на множитель от 😊 (`happiness.energy_cost_mult`).
- Платного автомата-лутбокса в досуге **нет** (К1): вместо него бесплатная симуляция в событии —
  [slot-machine-sim](slot-machine-sim.md). Комментарий `leisure._note` это подтверждает.

## Экраны/UX

**S8 Парк / Кино и кафе** (`new`, интерьер сбоку): цена ⚡ / 💰 и прибавка 😊 **до** выбора. Выбор:
отдыхать ли и где. Если ⚡ или денег не хватает — вариант неактивен с подписью, что и сколько
не хватает. Игра с питомцем — кнопкой в комнате.

## Приёмка

- [ ] Цена ⚡ / 💰 и прибавка 😊 видны до выбора.
- [ ] Парк бесплатный, кино / кафе списывают из ХОЧУ (или `free` по выбору).
- [ ] 😊 за неделю от досуга не превышает колпак.
- [ ] «Поиграть с питомцем» доступно только при наличии питомца.

## Не делать

- Не делать досуг «бесполезным» — 😊 влияет на оплату и ⚡.
- Не добавлять платные случайные награды.

## Ссылки

- [actions-living](actions-living.md) · [resources-energy-happiness](resources-energy-happiness.md) · [pets](pets.md) · [screen-city-iso](screen-city-iso.md) · [events](events.md) · [slot-machine-sim](slot-machine-sim.md) · [shop-purchases](shop-purchases.md)
