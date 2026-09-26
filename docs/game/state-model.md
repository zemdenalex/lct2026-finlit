---
id: "state-model"
title: "Модель состояния: Profile + append-only журнал, всё остальное derived"
status: "🟢"
depends_on: ["content-contract"]
related: ["week-loop", "money-envelopes-wallet", "resources-energy-happiness", "code-map-keep-replace", "bills-shortfall"]
tz: ["2.5.4.3", "2.5.13.1", "3.1.5", "3.2.2", "3.4.1", "3.4.7", "A.11"]
content: []
code: ["keep: app/finlit/lib/data/storage.dart", "extend: app/finlit/lib/domain/ledger/ledger_entry.dart", "extend: app/finlit/lib/domain/ledger/ledger_fold.dart", "extend: app/finlit/lib/domain/models/profile.dart", "replace: app/finlit/lib/domain/models/pet.dart", "keep: app/finlit/test/domain/layering_test.dart", "keep: app/finlit/test/domain/ledger_is_the_only_source_test.dart"]
---

# Модель состояния

## Что это

Хранятся только `Profile` и append-only журнал `List<LedgerEntry>`. Баланс, конверты, ⚡, 😊, стадия
и итоги недели **не хранятся — их сворачивает** `LedgerFold` (`keep`, решение 15.09 «журнал причин
вместо хранимых чисел»). Поэтому баланс не меняется без записи с причиной (ТЗ 2.5.4.3), а после
перезапуска всё восстанавливается (ТЗ 2.5.13.1). Ядро — чистый Dart, `layering_test` сохраняется.

## Правила

```dart
// ── хранится ──
class Profile {
  String nick;               // ник ребёнка, 1–16 символов; не реальное имя (ТЗ 3.5.1)
  String finniName;          // по умолчанию «Финни» (ТЗ 2.5.2.2)
  FinniLook look;            // colorId × accessoryId; стадия — derived
  String? activeGoalId;      // одна активная цель; первую выбирает ребёнок
  Map<int, Plan> plans;      // план по номеру недели (keep: `plans`)
  String homeId;             // стартовое — economy.json → homes.start
  String? activePetId;       // один активный питомец; смена не сбрасывает счётчик тапов
  Set<String> unlockedTerms; // keep
  Map<String, int> wishList; // keep: список ожидания
  int wishKept, wishDropped; // keep
  bool isDemo;               // keep
  Settings settings;         // keep: звук, анимация, крупные числа
}
class FinniLook { String colorId; String accessoryId; }      // 3 × 3 = 9 (ТЗ 2.6)

class LedgerEntry {          // keep + новые поля
  String id; int weekNo; LedgerKind kind; String reasonCode;  // reasonCode → copy.json
  Envelope? envelope;        // need | want | goal
  int coins;                 // изменение конверта need/want
  int goal;                  // изменение конверта ЦЕЛЬ (сейчас поле `savings`)
  int unallocated;           // keep: карманные, которые ждут плана
  int free;                  // new: кошелёк заработка — отдельно от unallocated
  int energy;                // new: изменение ⚡ (⚡ дробная внутри — см. open-questions)
  int happiness;             // new: изменение 😊 (вместо `meters`)
  Map<String, Object?> args; // id работы, события, товара, сумма — для текста истории
}

enum LedgerKind {
  // keep
  pocketMoney, planConfirmed, purchase, purchaseDeclined, envelopeMove,
  savingsDeposit, savingsWithdraw, periodClosed, wishAdded, wishKept, wishDropped, goalFulfilled,
  // new
  weekStarted, billPaid, billMissed, jobStarted, jobPayout, goalSliderDeposit,
  leisure, sleep, energyOut, eventShown, eventChoice,
  petBought, transportBought, homeBought, itemOwned, activePetChanged, petTapHappiness,
  familyHelp, simulationRun, parentBonus, stageChanged,
  // remove/migrate: taskReward → jobPayout; unexpectedCost/unexpectedDeferred → eventChoice;
  //   weeklyDecay (сытость/чистота) → нет; parentUnlockedTask → open-questions К4
}

// ── derived (LedgerFold) ──
class Resources { int money; int energy; int happiness; } // money = need + want + free + unallocated
class Envelopes { int need; int want; int goal; }          // goal = накоплено (ТЗ 2.5.3.1)
class Wallet { Envelopes envelopes; int unallocated; int free; }
class Finni { String name; FinniLook look; PetStage stage;
  int mood;           // = Resources.happiness, 0–100
  String moodReason;  // последняя запись с happiness ≠ 0 → текст из copy.json (ТЗ 2.5.10.3)
}
class OwnedPet { String speciesId; int boughtWeek; }       // derived из petBought
class History { List<LedgerEntry> entries; }               // view: по неделям, текст из copy.json
```

`Week`, `Plan`, `Bill` — в [week-loop](week-loop.md). Классы контента (`Goal`, `Pet`, `Perk`, `Job`,
`GameEvent`) строятся **по полям файлов** `content/*.json`, а не по иллюстрации из спеки
(например, у питомца `food_per_week`, а не `upkeep`) — см. [content-contract](content-contract.md).

**Хранение (`keep`):** `data/storage.dart`, один JSON-файл `{profile, ledger}` в каталоге приложения.
Сеть не используется (ТЗ 3.1.5, 3.2.2). Миграция старых профилей: запись с неизвестным `kind`
пропускается и считается в «нечитаемых», приложение не падает (как в `regression_test.dart`).

### Что сломается при замене модели

Обновить, а не держать две модели: `domain/models/pet.dart` (`PetMeters`, `Meter`) и всё, что
читает сытость и чистоту — `purchase_rules.dart` (`_wastedWarning`), `period_rules.dart`
(`needsCovered`), `catalog.json` (`effect`), старый `economy.json` (`decay`, `startMeters`,
`needsThreshold`). Тесты: `economy_walkthrough_test`, `period_rules_test`, `shop_screen_test`,
`regression_test`, `demo_test`, `ledger_is_the_only_source_test`. Также читают `PetSpecies` /
`PetMeters`: `core/finni_art.dart`, `core/widgets.dart`, `core/world_art.dart`, `app_state.dart`
(статус — в [code-map-keep-replace](code-map-keep-replace.md)).

## Приёмка

- [ ] Нет ни одного хранимого поля баланса, ⚡, 😊, стадии — только `Profile` + журнал.
- [ ] `ledger_is_the_only_source_test` и `layering_test` зелёные (`domain/` без Flutter, ТЗ 3.4.1).
- [ ] Покупка → закрыть приложение → открыть: баланс, цель, история, стадия те же (ТЗ 2.5.13.1).
- [ ] Режим полёта: полный сценарий проходит, сетевых вызовов нет (ТЗ 3.1.5).
- [ ] Старый профиль с неизвестным `kind` открывается, запись считается «нечитаемой».
- [ ] Автотесты (ТЗ 3.4.7): формулы, state machine, лимит смен, ползунок, неоплаченные счета, отсутствие минуса, перезапуск.

## Не делать

- Не менять числа мимо журнала «для скорости» — ни в демо, ни в тестах.
- Не хранить ⚡ и 😊 как поля профиля.

## Ссылки

- [week-loop](week-loop.md) · [money-envelopes-wallet](money-envelopes-wallet.md) · [resources-energy-happiness](resources-energy-happiness.md) · [bills-shortfall](bills-shortfall.md) · [code-map-keep-replace](code-map-keep-replace.md)
