import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../domain/world/contract.dart';
import '../../domain/world/fake_world.dart';

/// Состояние нового мира для экранов потока B.
///
/// 🔴 Экраны читают и делают всё через [world] (контракт
/// `domain/world/contract.dart`). Пока домен A2–A8 не влит — [FakeWorld];
/// подмена — одна строка в [WorldState.new].
class WorldState extends ChangeNotifier {
  WorldState([World? world]) : _world = world ?? FakeWorld();

  World _world;
  World get world => _world;

  ResourceSnapshot get snapshot => _world.snapshot;
  WeekPhase get phase => _world.phase;

  /// То, что выбрал ребёнок в онбординге (S0). Не часть домена: вид и имя
  /// не влияют на числа.
  WorldProfile profile = const WorldProfile();

  /// Последний итог действия — для карточки «почему» на экране.
  WorldResult? lastResult;

  /// Здание с событием недели («!» в городе, S2). 🟡 Заглушка на стороне
  /// экранов: в контракте пока нет событий (A7) — появятся, берём оттуда.
  String? eventBuildingId;

  void setEventBuilding(String? id) {
    eventBuildingId = id;
    notifyListeners();
  }

  /// Выполнить действие мира и перерисовать всех слушателей.
  WorldResult act(WorldResult Function(World w) action) {
    final WorldResult r = action(_world);
    lastResult = r;
    notifyListeners();
    return r;
  }

  void setProfile(WorldProfile p) {
    profile = p;
    notifyListeners();
  }

  /// Сброс к первому запуску (демо-панель, раздел взрослого).
  void reset([World? world]) {
    _world = world ?? FakeWorld();
    profile = const WorldProfile();
    lastResult = null;
    eventBuildingId = null;
    notifyListeners();
  }
}

/// Выбор ребёнка в онбординге.
@immutable
class WorldProfile {
  const WorldProfile({
    this.species = 'finni-a1',
    this.look = 1,
    this.childNick = '',
    this.finniName = 'Финни',
  });

  /// Вид Финни — id из `assets/registry.json → finni`.
  final String species;

  /// Облик 1..4 — тег `idle-N` в листе вида.
  final int look;

  final String childNick;
  final String finniName;

  /// Тег покоя в листе вида.
  String get idleTag => 'idle-$look';

  WorldProfile copyWith({
    String? species,
    int? look,
    String? childNick,
    String? finniName,
  }) =>
      WorldProfile(
        species: species ?? this.species,
        look: look ?? this.look,
        childNick: childNick ?? this.childNick,
        finniName: finniName ?? this.finniName,
      );
}

/// [WorldState] над деревом или null — для экранов, которые показывают и в
/// тестах без провайдера.
WorldState? maybeWorldState(BuildContext context, {bool listen = true}) {
  try {
    return Provider.of<WorldState>(context, listen: listen);
  } on ProviderNotFoundException {
    return null;
  }
}
