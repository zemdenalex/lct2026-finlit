import '../models/pet.dart';

/// Числа игровой экономики. Грузятся из assets/content/economy.json.
///
/// 🔴 Ни одно число экономики не живёт в виджетах. §3.2 ТЗ требует отделить
/// учебный контент от интерфейсного кода, а §5 п.6 — описать формулы;
/// и то и другое невозможно, если константы разбросаны по экранам.
class EconomyConfig {
  const EconomyConfig({
    required this.pocketMoney,
    required this.decay,
    required this.moodPerTask,
    required this.moodPerDeposit,
    required this.maxMoodFromTasks,
    required this.planTolerance,
    required this.unexpectedCost,
    required this.unexpectedPeriod,
    required this.startMeters,
    required this.needsThreshold,
    required this.wishThreshold,
    required this.scale,
  });

  /// Карманные в начале недели.
  final int pocketMoney;

  /// Затухание показателей при закрытии недели. Значения отрицательные.
  final PetMeters decay;

  /// Прибавка к настроению за каждое выполненное за неделю задание.
  ///
  /// 🔴 Ключевая правка экономики. Если настроение восстанавливается только
  /// покупками из «Хочу», то чем больше ребёнок откладывает, тем грустнее
  /// питомец — то есть продукт, который учит копить, наказывает за накопление.
  /// Настроение растёт от заданий и от взноса в копилку, поэтому отказ от
  /// необязательной покупки перестаёт быть наказуемым — ровно как требуют
  /// Термины ТЗ: «Отказ от такой покупки … не считается ошибкой пользователя».
  final int moodPerTask;

  /// Прибавка к настроению, если за неделю в копилку ушло больше нуля.
  final int moodPerDeposit;

  final int maxMoodFromTasks;

  /// Допустимое отклонение факта от плана по конверту, в монетках.
  final int planTolerance;

  /// Стоимость непредвиденного расхода (§2, специально спланированный кейс).
  final int unexpectedCost;

  /// На какой неделе наступает непредвиденный расход.
  final int unexpectedPeriod;

  /// Показатели питомца в начале игры.
  final PetMeters startMeters;

  /// Порог, с которого «Нужное закрыто»: обе шкалы ухода не ниже этого.
  final int needsThreshold;

  /// С какой цены необязательная вещь предлагает подождать до следующей
  /// недели. 🔴 Порог в монетках, а не во времени: по практике семей
  /// правило «ждать всегда» ломается на мелочах и перестаёт соблюдаться.
  final int wishThreshold;

  /// Множитель «числа покрупнее» для 9–11 лет. Базовый режим (7–8 лет)
  /// держит все суммы в пределах двадцати: сложение трёх слагаемых в пределах
  /// 20 — это первый класс, а деление 100 на три части — уже третий.
  final int scale;

  static EconomyConfig fromJson(Map<String, Object?> json, {int scale = 1}) {
    final Map<String, Object?> d =
        (json['decay']! as Map<Object?, Object?>).cast<String, Object?>();
    final Map<String, Object?> sm =
        (json['startMeters']! as Map<Object?, Object?>).cast<String, Object?>();
    return EconomyConfig(
      pocketMoney: (json['pocketMoney']! as int) * scale,
      decay: PetMeters(
        fullness: d['fullness']! as int,
        cleanliness: d['cleanliness']! as int,
        mood: d['mood']! as int,
      ),
      moodPerTask: json['moodPerTask']! as int,
      moodPerDeposit: json['moodPerDeposit']! as int,
      maxMoodFromTasks: json['maxMoodFromTasks']! as int,
      planTolerance: (json['planTolerance']! as int) * scale,
      unexpectedCost: (json['unexpectedCost']! as int) * scale,
      unexpectedPeriod: json['unexpectedPeriod']! as int,
      startMeters: PetMeters(
        fullness: sm['fullness']! as int,
        cleanliness: sm['cleanliness']! as int,
        mood: sm['mood']! as int,
      ),
      needsThreshold: json['needsThreshold']! as int,
      wishThreshold: (json['wishThreshold']! as int) * scale,
      scale: scale,
    );
  }
}
