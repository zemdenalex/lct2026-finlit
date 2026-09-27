/// Названия целей для карточки «Цель» в комнате.
///
/// 🟡 Обход дыры в контракте: [World] не отдаёт название и цену цели по id,
/// а в `assets/content/` новых целей ещё нет. Когда A1 перенесёт каталог
/// в JSON (или контракт получит `goalInfo`), таблица удаляется.
const Map<String, String> goalTitles = <String, String>{
  'pet_fish': 'Рыбка',
  'pet_hamster': 'Хомяк',
  'pet_turtle': 'Черепаха',
  'pet_kitten': 'Котёнок',
  'pet_dog': 'Собака',
  'transport_bike': 'Велосипед',
  'transport_scooter': 'Самокат',
  'transport_skateboard': 'Скейт',
  'home_flat': 'Квартира',
  'home_house': 'Дом',
};

String goalTitle(String id) => goalTitles[id] ?? id;
