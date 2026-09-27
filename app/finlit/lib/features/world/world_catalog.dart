/// Каталог нового мира для экранов: id → название, раздел, цена.
///
/// 🟡 Обход дыры в контракте: [World] не отдаёт названия и цены, а новых
/// позиций в `assets/content/` ещё нет. Числа — те же, что в `FakeWorld`
/// (Настя v13, P3). Когда A1 перенесёт каталог в `economy.json` (или контракт
/// получит каталог), файл заменяется загрузкой оттуда — экраны не меняются.
library;

enum CatalogSection { pet, transport, home, clothes, decor, snack, food }

class CatalogEntry {
  const CatalogEntry(this.id, this.title, this.section, this.price,
      {this.weeklyCost = 0, this.happiness = 0, this.energy = 0, this.perk});

  final String id;
  final String title;
  final CatalogSection section;
  final int price;

  /// Прибавка к недельному счёту со следующей недели: корм, аренда.
  final int weeklyCost;

  /// 😊: питомец, еда, жильё — в неделю; одежда — в первую неделю (потом угасает);
  /// декор — один раз.
  final int happiness;

  /// ⚡: перекус — сразу; еда — прибавка на следующую неделю; жильё — к
  /// запасу каждой недели.
  final double energy;

  /// Что ещё даёт питомец (перк), одной фразой.
  final String? perk;

  /// Покупается из ЦЕЛИ целиком (питомцы, транспорт, жильё).
  bool get isGoal =>
      section == CatalogSection.pet ||
      section == CatalogSection.transport ||
      section == CatalogSection.home;
}

/// Декор: +3 😊 один раз за новый предмет.
const int _decorHappiness = 3;

const String _transportPerk = 'Открывает работу курьера, смены легче';

/// Плата за стартовую комнату в неделю — от неё считается разница, когда
/// ребёнок копит на квартиру или дом. Сама комната не цель и в каталоге
/// не продаётся.
const int roomWeeklyCost = 250;

/// Уровень еды, с которого начинается игра.
const String defaultFoodId = 'food_simple';

const List<CatalogEntry> worldCatalog = <CatalogEntry>[
  CatalogEntry('pet_fish', 'Рыбка', CatalogSection.pet, 400,
      weeklyCost: 40, happiness: 3, perk: 'Настроение остывает медленнее'),
  CatalogEntry('pet_hamster', 'Хомяк', CatalogSection.pet, 750,
      weeklyCost: 60, happiness: 4, perk: 'Радость за ранний сон'),
  CatalogEntry('pet_turtle', 'Черепаха', CatalogSection.pet, 900,
      weeklyCost: 50, happiness: 4, perk: 'Ранний сон бережёт больше ⚡'),
  CatalogEntry('pet_kitten', 'Котёнок', CatalogSection.pet, 1800,
      weeklyCost: 120,
      happiness: 6,
      perk: 'Консультанту платят на 10 % больше'),
  CatalogEntry('pet_dog', 'Собака', CatalogSection.pet, 3200,
      weeklyCost: 180,
      happiness: 7,
      perk: 'Открывает работу «Выгульщик собак»'),
  CatalogEntry('transport_bike', 'Велосипед', CatalogSection.transport, 1800,
      perk: _transportPerk),
  CatalogEntry('transport_scooter', 'Самокат', CatalogSection.transport, 1800,
      perk: _transportPerk),
  CatalogEntry('transport_skateboard', 'Скейт', CatalogSection.transport, 1800,
      perk: _transportPerk),
  CatalogEntry('home_flat', 'Квартира', CatalogSection.home, 4000,
      weeklyCost: 400, happiness: 4, energy: 1),
  CatalogEntry('home_house', 'Дом', CatalogSection.home, 12000,
      weeklyCost: 700, happiness: 8, energy: 2),
  CatalogEntry('cloth_cap', 'Кепка', CatalogSection.clothes, 300, happiness: 6),
  CatalogEntry('cloth_scarf', 'Шарф', CatalogSection.clothes, 350,
      happiness: 6),
  CatalogEntry('cloth_hoodie', 'Толстовка', CatalogSection.clothes, 600,
      happiness: 9),
  CatalogEntry('cloth_sneakers', 'Кроссовки', CatalogSection.clothes, 800,
      happiness: 11),
  CatalogEntry('poster_city', 'Плакат «Город»', CatalogSection.decor, 200,
      happiness: _decorHappiness),
  CatalogEntry('poster_pets', 'Плакат «Питомцы»', CatalogSection.decor, 300,
      happiness: _decorHappiness),
  CatalogEntry('poster_music', 'Плакат «Музыка»', CatalogSection.decor, 450,
      happiness: _decorHappiness),
  CatalogEntry('plant_cactus', 'Кактус', CatalogSection.decor, 250,
      happiness: _decorHappiness),
  CatalogEntry('plant_flower', 'Цветок', CatalogSection.decor, 400,
      happiness: _decorHappiness),
  CatalogEntry('plant_floor', 'Напольное растение', CatalogSection.decor, 650,
      happiness: _decorHappiness),
  CatalogEntry('light_bulb', 'Лампочка', CatalogSection.decor, 300,
      happiness: _decorHappiness),
  CatalogEntry(
      'light_garland_short', 'Короткая гирлянда', CatalogSection.decor, 500,
      happiness: _decorHappiness),
  CatalogEntry(
      'light_garland_long', 'Длинная гирлянда', CatalogSection.decor, 750,
      happiness: _decorHappiness),
  CatalogEntry('snack', 'Перекус', CatalogSection.snack, 120, energy: 1),
  CatalogEntry('food_simple', 'Простая еда', CatalogSection.food, 200,
      happiness: 1),
  CatalogEntry('food_regular', 'Обычная еда', CatalogSection.food, 300,
      happiness: 3, energy: 1),
  CatalogEntry('food_tasty', 'Вкусная еда', CatalogSection.food, 450,
      happiness: 7, energy: 2),
];

