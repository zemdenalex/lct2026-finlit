# Структура данных: профиль, экономика, работа, прогресс

> §5 п.4 ТЗ: «структура данных профиля, игровой экономики, заданий и прогресса».
> Источники: `app/finlit/lib/domain/world/contract.dart`, `world_entry.dart`, `world_fold.dart`
> и `content/*.json`.
>
> С 16.10 в релизе включён режим дней («день по энергии»): новые виды записей журнала (2.2а), новые поля
> снимка (2.3), разделы `day_cycle` и `achievements` в `economy.json` (3.1, 3.2). Формат сохранения не менялся (2.2б).
> Формулы и правила — [06-formuly.md](06-formuly.md), раздел 10.

## 1. Общий принцип

Данные делятся на две части:

- **контент** — числа и тексты игры, одинаковые у всех (`content/*.json`, только чтение);
- **профиль** — то, что сделал ребёнок: выбор в онбординге и журнал игровых действий.

Деньги, ⚡, 😊, опыт, очки роста и стадия **не хранятся отдельными полями**: это результат
свёртки журнала (`WorldState.fold`).

## 2. Профиль

### 2.1. Онбординг — `OnboardingProgress`

Хранится в ключе `world_onboarding` (`lib/data/onboarding_store.dart`).

| Поле | Тип | Что | Требование |
|---|---|---|---|
| `step` | int 0–6 | С какого шага продолжить онбординг | перезапуск на середине |
| `nickname` | string, 1–16 символов | Ник ребёнка; реальное имя не спрашивается | 2.5.1.2, 3.5.1 |
| `finniSpecies` | string | Вид Финни, id из `assets/registry.json` (`finni-a1` …) | 2.5.2.1 |
| `finniGender` | `boy` / `girl` | Облик мальчика или девочки | 2.5.2.1 |
| `finniLook` | int | Вариант облика внутри вида (тег `idle-N`) | 2.5.2.1 |
| `finniName` | string, 1–16 символов, по умолчанию «Финни» | Игровое имя | 2.5.2.2 |

### 2.2. Журнал — `WorldEntry`

Одна запись = одно изменение и его причина. Все числа в записи — **изменения**, а не значения.

| Поле | Тип | Что |
|---|---|---|
| `seq` | int | Порядковый номер, с 0 |
| `weekNo` | int | Игровая неделя |
| `kind` | string | Вид записи: `world.*` (новый мир), `ledger.*` (общие виды), `choice.*` (выбор без денег), `demo.*` (панель «Проверка») |
| `reasonCode` | string | Код причины — ключ текста для ребёнка |
| `need` · `want` · `goal` · `free` · `unallocated` | int | Изменение конвертов НУЖНО, ХОЧУ, ЦЕЛЬ, кошелька заработка и неразложенных карманных |
| `energy` | double | Изменение ⚡ |
| `happiness` | int | Изменение 😊, уже с учётом границ 0–100 |
| `args` | object | Подробности: id работы, товара, сумма, оценка смены, итог недели |

Сериализация — `WorldEntry.toJson` / `fromJson`. Запись неизвестного вида (от старой или
будущей версии) пропускается и не роняет приложение.

**Виды записей** (`WorldLedgerKind` в `contract.dart`): `weekStarted`, `startGift`, `billPaid`,
`billMissed`, `jobStarted`, `jobPayout`, `goalSliderDeposit`, `leisure`, `sleep`, `energyOut`,
`eventShown`, `eventChoice`, `petBought`, `transportBought`, `homeBought`, `itemOwned`,
`activePetChanged`, `petTapHappiness`, `familyHelp`, `simulationRun`, `parentBonus`,
`stageChanged`, `dayPassed`, `lessonChoice` (урок после смены: `args.jobId`, `choiceId`, `title`, `word`), `techBought` (куплена техника — цель), `mealEaten` (Финни поел: `args.foodId`, `args.price`; монеты из
НУЖНО → заработок → ХОЧУ, ⚡ и 😊 сразу), `dayEnded`, `fridgeStocked`, `restAtHome`, `finniPetted`,
`achievementEarned` (режим дней и награды, подробно — 2.2а). Из общих видов (`LedgerKind`) новый мир использует `pocketMoney`,
`planConfirmed`, `purchase`, `savingsWithdraw`, `periodClosed`. Выборы без денег
(`WorldChoiceKind`): `goalChosen`, `foodChosen` (домашнее меню — что Финни ест дома за
невыбранные приёмы). Демо для эксперта (`WorldDemoKind`):
`unlockAllJobs` — «Открыть все профессии», без денег, ⚡, 😊 и покупок; `showEvent` —
«Показать событие»: `args.eventId` становится событием недели (ждёт выбора, как `eventShown`,
но расписание не сдвигает), без денег, ⚡ и 😊; закрывает его обычный `eventChoice`.

