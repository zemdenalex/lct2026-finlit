import 'contract.dart';

/// Причина настроения Финни (карточка A12, ТЗ 2.5.10.3) — общая для
/// `WorldGame` и `FakeWorld`.
///
/// Правило: последнее, что **изменило** 😊 или **закрыло неделю**, объясняет
/// настроение. [causeCode] — код причины, [causeDelta] — на сколько 😊
/// изменилось.
///
/// Причины, которые называются даже без изменения 😊 (в файле
/// `energy.exhausted.happiness` = 0, а нехватка без помощи семьи 😊 не
/// штрафует):
/// - `week.energy_out` — силы кончились → `mood.tired`;
/// - итоги недели по старшинству: `bills.family_help` → `bills.from_goal`
///   (нехватку закрыли из копилки) → `bills.downgraded` (на еду не хватило,
///   взяли простую) → `week.tired` (неделя кончилась по ⚡).
///
/// Обычные итоги недели (`week.closed`) без изменения 😊 причиной не
/// считаются: тогда фраза по уровню 😊, прошлая неделя не тянется.
MoodReason moodReasonFor({
  required int happiness,
  required WeekPhase phase,
  String? causeCode,
  int causeDelta = 0,
}) {
  if (causeCode != null) {
    final bool up = causeDelta > 0;
    final bool changed = causeDelta != 0;
    final MoodReason? cause = switch (causeCode) {
      // Называются всегда.
      'week.energy_out' =>
        const MoodReason('mood.tired', 'Силы кончились — Финни устал.'),
      'bills.family_help' => const MoodReason('mood.family_help',
          'Семье пришлось помочь со счетами — Финни неловко.'),
      'bills.from_goal' => const MoodReason('mood.shortfall_goal',
          'На счета не хватило — пришлось взять из копилки. Финни переживает.'),
      'bills.downgraded' => const MoodReason(
          'mood.shortfall_food', 'На счета не хватило — Финни ел простую еду.'),
      'week.tired' => const MoodReason('mood.tired_week',
          'Силы кончились раньше сна — Финни не отдохнул как следует.'),
      // Остальные — только если 😊 изменилось.
      _ when !changed => null,
      // Последствия выбора в событии (`event.*`) — те же причины, что у
      // обычных досуга и покупок: последней 😊 меняет именно эта запись.
      'leisure.done' ||
      'event.leisure' =>
        const MoodReason('mood.leisure', 'Финни отдохнул — настроение лучше.'),
      'buy.goal' ||
      'event.goal_discount' =>
        const MoodReason('mood.goal', 'Цель достигнута — Финни очень рад!'),
      'buy.item' ||
      'event.buy' =>
        const MoodReason('mood.new_thing', 'Обновка радует Финни.'),
      'pet.tap' =>
        const MoodReason('mood.pet', 'Питомец рядом — Финни веселее.'),
      'sleep.bonus' =>
        const MoodReason('mood.slept', 'Финни выспался — настроение лучше.'),
      'job.payout' => up
          ? null
          : const MoodReason(
              'mood.hard_shift', 'Финни постарался на смене и немного устал.'),
      'week.closed' => up
          ? const MoodReason('mood.week_good',
              'Неделя удалась: еда, дом и питомцы радуют Финни.')
          : const MoodReason(
              'mood.cooling',
              'Неделя прошла, и радость немного остыла. Отдых, питомец или '
                  'обновка её вернут.'),
      'event.choice' => up
          ? const MoodReason(
              'mood.event_good', 'Финни доволен тем, как всё вышло.')
          : const MoodReason('mood.event_bad',
              'Финни немного расстроен из-за того, что случилось.'),
      _ => null,
    };
    if (cause != null) return cause;
  }
  if (phase == WeekPhase.onboarding) {
    return const MoodReason(
        'mood.new_home', 'Финни только переехал — всё новое и интересно.');
  }
  if (happiness >= 70) {
    return const MoodReason('mood.high', 'Финни в отличном настроении.');
  }
  if (happiness <= 30) {
    return const MoodReason('mood.low',
        'Финни грустно. Отдых, питомец или обновка поднимут настроение.');
  }
  return MoodReason.neutral;
}

/// Код причины настроения для итогов недели — одно правило старшинства для
/// свёртки журнала и `FakeWorld`.
String weekClosedMoodCause({
  required int fromFamily,
  required int fromGoal,
  required bool downgraded,
  required WeekEnd? endedBy,
}) {
  if (fromFamily > 0) return 'bills.family_help';
  if (fromGoal > 0) return 'bills.from_goal';
  if (downgraded) return 'bills.downgraded';
  if (endedBy == WeekEnd.energyOut) return 'week.tired';
  return 'week.closed';
}
