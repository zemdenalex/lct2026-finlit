---
id: "shop-purchases"
title: "Покупки: магазин (еда, «Хочу», одежда), зоомагазин, список ожидания"
status: "🟡"
depends_on: ["money-envelopes-wallet", "bills-shortfall"]
related: ["pets", "goals-savings", "leisure", "screen-city-iso", "actions-living", "open-questions"]
tz: ["2.5.6.1", "2.5.6.2", "2.5.6.3", "2.5.6.4", "2.6.purchases", "A.7"]
content: ["economy.json → food.options[]", "economy.json → clothing.items[]", "economy.json → energy.snack", "economy.json → purchases_index", "economy.json → pets.roster[]"]
code: ["extend: app/finlit/lib/features/shop/shop_screen.dart", "keep: app/finlit/lib/domain/economy/purchase_rules.dart", "затронут: app/finlit/assets/content/catalog.json (effect)", "keep: app/finlit/test/domain/wish_list_test.dart"]
---

# Покупки

## Что это

Магазин (интерьер сбоку) с вкладками Еда · Хочу · Одежда и зоомагазин (питомцы и корм). Каждая
покупка — через диалог подтверждения, с ценой, конвертом и влиянием на ⚡ / 😊 до покупки.

## Правила

| Позиция | Тип | Ключи | Конверт |
|---|---|---|---|
| Еда Финни: 7 блюд за приём (29.09: каша … рыба), 3 приёма в неделю | обязательная | `food.meals_per_week`, `food.options[]` (`price`, `happiness`, `energy_now`) | НУЖНО: «Съесть» — сразу; невыбранные приёмы — домашнее меню в счёте недели (`docs/sdacha/06-formuly.md` §6.2) |
| Корм питомцам | обязательная | `pets.roster[].food_per_week` | НУЖНО |
| Плата за дом | обязательная | `homes.options[].weekly_cost` | НУЖНО |
| Одежда | необязательная | `clothing.items[]` (`price`, `fade` — 😊 угасает за 3 недели) | ХОЧУ, затем по выбору `free` |
| Перекус | необязательная | `energy.snack` | ХОЧУ / `free` |
| Кино, кафе | необязательная (досуг) | `leisure.options[]` | ХОЧУ — [leisure](leisure.md) |

Минимум ТЗ 2.6: ≥ 8 позиций двух типов. В файле: 5 обязательных + 8 необязательных
(`purchases_index`). 🟡 Спека требовала «≥ 5 Хочу / одежда» в магазине — одежды в файле 4, плюс
перекус, кафе, кино; считать ли досуг «покупкой» — см. [open-questions](open-questions.md).

- Нехватка: `keep` `PurchaseRules` — «Не хватает N» + варианты; «Купить» не списывает, пишется
  `purchaseDeclined` ([bills-shortfall](bills-shortfall.md)).
- Список ожидания (`keep`): вещь дороже `wishThreshold` предлагает подождать неделю; записи
  `wishAdded`, `wishKept`, `wishDropped`; счётчик «дождался / передумал».
- Покупка → `purchase` + `itemOwned` (вещь видна в комнате / на Финни).
- Цены набора масштабируются под экономику (`scale`, `keep`).
- 🔴 `_wastedWarning` в `purchase_rules.dart` читает сытость — сломается при замене `PetMeters`.

## Экраны/UX

**S4 Магазин** (`extend` `shop_screen`): вкладки Еда · Хочу · Одежда. На карточке: цена,
конверт-категория (иконка + слово), влияние (⚡ / 😊), подсказка. Выбор ребёнка: уровень еды недели,
что купить, ждать ли. ⚠ Где выбирается уровень еды (S4 или S3) — открытый вопрос.
**S5 Зоомагазин** (`new`) — [pets](pets.md).

## Приёмка

- [ ] S4: еда (обязательное) и «Хочу» / одежда (необязательное) с ценами (2.5.6.1).
- [ ] Карточка товара: цена, конверт, влияние на ⚡ / 😊 — до покупки (2.5.6.2).
- [ ] Покупка → диалог → баланс меньше → строка в истории недели (2.5.6.3).
- [ ] Купить дороже, чем есть: списания нет, «Не хватает N» и варианты; минуса нет ни в одном конверте (2.5.6.4).
- [ ] 3 уровня еды + корм (обязательные) и ≥ 5 необязательных видны в игре (ТЗ 2.6).

## Не делать

- Не показывать категорию только цветом — иконка + слово.
- Не хардкодить цены и эффекты.

## Ссылки

- [money-envelopes-wallet](money-envelopes-wallet.md) · [bills-shortfall](bills-shortfall.md) · [pets](pets.md) · [goals-savings](goals-savings.md) · [leisure](leisure.md) · [screen-city-iso](screen-city-iso.md) · [actions-living](actions-living.md) · [open-questions](open-questions.md)