Пример записи — оплата хорошей смены консультанта:

```json
{"seq": 7, "weekNo": 1, "kind": "world.jobPayout", "reasonCode": "job.payout",
 "free": 357, "energy": -3.5, "happiness": -1,
 "args": {"jobId": "consultant", "pay": 300, "bonus": 57, "score": 0.95, "good": true}}
```

**Хранение журнала (ТЗ 2.5.13.1).** `openSavedWorld` (`lib/data/world_save.dart`) пишет журнал
под ключом `world_journal` как `{"v": 1, "journal": [...записи выше...]}` после каждого
действия, которое что-то записало (отказ ничего не пишет), и собирает мир из него на старте
(`WorldGame.fromJson`). Записи идут по одной, в порядке вызова; журнал читается после того, как
действие закончилось, а не посреди него. Онбординг — отдельно, `world_onboarding`. Испорченное
сохранение не роняет запуск: мир начинается заново, исходное значение откладывается в
`world_journal_broken`; записи неизвестного вида пропускаются, их число — `WorldGame.unreadable`.
Подключено в `lib/main.dart`: приложение стартует с сохранённого мира.

### 2.2а. Записи режима дней и наград

Запись по-прежнему одна и та же `WorldEntry` (поля из таблицы выше); новое — виды и ключи в `args`. Вид пишется
как `world.<имя>` (`world.dayEnded`). Колонка «Причина» — `reasonCode` самой записи; у `WorldResult`, который видит экран,
коды могут отличаться (например, `day.next`).

| Вид (`WorldLedgerKind`) | Причина (`reasonCode`) | Что меняет | `args` |
|---|---|---|---|
| `dayEnded` | `day.sleep` — нажали «Спать», день не последний · `day.energy_out` — силы кончились | `energy` — ⚡ утра минус ⚡ вечера; `happiness` — голод утром (−2) или 0 | `dayInWeek` (int, номер нового дня), `satiety` (int, перемена сытости за вечер и ночь), `homeMeal` (`true`, только если Финни ел домашний ужин), `morningEnergy` (double, ⚡ утра) |
| `fridgeStocked` | `fridge.stocked` | `need` / `free` / `want` ≤ 0 (откуда списано), `energy` = −`shop_energy` | `foodId` (string), `count` (int), `price` (int, за все порции) |
| `restAtHome` | `rest.done` | `energy` = −`rest_energy`, `happiness` = +`rest_happiness` (после границ 0–100) | нет |
| `finniPetted` | `finni.pet` | `happiness` = +`happiness.finni_pet` (после границ); повтор в тот же игровой день записи не пишет | нет |
| `achievementEarned` | `achievement.earned` | ничего (ни монет, ни ⚡, ни 😊) | `id` (string), `title` (string); `weekNo` записи — неделя получения |

Старые виды получили новые ключи в `args` (только в режиме дней):

| Вид | Новый ключ | Смысл |
|---|---|---|
| `dayPassed` (код `day.passed`) | `day` (int), `satiety` (int, −`satiety_per_action`) | счётчик игровых дней и перемена сытости за дело |
| `weekStarted` (`week.first` / `week.start`) | `energyStart` (double), `satiety` (int, если не 0) | ⚡ первого утра недели и перемена сытости за ночь |
| `mealEaten` (`meal.eaten`; `meal.fridge` — завтрак из холодильника) | `satiety` (int), `fromFridge` (`true` только у `meal.fridge`; там же `price` = 0) | прибавка сытости; порция ушла из холодильника |

