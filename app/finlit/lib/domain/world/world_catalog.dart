import 'contract.dart';
import 'world_config.dart';

/// Каталог нового мира из [WorldConfig] (карточка A11) — общий для
/// `WorldGame` и `FakeWorld`, чтобы цены на экране и списание в `buy` брались
/// из одного места.
///
/// [leisureEnergy] — цена досуга в ⚡ **сейчас** (с 😊 и «на жизнь»): её
/// считает мир, каталог только кладёт в [WorldCatalogItem.energy] со знаком
/// минус.
List<WorldCatalogItem> catalogFromConfig(
  WorldConfig c, {
  required double Function(WorldLeisure l) leisureEnergy,
}) {
  final List<WorldJob> transportJobs =
      c.jobs.where((WorldJob j) => j.needs == 'transport').toList();
  final String transportPerk = transportJobs.isEmpty
      ? 'Смены на ⚡ легче'
      : 'Открывает работу «${_baseTitle(transportJobs.first.title)}», '
          'смены на ⚡ легче';

  return <WorldCatalogItem>[
    for (final WorldPet p in c.pets)
      WorldCatalogItem(
        id: p.id,
        title: p.title,
        category: WorldCatalogCategory.pet,
        price: p.price,
        weeklyCost: p.foodPerWeek,
        happiness: p.happinessPerWeek,
        perk: _petPerk(c, p.id),
      ),
    for (final MapEntry<String, String> t in c.transports.entries)
      WorldCatalogItem(
        id: t.key,
        title: t.value,
        category: WorldCatalogCategory.transport,
        price: c.transportPrice,
        perk: transportPerk,
      ),
    for (final WorldHome h in c.homes)
      if (h.isGoal)
        WorldCatalogItem(
          id: h.id,
          title: h.title,
          category: WorldCatalogCategory.home,
          price: h.price,
          weeklyCost: h.weeklyCost,
          happiness: h.happinessPerWeek,
          energy: h.energyPerWeek,
        ),
    for (final WorldItem i in c.clothes)
      WorldCatalogItem(
        id: i.id,
        title: i.title,
        category: WorldCatalogCategory.clothes,
        price: i.price,
        happiness: i.happinessByWeek.isEmpty ? 0 : i.happinessByWeek.first,
        happinessByWeek: i.happinessByWeek,
      ),
    for (final WorldItem i in c.decor)
      WorldCatalogItem(
        id: i.id,
        title: i.title,
        category: WorldCatalogCategory.decor,
        price: i.price,
        happiness: i.happinessByWeek.isEmpty ? 0 : i.happinessByWeek.first,
      ),
    WorldCatalogItem(
      id: c.snackId,
      title: 'Перекус',
      category: WorldCatalogCategory.snack,
      price: c.snackPrice,
      energy: c.snackEnergyNow,
      weeklyLimit: c.snackMaxPerWeek,
    ),
    for (final WorldFood f in c.foods)
      WorldCatalogItem(
        id: f.id,
        title: f.title,
        category: WorldCatalogCategory.food,
        price: f.price,
        weeklyCost: f.price * c.mealsPerWeek,
        happiness: f.happiness,
        energy: f.energyNow,
        weeklyLimit: c.mealsPerWeek,
      ),
    for (final WorldLeisure l in c.leisure)
      WorldCatalogItem(
        id: l.id,
        title: l.title,
        category: WorldCatalogCategory.leisure,
        price: l.price,
        happiness: l.happiness,
        energy: -leisureEnergy(l),
        requires: l.requires,
        requiresText: l.needsPet ? 'Нужен питомец' : null,
      ),
  ];
}

/// Позиция по id.
WorldCatalogItem? findCatalogItem(List<WorldCatalogItem> catalog, String id) {
  for (final WorldCatalogItem i in catalog) {
    if (i.id == id) return i;
  }
  return null;
}

/// «Курьер · близко» → «Курьер».
String _baseTitle(String title) => title.split(' · ').first;

/// Перк питомца одной фразой — из тех же полей конфига, что исполняет мир.
String? _petPerk(WorldConfig c, String petId) {
  final List<String> out = <String>[];
  final ({String jobId, double mult})? pay = c.payPerks[petId];
  if (pay != null) {
    WorldJob? job;
    for (final WorldJob j in c.jobs) {
      if (j.id == pay.jobId) job = j;
    }
    final int pct = ((pay.mult - 1) * 100).round();
    out.add('${job == null ? pay.jobId : _baseTitle(job.title)}: '
        'оплата +$pct %');
  }
  if (c.sleepHappinessPerks.containsKey(petId)) {
    out.add('ранний сон радует больше');
  }
  if (c.sleepCarryPerks.containsKey(petId)) {
    out.add('ранний сон бережёт больше ⚡');
  }
  if (c.decayPerks.containsKey(petId)) {
    out.add('радость остывает медленнее');
  }
  for (final WorldJob j in c.jobs) {
    if (j.needs == petId) out.add('открывает работу «${_baseTitle(j.title)}»');
  }
  if (out.isEmpty) return null;
  final String s = out.join(', ');
  return s[0].toUpperCase() + s.substring(1);
}
