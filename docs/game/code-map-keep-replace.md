---
id: "code-map-keep-replace"
title: "Карта кода Саши (origin/main @ 548b5da): keep / extend / replace / new по файлам"
status: "🟡"
depends_on: ["state-model"]
related: ["scope-29-09", "content-contract", "open-questions", "acceptance-platform"]
tz: ["3.1.1", "3.1.3", "3.1.4", "3.2.1", "3.3.1", "3.3.2", "3.3.3", "3.3.4", "3.4.1", "3.4.2", "3.4.3", "3.4.4", "3.4.5"]
content: []
code: ["extend: app/finlit/lib/domain/game.dart", "extend: app/finlit/lib/domain/ledger/ledger_entry.dart", "extend: app/finlit/lib/domain/ledger/ledger_fold.dart", "replace: app/finlit/lib/domain/models/pet.dart", "replace: app/finlit/lib/features/home/home_screen.dart", "replace: app/finlit/lib/features/pet/pet_create_screen.dart", "replace: app/finlit/assets/content/economy.json", "keep: app/finlit/lib/data/storage.dart", "полный список — таблицы в теле узла"]
---

# Карта кода: что делаем с файлами Саши

## Что это

Решение Дениса 26.09: **ядро остаётся** — журнал операций, план против факта, задания, тесты,
документация (это очки жюри). **Мир поверх заменяется** — питомец-показатели, главный экран, магазин.
База — `origin/main` @ `548b5da`, работа в отдельной ветке (`feat/world-v2`). Читать код: `git show
origin/main:<путь>`. Все пути ниже — от `app/finlit/`.

`keep` — как есть · `extend` — дописываем · `replace` — переписываем · `new` — с нуля ·
**«затронут, не назначен»** — файл читает заменяемую модель, но спека статус не дала: решает
исполнитель вместе с Денисом, не молча.

## Правила

### domain/ — чистый Dart (`layering_test`)

| Файл | Статус | Что и почему | Узел |
|---|---|---|---|
| `lib/domain/ledger/ledger_entry.dart` | `extend` | новые `LedgerKind` и поля `free`, `energy`, `happiness` | [state-model](state-model.md) |
| `lib/domain/ledger/ledger_fold.dart` | `extend` | derived ресурсы, кошелёк `free` | [state-model](state-model.md) |
| `lib/domain/game.dart` | `extend` + `new` | `PeriodPhase` → state machine недели; `new` `Game.completeJob(jobId)`; `keep` `ActionResult`, `pocketMoneyReceived`, `outcomeOfPeriod` | [week-loop](week-loop.md) |
| `lib/domain/models/pet.dart` | `replace` | `PetMeters`, `Meter`, `PetSpecies` → `FinniLook`; `keep` `PetStage` | [finni-hero-look](finni-hero-look.md) |
| `lib/domain/models/profile.dart` | `extend` | поля `Profile` из [state-model](state-model.md) | [state-model](state-model.md) |
| `lib/domain/economy/period_rules.dart` | `keep` + `extend` | `PeriodRules`, `withinNorm`, 3 очка заботы; итоги S11; ⚠ `needsCovered` читает сытость | [growth-stages](growth-stages.md) |
| `lib/domain/economy/purchase_rules.dart` | `keep` / `extend` | нехватка, список ожидания; ⚠ `_wastedWarning` читает сытость | [shop-purchases](shop-purchases.md) |
| `lib/domain/economy/savings_rules.dart` | `keep` / `extend` | `forecast`, `previewWithdraw` — keep; цели — extend | [goals-savings](goals-savings.md) |
| `lib/domain/economy/finni_habits.dart` | `keep` | черновик плана на 3-й стадии | [screens-other](screens-other.md) |
| `lib/domain/economy/economy_config.dart` | `extend` | `unexpectedEvents` → `events.json`; читает старую схему (`trust`, `decay`) | [events](events.md) |
| `lib/domain/demo_autopilot.dart` | `extend` | новые состояния, смена через `completeJob` | [demo-mode](demo-mode.md) |
| `lib/domain/models/task.dart` | `keep` идею | `GameTask.forWeek` → варианты уровней; судьба заданий — К7 | [jobs-board](jobs-board.md) |
| `lib/domain/models/goal.dart`, `lib/domain/custom_goal.dart` | затронут, не назначен | цели `extend` по спеке; своя цель (ТЗ 2.5.7.1 разрешает) в спеке не упомянута | [goals-savings](goals-savings.md) |
| `lib/domain/models/envelope.dart`, `catalog_item.dart`, `lib/domain/content.dart`, `lib/domain/phrases.dart` | затронут, не назначен | каталог теряет `effect`; тексты — `copy.json` | — |

### data/, core/, features/