Что из них выводится при свёртке (`WorldState.fold`), ничего не хранится отдельно:
- **сытость** — сумма `args.satiety` по всем записям, в границах 0–100; старт — `day_cycle.satiety_start`;
- **день недели** (`dayInWeek`) — из `args.dayInWeek` последней `dayEnded`; на `weekStarted` сбрасывается в 1;
- **`doneToday`** — множество `meal` / `pet` / `fridge` / `rest` / `job` по видам `mealEaten`, `finniPetted`, `fridgeStocked`,
  `restAtHome`, `jobPayout`; очищается на `dayEnded` и `weekStarted`;
- **`fridge`** — `fridgeStocked` прибавляет порции, `mealEaten` с `fromFridge` убавляет;
- **награды** — `achievementEarned`: `args.id` → `weekNo`.

### 2.2б. Что хранится на устройстве

Ничего нового. Как и прежде, три ключа локального хранилища: `world_onboarding` (онбординг, 2.1), `world_journal`
(`{"v": 1, "journal": [...]}`) и `world_journal_broken` (испорченное сохранение откладывается сюда). Сытость, день недели,
холодильник, награды, «что сделано сегодня» **отдельно не сохраняются** — выводятся из `world_journal` свёрткой, поэтому
перезапуск возвращает то же состояние. Версия формата `"v": 1` не менялась. Сохранение, сделанное до режима дней, читается:
записей `dayEnded` в нём нет, сытость начинается с `day_cycle.satiety_start`, день недели — с 1; награды, которые уже
выполнены в старом журнале, выдаются при первом новом действии.

### 2.3. Снимок — `ResourceSnapshot` (выводится, не хранится)

| Поле | Что |
|---|---|
| `weekNo` | Номер недели, с 1 (до первой — 0) |
| `need`, `want`, `goal`, `free`, `unallocated` | Конверты НУЖНО, ХОЧУ, ЦЕЛЬ (= накоплено), кошелёк заработка, неразложенное |
| `available` | Доступно (💰 в HUD) = НУЖНО + ХОЧУ + заработок + неразложенное. ЦЕЛЬ сюда не входит |
| `energy` | ⚡ 0–14 |
| `happiness` | 😊 0–100 |
| `growthPoints` | Очки роста за всю игру, никогда не уменьшаются |
| `stage` | `village` / `town` / `moscow` |
| `experience` | Число хорошо сделанных смен за всю игру |
| `shiftsThisWeek` | Смен на этой неделе |
| `weeklyBill` | Сколько спишется в конце недели: еда (домашнее меню × невыбранные приёмы) + корм + жильё + добавка события |
| `foodId` | Домашнее меню |
| `mealsThisWeek`, `mealsPerWeek` | Сколько раз Финни поел на этой неделе и сколько можно (`food.meals_per_week`) |
| `owned` | id всего, чем Финни владеет: питомцы, транспорт, жильё, вещи |
| `activeGoalId`, `activePetId` | Текущая цель и питомец в комнате |
| `endedBy` | Чем кончилась неделя: `energyOut` или `sleep` |
| `moodReason` | Причина настроения одной фразой |
| `dayInWeek`, `daysPerWeek` | День недели с 1 и дней в неделе (`day_cycle.days_per_week`); при `daysPerWeek = 1` дней нет |
| `satiety` | Сытость 0–100 (`int?`); `null`, если дней нет |
| `satietyHungryAt`, `satietyFullAt` | Пороги сытости из `day_cycle` (25 и 60) — чтобы экран не копировал числа |
| `hungry`, `full` | Голоден (сытость < `satietyHungryAt`) и сыт (≥ `satietyFullAt`); оба `false`, если дней нет |
| `doneToday` | Что сделано за день: `meal`, `pet`, `fridge`, `rest`, `job`; утром пусто |
| `fridge` | Холодильник: блюдо → порций (пусто, пока ежедневные дела выключены) |
| `achievements` | `List<AchievementView>`: `def` (правило из контента), `progress` и `target`, `status` (`earned` / `inProgress` / `locked`), `earnedWeek` (`int?`) |

## 3. Экономика — `content/economy.json`

