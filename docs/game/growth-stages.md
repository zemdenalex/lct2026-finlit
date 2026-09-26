---
id: "growth-stages"
title: "Рост Финни: очки роста и 3 стадии (плейсхолдер до 27.09)"
status: "🟡"
depends_on: ["week-loop", "bills-shortfall"]
related: ["finni-hero-look", "screens-other", "demo-mode", "open-questions"]
tz: ["2.5.10.1", "2.5.10.2", "2.6.growth", "A.10"]
content: ["economy.json → growth.status", "economy.json → growth.points", "economy.json → growth.saved_regularly_min_share", "economy.json → growth.stages[]", "economy.json → shortfall_rule.order[family_help].growth_point_required"]
code: ["keep: app/finlit/lib/domain/models/pet.dart (PetStage)", "keep: app/finlit/lib/domain/economy/period_rules.dart (3 очка заботы)", "keep: app/finlit/lib/app_state.dart (takeStageUp)"]
---

# Рост Финни

## Что это

Стадия меняется по **очкам роста** за решения нескольких недель (ТЗ 2.5.10.2). Меняются облик
(фирменная одежда, аксессуары) и окружение комнаты, **не возраст** (CONCEPT §7). Дом — отдельная
цель, со стадией не связан. Организаторы подтвердили Денису: взросление не обязательно, нужны
изменения и доказательная база.

## Правила

🟡 **Всё ниже — плейсхолдер.** Очки и пороги обсуждаются 27.09. В файле `growth.status: "proposal"`.

| Очко за неделю | Когда | Ключ |
|---|---|---|
| «Обязательное закрыто» | все счета оплачены своими деньгами (без `familyHelp`) | `growth.points.required_covered` |
| «План сошёлся» | в допуске `planTolerance` (у файла: «без нехватки») | `growth.points.plan_kept` |
| «Откладывал» | взнос в ЦЕЛЬ > 0 (у файла: не меньше `growth.saved_regularly_min_share` дохода недели) | `growth.points.saved_regularly` |

Три очка = ровно критерии ТЗ 2.5.10.2. Общее у обоих черновиков — 3 очка в неделю.

| Черновик | Стадии | Пороги |
|---|---|---|
| `content/economy.json → growth.stages[]` | «Новосёл / Хозяин / Знаток» | `min_points`: **0 / 4 / 9** ✅ решено 26.09 |
| Код Саши `PetStage` + `PeriodRules` | «Новичок → Копилкин → Хранитель копилки» | 0 / 4 / 9 |

✅ **Пороги 0 / 4 / 9** (Денис, 26.09): при 3 очках в неделю 2-я стадия на 2-й неделе, 3-я на 3-й —
все три видны за 5 демо-периодов без автопилота. Совпадает с `PetStage` Саши.

- Код читает пороги и очки из JSON, **не хардкодит** ни один из черновиков. В `growth.stages[]` теперь 0/4/9 — все три источника совпадают.
- Переход стадии — запись `stageChanged` + объяснение на экране итогов («почему вырос»).
- Стадия derived из журнала; за одну неделю до 3-й стадии не дойти.

## Экраны/UX

| Где | Что |
|---|---|
| S11 Итоги | очки роста за неделю с объяснением каждого, стадия, переход |
| S12 Прогресс | стадия и очки по неделям |
| S1 Комната | облик и окружение стадии |
| S16 Демо | «Дойти до 3-й стадии» |

## Приёмка

- [ ] 3 стадии Финни с разным обликом и окружением (2.5.10.1).
- [ ] Стадия растёт от очков за несколько недель (счета, план, откладывал); за одну неделю до 3-й не дойти (2.5.10.2).
- [ ] Объяснение на каждом переходе (ТЗ 2.6).
- [ ] Смена порогов в JSON меняет поведение без правки кода.

## Не делать

- Не принимать решение по порогам в коде — ждать 27.09, читать из JSON.
- Не менять возраст героя.

## Ссылки

- [finni-hero-look](finni-hero-look.md) · [week-loop](week-loop.md) · [bills-shortfall](bills-shortfall.md) · [screens-other](screens-other.md) · [demo-mode](demo-mode.md) · [open-questions](open-questions.md)