| Файл | Статус | Узел |
|---|---|---|
| `lib/data/storage.dart` | `keep` | [state-model](state-model.md) |
| `lib/data/content_loader.dart` | затронут, не назначен (новая схема `content/*.json`) | [content-contract](content-contract.md) |
| `lib/app_state.dart` | `keep` данные (`act`, `takeStageUp`); затронут заменой модели | [screen-home-room](screen-home-room.md) |
| `lib/core/feel.dart`, `lib/core/theme.dart` | `keep` (Onest, тема 18–20 sp) | [ui-sound-style](ui-sound-style.md) |
| `lib/core/finni_art.dart`, `lib/core/world_art.dart`, `lib/core/widgets.dart` | затронут, не назначен (читают `PetSpecies` / `PetMeters`) | [finni-hero-look](finni-hero-look.md) |
| `lib/core/icons.dart`, `lib/core/speaker.dart`, `lib/app.dart`, `lib/main.dart`, `lib/routes.dart` | не назначен (новые экраны потребуют маршрутов) | — |
| `lib/features/onboarding/onboarding_screen.dart` | `extend` | [onboarding](onboarding.md) |
| `lib/features/pet/pet_create_screen.dart` | `replace` | [finni-hero-look](finni-hero-look.md) |
| `lib/features/home/home_screen.dart` | `replace` раскладку, `keep` данные | [screen-home-room](screen-home-room.md) |
| `lib/features/plan/plan_screen.dart`, `plan_hints.dart` | `keep` | [screens-other](screens-other.md) |
| `lib/features/shop/shop_screen.dart` | `extend` | [shop-purchases](shop-purchases.md) |
| `lib/features/savings/savings_screen.dart` | `extend`; `coin_stepper.dart` — `keep` (образец ползунка) | [goals-savings](goals-savings.md) |
| `lib/features/progress/progress_screen.dart`, `glossary/glossary_screen.dart`, `settings/settings_screen.dart` | `keep` | [screens-other](screens-other.md) |
| `lib/features/adult/adult_screen.dart`, `parent_questions.dart` | `keep` | [adult-section](adult-section.md) |
| `lib/features/demo/demo_screen.dart` | `extend`; `expert_checklist.dart` — `keep` | [demo-mode](demo-mode.md) |
| `lib/features/tasks/task_scoring.dart` | `keep` логику (сдача) | [job-cashier](job-cashier.md) |
| `lib/features/tasks/tasks_screen.dart`, `allocate_task_screen.dart`, `numeric_task_screen.dart`, `order_task_screen.dart`, `task_kit.dart` | К7, не назначен | [open-questions](open-questions.md) |
| **new**: город S2, доска S6, мини-игры S7 × 5, результат S7r, досуг S8, зоомагазин S5, событие S10, симуляция, питомцы в комнате | `new` | узлы систем |

### assets/content/ и тесты

| Файл | Статус |
|---|---|
| `assets/content/economy.json` | `replace` → копия `content/*.json`; переносятся `planTolerance`, `wishThreshold`, тексты `unexpectedEvents` |
| `assets/content/goals.json` | `extend` (цели из `economy.json`) |
| `assets/content/catalog.json` | затронут (`effect` — сытость / чистота) |
| `assets/content/copy.json`, `glossary.json` | тексты `reasonCode` и термины; ⚠ `trust.grew` — старая модель |
| `assets/content/tasks/*.json` (13) | К7: числа сдачи → кассир, «где дешевле» → консультант, «Финни ошибается», «подарили монетки», «успеть к празднику» → события |
| `test/domain/layering_test.dart`, `ledger_is_the_only_source_test.dart` | `keep` |
| `test/domain/trust_economy_test.dart` | переписать на инвариант «никто без еды» — [bills-shortfall](bills-shortfall.md) |
| `test/domain/economy_walkthrough_test`, `period_rules_test`, `test/features/shop_screen_test`, `demo_test`; `regression_test` | обновить под новую модель |
| `test/content_valid_test.dart` | `extend`: схема новых файлов, BFS лабиринтов, ссылки событий |
| `test/russian_agreement_test.dart`, `manifest_privacy_test.dart`, `startup_path_test.dart`, `features/wish_tally_test.dart`, `support/test_content.dart` | `keep`; `test_content.dart` — затронут новой схемой |

### Платформа (вне спеки игры, `keep`)

`android/app/build.gradle.kts` — `minSdk = 26` (3.1.1); `AndroidManifest.xml` без опасных разрешений
(3.1.4, 3.4.4, `docs/zayavlenie-o-dannyh.md`); Flutter, одна кодовая база, CI `3.41.7` (3.2.1, 3.4.2);
подпись и RuStore — `docs/sborka-i-dostavka.md`, `docs/karta-rustore.md` (3.3.1–3.3.4); ключи вне git,
`key.properties` игнорируется (3.4.3); холодный старт — `tool/measure_startup.sh` (3.4.5); проверка на
телефоне с ОЗУ ≥ 3 ГБ — модель в отчёте (3.1.3).

## Приёмка

- [ ] Каждый файл «затронут, не назначен» получил статус до начала работы по нему (с Денисом).
- [ ] После замены модели нет ни одного чтения `PetMeters`, `PetSpecies`, `trust`, `decay`.
- [ ] CI зелёный: `dart format`, `flutter analyze`, `flutter test`.

## Не делать

- Не держать две модели (старые `PetMeters` / `trust` и новые ресурсы) — обновить читателей.
- Не удалять тесты — переписывать под новый инвариант.
- Не пушить в `main`.

## Ссылки

- [scope-29-09](scope-29-09.md) · [content-contract](content-contract.md) · [open-questions](open-questions.md) · [acceptance-platform](acceptance-platform.md)