| Раздел | Ключевые поля | Значения сейчас |
|---|---|---|
| `pocket_money` | `base`, `index_curve` | 400 в неделю; индексация выключена (все 1,0) |
| `start_gift` | `amount`, `to` | 200 в ЦЕЛЬ при первом запуске |
| `week` | `max_shifts_per_week`, `max_shifts_per_job_per_week`, `required_charged_at` | 3 смены (Денис 28.09), 2 на одну работу; обязательное списывается в конце недели |
| `energy` | `base_per_week`, `max_per_week`, `living_drain_per_action`, `sleep`, `exhausted`, `snack` | 10, 14, 1; сон +1 ⚡ и +3 😊; перекус 60 → +1 ⚡, до 2 в неделю. `base_per_week` и перенос сна — прежняя неделя; в режиме дней ⚡ утра считает `day_cycle` (3.1), потолок `max_per_week` общий |
| `happiness` | `start`, `pay_mult`, `energy_cost_mult`, `weekly_decay`, `day_drain`, `week_growth`, `leisure_weekly_cap`, `goal_reached_bonus`, `finni_pet` (+1 😊 за первое поглаживание Финни в игровой день) | 50; ±0,004 и ±0,005 на пункт от 😊 на начало недели; остывание 6 + 0,7 × (😊₀ − 50); −1 за игровой день; рост недели +2, без роста −3 × недель подряд (до −9), рост дохода от 10 %; досуг ≤ 16 в неделю; цель +10 |
| `food` | `meals_per_week`; `options[]`: `price`, `happiness` (вкус), `energy_now` (польза), `treat` (вкусное без пользы — для итогов недели) | 3 приёма в неделю; 13 блюд за приём: бутерброд с чаем 60 / 0 / 0 · мороженое 70 / +2 / 0 (вкусное без пользы) · овсянка 80 / +1 / 0,5 · макароны 100 / +2 / 0,5 · омлет 130 / +1 / 1,5 · роллы 260 / +4 / 1 · каша 70 / 0 / 0,5 · суп 90 / 0 / 1 · гречка 120 / +1 / 1 · сырники 150 / +2 / 1 · бургер 160 / +3 / 0 · пицца 200 / +4 / 0,5 · рыба 230 / +3 / 1,5 (06-formuly.md §6.2) |
| `homes.options[]` | `price` (залог и первая неделя), `weekly_cost`, `energy_per_week`, `happiness_per_week`, `stage` | аренда: комната в деревне 0 / 250 · квартира в городе 1 200 / 400 / +1 / +4 · квартира в Москве 2 000 / 1 000 / +2 / +8; `growth.stage_by_rent: true` — стадия = снятое жильё |
| `pets.roster[]` | `price`, `food_per_week`, `happiness_per_week`, `perk`, `tier` | рыбка 400, хомяк 750, черепаха 900, котёнок 1 800, собака 3 200 (к демо); жабка, змея, аксолотль — резерв |
| `transport` | `price`, `effects[]`, `options[]` | 1 800; открывает курьера, смена дешевле на 0,5 ⚡; велосипед, самокат, скейт |
| `tech.options[]` | `price`, `unlocks[]` | ноутбук 3 000 → `computer` (программист: лёгкая, средняя); мощный ноутбук 6 000 → `computer`, `computer_pro` (и сложная); цели из ЦЕЛИ |
| `clothing.items[]` | `price`, `fade[3]` | кепка 300, шарф 350, толстовка 600, кроссовки 800 |
| `decor.items[]` | `price`, `group`; `happiness_once` | 9 предметов 200–750; +3 😊 один раз |
| `leisure.options[]` | `price`, `energy`, `happiness` | парк 0 / 1 / 6 · кафе 200 / 1 / 9 · кино 150 / 2 / 10 · игра с питомцем 0 / 1 / 4 (+1 за каждого питомца сверх первого) |
| `jobs` | `pay`, `energy` (или `tiers[]` с `unlocked_by` уровня), `unlocked`, `unlocked_by` | консультант 300 / 2 · помощник бухгалтера 280 / 2 · кассир 260 / 2 · садовник 180 / 1 — с первого дня · программист 280 / 400 / 480, ⚡ 2–4 (ноутбук; сложная — мощный) · курьер 300–520 / 2–4 (транспорт) · выгульщик 220 / 1 (собака) |
| `jobs_pay_growth` | `experience_mult_per_shift`, `good_score_min`, `good_shift_*`, `efficiency_bonus_max_share` | 1,01 (перепроверка 29.09; было 1,02 — P8); 0,75; +0,5 ⚡ и −1 😊; 20 % |
| `shortfall_rule.order[]` | шаги правила нехватки | корм первым → простое домашнее меню (каша) → копилка с согласия → «семья помогает» −6 😊 |
| `growth` | `points`, `saved_regularly_min_share`, `stages[]` | по 1 очку за 3 причины; 10 %; стадии 0 / 4 / 9, ступень оплаты ×1 / ×1,2 / ×1,35 |
| `day_cycle` | режим дней, 3.1 | 3 дня в неделе, сон до 4 ⚡ |
| `achievements[]` | награды, 3.2 | 12 наград |