/// Позиция по id или null.
CatalogEntry? catalogEntry(String id) {
  for (final CatalogEntry e in worldCatalog) {
    if (e.id == id) return e;
  }
  return null;
}

/// Название по id; неизвестный id — как есть.
String catalogTitle(String id) => catalogEntry(id)?.title ?? id;

/// Позиции раздела в порядке каталога.
List<CatalogEntry> catalogSection(CatalogSection s) => <CatalogEntry>[
      for (final CatalogEntry e in worldCatalog)
        if (e.section == s) e
    ];

// ─────────── B8 · досуг (S8): отдельный блок, правит карточка B8 ───────────

/// Вариант досуга для превью «до выбора» (S8, `docs/game/leisure.md`).
///
/// 🟡 Обход дыры в контракте: `World.leisure` не отдаёт цену до действия.
/// Числа — как в `FakeWorld` (v13). ⚡ — **база без +1 «на жизнь»** и без
/// множителя от 😊, 😊 — без недельного колпака: на экране они примерные
/// («≈»), точные показывает итог действия (`WorldResult`).
class LeisureEntry {
  const LeisureEntry(
      this.kind, this.title, this.price, this.baseEnergy, this.happiness);

  /// `park`, `cafe`, `cinema`, `pet_play` — аргумент `World.leisure`.
  final String kind;
  final String title;
  final int price;
  final double baseEnergy;
  final int happiness;
}

/// «На жизнь»: сверху любой цены ⚡ досуга (`energy.living_drain_per_action`).
const double leisureLivingDrain = 1;

const List<LeisureEntry> leisureCatalog = <LeisureEntry>[
  LeisureEntry('park', 'Парк', 0, 1, 6),
  LeisureEntry('cafe', 'Кафе с друзьями', 200, 1, 9),
  LeisureEntry('cinema', 'Кино с друзьями', 300, 2, 12),
  LeisureEntry('pet_play', 'Игра с питомцем', 0, 1, 4),
];

/// Досуг по виду или null.
LeisureEntry? leisureEntry(String kind) {
  for (final LeisureEntry e in leisureCatalog) {
    if (e.kind == kind) return e;
  }
  return null;
}

// ─────────── конец блока B8 ───────────
