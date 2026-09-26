# Питомец Финни — граф спецификации игры

> Точка входа для AI-агентов (Claude Code и любых других). Составлено 26.09.2026 из
> `docs/spec-igry.md` (сводная версия), `CONCEPT.md`, `docs/dlya-sashi-napravlenie.md`,
> `content/*.json`, `docs/matrica-trebovaniy.md`, `docs/izometriya-goroda.md` и кода `origin/main` @ `548b5da`.

## Что это

Спецификация мобильной игры «Питомец Финни» (ЛЦТ 2026, задача 6: финансовая грамотность детей 7–11
лет; Android, офлайн, без сервера, всё локально), разбитая на **граф маленьких узлов**. Один узел —
одна система или тема, 40–120 строк. Агенту, который делает одну систему, достаточно прочитать
2–4 узла, а не всю спеку.

## Фокус сейчас: backend и почва под визуал

Картинок ещё нет, финальные числа будут 27.09. Самое полезное сейчас — **движок и каркас**, в который
потом вставятся арт и контент без переделки логики (`docs/dlya-sashi-napravlenie.md`).

**Backend (domain, чистый Dart, с тестами):**
- модель состояния и три ресурса как derived из журнала операций;
- state machine недели: старт → план → действия → конец по ⚡ = 0 или «Спать» → итог;
- загрузка `content/economy.json`, `jobs.json`, `events.json` + валидация схемы при старте;
- правила: обязательные счета, нехватка и страховка, питомцы (корм, 😊, касание раз в день, один
  активный), цели, покупки, одежда, досуг, автомат-симуляция;
- логика всех 5 профессий **без UI**: вход из `jobs.json` → проверка ответа → оплата → ползунок «на цель»;
- события недели: выбор → эффект → объяснение Финни;
- очки роста и стадии через параметры (пороги — плейсхолдер из JSON);
- тест-паритет с симулятором `content/sim/economy_sim.py`: те же 4 стиля игры дают те же итоги.

**Почва под визуал (без финального арта):**
- слоёный рендер Финни: база стадии + перекраска цвета в коде + аксессуар + лицо-настроение; заглушки из прямоугольников;
- конфиг анимаций питомцев: 2 кадра «живёт» + 1 «на нажатие», смена кадров по таймеру;
- загрузка спрайтов `FilterQuality.none`, зум только целыми шагами (1× / 2× / 3×);
- каркас изометрической карты: сетка, проекция и обратная, сортировка по глубине, тап по силуэту, pan/zoom;
- комната сбоку как сцена со слотами (кровать, питомец, стол, окно, Финни) и HUD поверх;
- реестр ассетов: один файл «id → путь к картинке», чтобы арт подменялся без правки кода.

**Не делать сейчас:** полировать экраны и рисовать арт — это придёт из генерации.

## Как читать

1. **Этот файл** — правила навигации и таблица «задача → узлы» ниже.
2. **[principle-freedom](principle-freedom.md)** — короткий, читать всегда (главный принцип и голос Финни).
3. **Узлы своей задачи** из таблицы. Если узел ссылается на `depends_on` — прочитать и их.
4. Перед кодом — **[code-map-keep-replace](code-map-keep-replace.md)**: что в коде Саши оставить, что переписать.
5. Встретил 🔴 или ⚠ — смотри **[open-questions](open-questions.md)**, не решай сам.

### Правила навигации

| Правило | Суть |
|---|---|
| Шапка узла | YAML: `id`, `title`, `status`, `depends_on` (читать до), `related` (соседи), `tz` (пункты ТЗ), `content` (JSON-ключи), `code` (пути в коде Саши + `keep` / `extend` / `replace` / `new` / «затронут») |
| Статус узла | 🟢 решено · 🟡 есть плейсхолдер или спорная часть · 🔴 открыто. Статус узла = худший статус того, что он просит построить |
| Тело узла | «Что это» → «Правила» → «Данные/JSON» → «Экраны/UX» → «Приёмка» (проверяемые пункты) → «Не делать» → «Ссылки» |
| id пунктов ТЗ | как в ТЗ (`2.5.7.4`, `3.6.3`); минимум контента — `2.6.pet`, `2.6.periods`, `2.6.tasks`, `2.6.purchases`, `2.6.goals`, `2.6.growth`; сквозной сценарий — `A.1`–`A.12`; `§2` — запрет негатива |
| Ссылки | только относительные markdown-ссылки на соседние узлы |
| 🔴 внутри текста | ⚠ унаследовано из спеки: значит либо «открыто» (тогда рядом ссылка на open-questions или «не решено»), либо «жёсткое правило, нарушать нельзя». Статус узла в шапке считается только по первому смыслу |
| Карта и таблица ниже | сгенерированы из шапок узлов; при правке `depends_on` / `related` / `status` обновить их руками |