Ключи с `_` — комментарии: игра и симулятор их пропускают.

### 3.1. `day_cycle` — режим дней (необязательный раздел)

Раздела нет в файле — игра идёт прежней неделей (`days_per_week` равен 1). Любого ключа нет — берётся значение по умолчанию
из `DayCycle`. Читает `world_content.dart` (`_dayCycle`), числа лежат в `economy.json`.

| Ключ = значение сейчас | Тип | Смысл |
|---|---|---|
| `day_cycle.days_per_week = 3` | int | Дней в неделе. 1 — запасной флаг: дней нет, неделя как раньше |
| `day_cycle.sleep_level = 4` | число | ⚡ после сна «до уровня» |
| `day_cycle.carry_max = 1` | число | Сколько ⚡ вечера переходит в утро, не больше |
| `day_cycle.satiety_start = 70` | int | Сытость в начале игры |
| `day_cycle.satiety_per_action = 10` | int | −сытость за дело |
| `day_cycle.satiety_night = 20` | int | −сытость за ночь |
| `day_cycle.satiety_full_at = 60` | int | Сытость, с которой утром +⚡ |
| `day_cycle.satiety_full_bonus = 1` | число | Это +⚡ |
| `day_cycle.satiety_hungry_at = 25` | int | Ниже этой сытости утром голод |
| `day_cycle.satiety_hungry_malus = 1` | число | −⚡ при голоде |
| `day_cycle.satiety_hungry_happiness = -2` | int | Изменение 😊 при голоде |
| `day_cycle.satiety_meal_base = 30` | int | Сытость блюда = `satiety_meal_base` + `satiety_meal_per_energy` × ⚡ блюда |
| `day_cycle.satiety_meal_per_energy = 15` | int | См. выше |
| `day_cycle.home_meal_daily = true` | bool | День без своей еды Финни ест дома меню недели (сытость, без монет) |
| `day_cycle.daily_activities = false` | bool | Ежедневные дела (холодильник, отдых дома): выключено |
| `day_cycle.shop_energy = 1` | число | ⚡ закупки в холодильник |
| `day_cycle.rest_energy = 1` | число | ⚡ «отдохнуть дома» |
| `day_cycle.rest_happiness = 2` | int | 😊 «отдохнуть дома» |
| `day_cycle.max_shifts_per_day` (в файле нет) | int, необязательный | Не больше стольких смен в день. Ключа нет — без ограничения |

### 3.2. `achievements` — награды (необязательный раздел)

Массив правил, в порядке показа на экране. Раздела нет — наград нет. Неизвестная метрика — ошибка контента при загрузке.

| Ключ | Тип | Смысл |
|---|---|---|
| `id` | string | Ключ награды (`first_shift`); по нему пишется `achievementEarned.args.id` |
| `title` | string | Название на экране («Первая смена») |
| `topic` | string | Тема экрана: `work`, `money`, `knowledge`, `finni` |
| `hint` | string | Что сделать одной фразой |
| `metric` | string | Что считается: `shifts`, `good_shifts`, `goals_bought`, `weeks_no_family_help`, `no_family_streak`, `goal_saved_max`, `lessons_done`, `pets_owned`, `stage` |
| `target` | int | Сколько нужно; награда получена, когда метрика ≥ `target` |

