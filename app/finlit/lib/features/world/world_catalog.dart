/// Каталог нового мира для экранов: id → название, раздел, цена.
///
/// 🟡 Обход дыры в контракте: [World] не отдаёт названия и цены, а новых
/// позиций в `assets/content/` ещё нет. Числа — те же, что в `FakeWorld`
/// (Настя v13, P3). Когда A1 перенесёт каталог в `economy.json` (или контракт
/// получит каталог), файл заменяется загрузкой оттуда — экраны не меняются.
library;

enum CatalogSection { pet, transport, home, clothes, decor, snack }

class CatalogEntry {
  const CatalogEntry(this.id, this.title, this.section, this.price,
      {this.weeklyCost = 0});

  final String id;
  final String title;
  final CatalogSection section;
  final int price;

  /// Прибавка к недельному счёту со следующей недели: корм, аренда.
  final int weeklyCost;

  /// Покупается из ЦЕЛИ целиком (питомцы, транспорт, жильё).
  bool get isGoal =>
      section == CatalogSection.pet ||
      section == CatalogSection.transport ||
      section == CatalogSection.home;
}

const List<CatalogEntry> worldCatalog = <CatalogEntry>[
  CatalogEntry('pet_fish', 'Рыбка', CatalogSection.pet, 400, weeklyCost: 40),
  CatalogEntry('pet_hamster', 'Хомяк', CatalogSection.pet, 750, weeklyCost: 60),
  CatalogEntry('pet_turtle', 'Черепаха', CatalogSection.pet, 900,
      weeklyCost: 50),
  CatalogEntry('pet_kitten', 'Котёнок', CatalogSection.pet, 1800,
      weeklyCost: 120),
  CatalogEntry('pet_dog', 'Собака', CatalogSection.pet, 3200, weeklyCost: 180),
  CatalogEntry('transport_bike', 'Велосипед', CatalogSection.transport, 1800),
  CatalogEntry('transport_scooter', 'Самокат', CatalogSection.transport, 1800),
  CatalogEntry('transport_skateboard', 'Скейт', CatalogSection.transport, 1800),
  CatalogEntry('home_flat', 'Квартира', CatalogSection.home, 4000,
      weeklyCost: 400),
  CatalogEntry('home_house', 'Дом', CatalogSection.home, 12000,
      weeklyCost: 700),
  CatalogEntry('cloth_cap', 'Кепка', CatalogSection.clothes, 300),
  CatalogEntry('cloth_scarf', 'Шарф', CatalogSection.clothes, 350),
  CatalogEntry('cloth_hoodie', 'Толстовка', CatalogSection.clothes, 600),
  CatalogEntry('cloth_sneakers', 'Кроссовки', CatalogSection.clothes, 800),
  CatalogEntry('poster_city', 'Плакат «Город»', CatalogSection.decor, 200),
  CatalogEntry('poster_pets', 'Плакат «Питомцы»', CatalogSection.decor, 300),
  CatalogEntry('poster_music', 'Плакат «Музыка»', CatalogSection.decor, 450),
  CatalogEntry('plant_cactus', 'Кактус', CatalogSection.decor, 250),
  CatalogEntry('plant_flower', 'Цветок', CatalogSection.decor, 400),
  CatalogEntry('plant_floor', 'Напольное растение', CatalogSection.decor, 650),
  CatalogEntry('light_bulb', 'Лампочка', CatalogSection.decor, 300),
  CatalogEntry(
      'light_garland_short', 'Короткая гирлянда', CatalogSection.decor, 500),
  CatalogEntry(
      'light_garland_long', 'Длинная гирлянда', CatalogSection.decor, 750),
  CatalogEntry('snack', 'Перекус', CatalogSection.snack, 120),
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