### Источники истины

| Что | Где | Правило |
|---|---|---|
| 🔴 **Числа, id, имена ключей** | `content/economy.json`, `content/jobs.json`, `content/events.json` | в коде чисел нет; если ключ в узле и в файле расходится — **прав файл** ([content-contract](content-contract.md)) |
| 🔴 **Требования** | `docs/matrica-trebovaniy.md` | статусы реализации ведутся там, 🟢 только со ссылкой на экран / модуль / тест |
| Продуктовые решения | `CONCEPT.md` | при расхождении со спекой выигрывает CONCEPT (расхождения — в open-questions) |
| Старшинство | ТЗ / матрица > CONCEPT > командный документ 25.09 > спека > код Саши | |
| Код | `origin/main` @ `548b5da` (не `feat/core-and-screens`) | работа в отдельной ветке `feat/world-v2`, в `main` не пушить |

## Задача → какие узлы прочитать

| Задача | Узлы |
|---|---|
| **Backend: модель состояния, три ресурса derived** | [state-model](state-model.md) · [resources-energy-happiness](resources-energy-happiness.md) · [money-envelopes-wallet](money-envelopes-wallet.md) |
| **Backend: state machine недели** | [week-loop](week-loop.md) · [actions-living](actions-living.md) · [state-model](state-model.md) |
| **Backend: загрузка и валидация `content/*.json`** | [content-contract](content-contract.md) · [code-map-keep-replace](code-map-keep-replace.md) |
| **Backend: счета, нехватка, страховка** | [bills-shortfall](bills-shortfall.md) · [money-envelopes-wallet](money-envelopes-wallet.md) · [week-loop](week-loop.md) |
| **Backend: питомцы (корм, 😊, касание, активный)** | [pets](pets.md) · [goals-savings](goals-savings.md) · [actions-living](actions-living.md) |
| **Backend: цели, покупки, одежда, досуг** | [goals-savings](goals-savings.md) · [shop-purchases](shop-purchases.md) · [leisure](leisure.md) |
| **Backend: автомат-симуляция** | [slot-machine-sim](slot-machine-sim.md) · [events](events.md) |
| **Backend: логика 5 профессий без UI** | [jobs-board](jobs-board.md) + один из [job-consultant](job-consultant.md) · [job-cashier](job-cashier.md) · [job-gardener](job-gardener.md) · [job-courier](job-courier.md) · [job-programmer](job-programmer.md) |
| **Backend: события недели** | [events](events.md) · [content-contract](content-contract.md) · [money-envelopes-wallet](money-envelopes-wallet.md) |
| **Backend: очки роста и стадии** | [growth-stages](growth-stages.md) · [bills-shortfall](bills-shortfall.md) · [open-questions](open-questions.md) |
| **Backend: тест-паритет с симулятором** | [content-contract](content-contract.md) · [resources-energy-happiness](resources-energy-happiness.md) · [open-questions](open-questions.md) |
| **Визуал: слоёный рендер Финни на заглушках** | [finni-hero-look](finni-hero-look.md) · [ui-sound-style](ui-sound-style.md) |
| **Визуал: конфиг анимаций питомцев** | [pets](pets.md) · [ui-sound-style](ui-sound-style.md) |
| **Визуал: спрайты `FilterQuality.none`, целый зум** | [screen-city-iso](screen-city-iso.md) · [ui-sound-style](ui-sound-style.md) |
| **Визуал: каркас изометрической карты** | [screen-city-iso](screen-city-iso.md) · [screen-home-room](screen-home-room.md) |
| **Визуал: комната-сцена со слотами + HUD** | [screen-home-room](screen-home-room.md) · [resources-energy-happiness](resources-energy-happiness.md) · [pets](pets.md) |
| **Визуал: реестр ассетов id → путь** | [ui-sound-style](ui-sound-style.md) · [content-contract](content-contract.md) |
| Онбординг и профиль | [onboarding](onboarding.md) · [finni-hero-look](finni-hero-look.md) · [week-loop](week-loop.md) |
| Главный экран | [screen-home-room](screen-home-room.md) · [goals-savings](goals-savings.md) · [events](events.md) |
| План, итоги недели, история, справочник, настройки | [screens-other](screens-other.md) · [money-envelopes-wallet](money-envelopes-wallet.md) · [growth-stages](growth-stages.md) |
| Экран мини-игры конкретной профессии | узел профессии · [jobs-board](jobs-board.md) · [ui-sound-style](ui-sound-style.md) |
| Демо-режим, автопилот | [demo-mode](demo-mode.md) · [week-loop](week-loop.md) · [jobs-board](jobs-board.md) |
| Раздел взрослого | [adult-section](adult-section.md) · [events](events.md) |
| Что в коде Саши трогать | [code-map-keep-replace](code-map-keep-replace.md) · [state-model](state-model.md) |
| Что к 29.09 входит и нет | [scope-29-09](scope-29-09.md) |
| Проверка перед сдачей | [acceptance-tz](acceptance-tz.md) · [acceptance-platform](acceptance-platform.md) |
| Спорное и нерешённое | [open-questions](open-questions.md) |