Сейчас в файле 12 наград (список и условия — [06-formuly.md](06-formuly.md), раздел 10.8).

## 4. Работа — `content/jobs.json`

Содержание мини-игр, уровень 1. Оплаты и ⚡ здесь нет — только ссылки на `economy.json → jobs`.

| Работа | Что в файле |
|---|---|
| `consultant` | `sets[]` — 4 набора по 3 товара (`items[]` с характеристиками), покупатель (`customer.line`, `budget`, `best_fit`, реплики `feedback_*`) |
| `accountant` | помощник бухгалтера студсовета — схема консультанта: `sets[]` — 3 набора (автобус, угощение, принтер), `customer` — староста со сметой; `texts` — подписи экрана вместо «товаров» и «сканера» (`sort_intro`, `check`, `check_wait`, `all_ok`, `pick`) |
| `lessons` (не работа) | урок после смены по id работы: `topic` (budget / savings / payments), `title`, `situation`, `understood` («что мы поняли»), `word` + `word_term` (Словарик), `choices[]` — 2–3: `label`, `effects` (`goal_share`, `need_share` — доля оплаты смены 0..1; `spend`; `happiness`), `finni` |
| `university` (не работа) | вуз Финни на доске «Требуется…»: `title`, `intro` (почему открыты финансовые работы), `cards[]` (`title`, `text`, `source` — настоящий источник, без ссылок), `adult_note` — адреса источников, только в разделе взрослого |
| `cashier` | `coins[]`, `bills[]`, `customers_per_shift` 2, `purchases[]` — 7 покупок (`item`, `price`, `paid_with`; `change` — для людей, сдачу считает код), `feedback` (`{diff}` — на сколько ошибся) |
| `gardener` | `beds` 6, `grid` [столбцы, строки], `max_dry_at_once`, пороги `great_share` / `ok_share`, строки итога, ходы `calm_turns` / `calm_wilt_turns` — игра только по ходам, часов нет (с 29.09) |
| `courier` | `orders[]` — 3 заказа (`tier`, `maze`, `map` — карта строками: `S` старт, `G` клиент, `.` дорога, буквы — стены; `order_card`, `parcels[]` с `why` у неверных), `walls` — буква → название стены, `wrong_turn_rule` |
| `programmer` | `tasks[]` — 3 задачи (`tier`, `device`, `goal`, `blocks[]` — палитра, `solution[]` — id блоков, могут повторяться, `hint_on_error`). Id задачи выбирает устройство в коде |

Игра читает эти поля при запуске (`WorldContent` → `JobGames`); ошибка в файле — сообщение с путём
до поля (`jobs.json → jobs.courier.orders[0].map: нужен ровно один S и один G`) до первого кадра.

## 5. Задания-события — `content/events.json`

| Поле | Что |
|---|---|
| `id`, `topic` | id и тема: `planning` или `savings` |
| `building` | Здание города, над которым горит «!» |
| `conditions` | Когда событие может появиться (неделя, ⚡, метка) |
| `title`, `situation` | Заголовок и ситуация для ребёнка |
| `options[]` | 2–3 варианта: `label`, `effects` (схема — `_effects_schema`), реплика Финни с объяснением |
| `_rules` | Частота (1–2 в неделю, одно событие не чаще раза в 4 недели), доступность вариантов |
| `_flags` | Метки, которые ставят события, и кто их читает |

Список всех событий с логикой и объяснениями — в
[07-obrazovatelnyy-kontent.md](07-obrazovatelnyy-kontent.md).

## 6. Прогресс

Прогресс — тоже свёртка журнала:

- **очки роста** — сумма `args.points` из записей `periodClosed` (закрытие недели);
- **стадия** — последний порог из `growth.stages[].min_points`, который набран;
- **опыт** — число записей `jobPayout` с `args.good = true`;
- **история недели** — записи журнала с этим `weekNo`: смены, покупки, события, счета;
- **день недели и сытость** (режим дней) — из `dayEnded` и `args.satiety` (2.2а);
- **награды** — записи `achievementEarned`; прогресс по метрике считается свёрткой, полученная награда в журнале одна.

Формулы — в [06-formuly.md](06-formuly.md).