## Карта узлов

Стрелка `A --> B`: «A опирается на B» (`depends_on`, читать B раньше). Пунктир — `related`.
Схема сгенерирована из шапок узлов (генератор не в репозитории — при правке шапок обновлять вручную).

<!-- GRAPH:BEGIN -->
```mermaid
flowchart LR
  subgraph g0["Основа"]
    principle_freedom["🟢 principle-freedom"]
    scope_29_09["🟢 scope-29-09"]
    content_contract["🟡 content-contract"]
    state_model["🟢 state-model"]
    code_map_keep_replace["🟡 code-map-keep-replace"]
  end
  subgraph g1["Неделя и экономика"]
    week_loop["🟡 week-loop"]
    actions_living["🟡 actions-living"]
    resources_energy_happiness["🟡 resources-energy-happiness"]
    money_envelopes_wallet["🟡 money-envelopes-wallet"]
    bills_shortfall["🟡 bills-shortfall"]
    goals_savings["🟢 goals-savings"]
    shop_purchases["🟡 shop-purchases"]
    leisure["🟢 leisure"]
    growth_stages["🟡 growth-stages"]
  end
  subgraph g2["Герой и питомцы"]
    finni_hero_look["🟡 finni-hero-look"]
    pets["🟡 pets"]
  end
  subgraph g3["Работа"]
    jobs_board["🟡 jobs-board"]
    job_consultant["🟢 job-consultant"]
    job_cashier["🟢 job-cashier"]
    job_gardener["🟡 job-gardener"]
    job_courier["🟡 job-courier"]
    job_programmer["🟡 job-programmer"]
  end
  subgraph g4["События"]
    events["🟡 events"]
    slot_machine_sim["🟢 slot-machine-sim"]
  end
  subgraph g5["Экраны"]
    onboarding["🟢 onboarding"]
    screen_home_room["🟢 screen-home-room"]
    screen_city_iso["🟡 screen-city-iso"]
    screens_other["🟢 screens-other"]
    adult_section["🟡 adult-section"]
    demo_mode["🟢 demo-mode"]
    ui_sound_style["🟢 ui-sound-style"]
  end
  subgraph g6["Сдача и вопросы"]
    acceptance_tz["🟢 acceptance-tz"]
    acceptance_platform["🟡 acceptance-platform"]
    open_questions["🔴 open-questions"]
  end
  actions_living --> resources_energy_happiness
  actions_living --> week_loop
  adult_section --> state_model
  bills_shortfall --> money_envelopes_wallet
  bills_shortfall --> week_loop
  code_map_keep_replace --> state_model
  demo_mode --> events
  demo_mode --> jobs_board
  demo_mode --> week_loop
  events --> actions_living
  events --> money_envelopes_wallet
  finni_hero_look --> principle_freedom
  finni_hero_look --> state_model
  goals_savings --> money_envelopes_wallet
  growth_stages --> bills_shortfall
  growth_stages --> week_loop
  job_cashier --> jobs_board
  job_consultant --> jobs_board
  job_courier --> goals_savings
  job_courier --> jobs_board
  job_gardener --> jobs_board
  job_programmer --> jobs_board
  jobs_board --> actions_living
  jobs_board --> money_envelopes_wallet
  jobs_board --> resources_energy_happiness
  leisure --> actions_living
  leisure --> resources_energy_happiness
  money_envelopes_wallet --> state_model
  money_envelopes_wallet --> week_loop
  onboarding --> finni_hero_look
  onboarding --> week_loop
  pets --> bills_shortfall
  pets --> goals_savings
  resources_energy_happiness --> content_contract
  resources_energy_happiness --> state_model
  scope_29_09 --> principle_freedom
  screen_city_iso --> screen_home_room
  screen_home_room --> finni_hero_look
  screen_home_room --> goals_savings
  screen_home_room --> resources_energy_happiness
  screens_other --> principle_freedom
  screens_other --> week_loop
  shop_purchases --> bills_shortfall
  shop_purchases --> money_envelopes_wallet
  slot_machine_sim --> events
  state_model --> content_contract
  ui_sound_style --> principle_freedom
  week_loop --> state_model
  acceptance_platform -.- acceptance_tz
  acceptance_platform -.- code_map_keep_replace
  acceptance_platform -.- open_questions
  acceptance_platform -.- state_model
  acceptance_platform -.- ui_sound_style
  acceptance_tz -.- demo_mode
  acceptance_tz -.- open_questions
  acceptance_tz -.- scope_29_09
  actions_living -.- goals_savings
  actions_living -.- money_envelopes_wallet
  actions_living -.- pets
  actions_living -.- shop_purchases
  adult_section -.- demo_mode
  adult_section -.- events
  adult_section -.- money_envelopes_wallet
  adult_section -.- open_questions
  adult_section -.- screens_other
  adult_section -.- slot_machine_sim
  bills_shortfall -.- goals_savings
  bills_shortfall -.- jobs_board
  bills_shortfall -.- principle_freedom
  bills_shortfall -.- resources_energy_happiness
  bills_shortfall -.- state_model
  code_map_keep_replace -.- content_contract
  code_map_keep_replace -.- job_cashier
  code_map_keep_replace -.- open_questions
  code_map_keep_replace -.- scope_29_09
  content_contract -.- events
  content_contract -.- job_courier
  content_contract -.- jobs_board
  content_contract -.- open_questions
  demo_mode -.- growth_stages
  demo_mode -.- job_courier
  demo_mode -.- onboarding
  demo_mode -.- screens_other
  events -.- job_consultant
  events -.- jobs_board
  events -.- leisure
  events -.- open_questions
  events -.- principle_freedom
  events -.- screen_city_iso
  events -.- screen_home_room
  finni_hero_look -.- growth_stages
  finni_hero_look -.- open_questions
  finni_hero_look -.- pets
  finni_hero_look -.- ui_sound_style
  goals_savings -.- jobs_board
  goals_savings -.- onboarding
  goals_savings -.- screen_city_iso
  goals_savings -.- shop_purchases
  growth_stages -.- open_questions
  growth_stages -.- screens_other
  job_cashier -.- job_consultant
  job_consultant -.- pets
  job_courier -.- open_questions
  job_gardener -.- open_questions
  job_gardener -.- ui_sound_style
  job_programmer -.- open_questions
  job_programmer -.- pets
  jobs_board -.- pets
  jobs_board -.- screen_city_iso
  leisure -.- pets
  leisure -.- screen_city_iso
  leisure -.- screen_home_room
  leisure -.- shop_purchases
  leisure -.- slot_machine_sim
  money_envelopes_wallet -.- onboarding
  money_envelopes_wallet -.- open_questions
  money_envelopes_wallet -.- screens_other
  onboarding -.- principle_freedom
  onboarding -.- screens_other
  open_questions -.- pets
  open_questions -.- resources_energy_happiness
  open_questions -.- scope_29_09
  open_questions -.- screen_city_iso
  open_questions -.- shop_purchases
  pets -.- screen_home_room
  pets -.- shop_purchases
  principle_freedom -.- slot_machine_sim
  resources_energy_happiness -.- week_loop
  screen_city_iso -.- screens_other
  screen_city_iso -.- shop_purchases
  screen_city_iso -.- ui_sound_style
  screen_home_room -.- screens_other
  screen_home_room -.- ui_sound_style
  screens_other -.- slot_machine_sim
  screens_other -.- ui_sound_style
```
<!-- GRAPH:END -->

## Все узлы

<!-- NODES:BEGIN -->
| id | Статус | Что | Строк |
|---|---|---|---|
| [principle-freedom](principle-freedom.md) | 🟢 | Главный принцип: свобода выбора, голос Финни, тон | 66 |
| [scope-29-09](scope-29-09.md) | 🟢 | Объём сборки к 29.09: что входит и что нет | 77 |
| [content-contract](content-contract.md) | 🟡 | Контракт контента: content/*.json, симулятор, замена старой схемы | 110 |
| [state-model](state-model.md) | 🟢 | Модель состояния: Profile + append-only журнал, всё остальное derived | 112 |
| [code-map-keep-replace](code-map-keep-replace.md) | 🟡 | Карта кода Саши (origin/main @ 548b5da): keep / extend / replace / new по файлам | 106 |
| [week-loop](week-loop.md) | 🟡 | Игровая неделя: state machine onboarding → weekStart → planning → living → review | 80 |
| [actions-living](actions-living.md) | 🟡 | Действия в living: что стоит ⚡, 💰, 😊 и какие записи пишет | 70 |
| [resources-energy-happiness](resources-energy-happiness.md) | 🟡 | Три ресурса: 💰 ⚡ 😊 и формулы между ними | 87 |
| [money-envelopes-wallet](money-envelopes-wallet.md) | 🟡 | Деньги: конверты НУЖНО / ХОЧУ / ЦЕЛЬ, unallocated и кошелёк заработка free | 79 |
| [bills-shortfall](bills-shortfall.md) | 🟡 | Обязательные счета, нехватка денег и ⚡, страховка «семья помогает» | 75 |
| [goals-savings](goals-savings.md) | 🟢 | Цели и накопления: конверт ЦЕЛЬ, копилка S9, срок, снятие с превью | 70 |
| [shop-purchases](shop-purchases.md) | 🟡 | Покупки: магазин (еда, «Хочу», одежда), зоомагазин, список ожидания | 64 |
| [leisure](leisure.md) | 🟢 | Досуг: парк, кино, кафе, игра с питомцем | 57 |
| [growth-stages](growth-stages.md) | 🟡 | Рост Финни: очки роста и 3 стадии (плейсхолдер до 27.09) | 69 |
| [finni-hero-look](finni-hero-look.md) | 🟡 | Финни — герой: профиль, ник, имя, 9 обликов, стадия, настроение | 76 |
| [pets](pets.md) | 🟡 | Питомцы: цели накопления, корм, перки, один активный в комнате | 82 |
| [jobs-board](jobs-board.md) | 🟡 | Работа: доска «Требуется…», общий контракт мини-игры, оплата, ползунок «на цель» | 89 |
| [job-consultant](job-consultant.md) | 🟢 | Мини-игра: продавец-консультант (цена и потребность) | 72 |
| [job-cashier](job-cashier.md) | 🟢 | Мини-игра: кассир (сдача монетами) | 68 |
| [job-gardener](job-gardener.md) | 🟡 | Мини-игра: садовник (реакция, фиксированная оплата) | 63 |
| [job-courier](job-courier.md) | 🟡 | Мини-игра: курьер (заказ → проверка посылки → лабиринт), после транспорта | 71 |
| [job-programmer](job-programmer.md) | 🟡 | Мини-игра: программист (блоки команд для городского устройства) | 76 |
| [events](events.md) | 🟡 | События недели: ситуация с выбором и последствиями (темы планирование и сбережения) | 86 |
| [slot-machine-sim](slot-machine-sim.md) | 🟢 | Автомат «понарошку»: бесплатная симуляция вместо лутбокса (тема «сбережения») | 65 |
| [onboarding](onboarding.md) | 🟢 | Онбординг S0 «Финни переезжает»: 6 шагов, ~1,5 мин | 62 |
| [screen-home-room](screen-home-room.md) | 🟢 | Главный экран S1: комната Финни сбоку, HUD, карточки «Цель» и «Сейчас» | 77 |
| [screen-city-iso](screen-city-iso.md) | 🟡 | Город S2: изометрическая карта из 7 зданий — техника во Flutter | 74 |
| [screens-other](screens-other.md) | 🟢 | Карта экранов S0–S16 и общие правила; S3 план, S11 итоги, S12 прогресс, S13 справочник, S15 настройки | 102 |
| [adult-section](adult-section.md) | 🟡 | Раздел взрослого S14: барьер, темы, прогресс, вопросы, бонус, сброс | 65 |
| [demo-mode](demo-mode.md) | 🟢 | Демо-режим: тестовый профиль, 5+ недель подряд, панель «Проверка» S16, автопилот | 54 |
| [ui-sound-style](ui-sound-style.md) | 🟢 | UI, стиль и звук: чистый UI поверх пиксель-арта, доступность, лицензии | 71 |
| [acceptance-tz](acceptance-tz.md) | 🟢 | Приёмка: функциональные требования §2.5, минимум контента §2.6, сквозной сценарий (Приложение А) | 105 |
| [acceptance-platform](acceptance-platform.md) | 🟡 | Приёмка: программно-аппаратные требования §3 | 68 |
| [open-questions](open-questions.md) | 🔴 | Открытые вопросы: TBD 27.09, конфликты К1–К13, расхождения спеки с файлами и CONCEPT | 84 |
<!-- NODES:END -->
