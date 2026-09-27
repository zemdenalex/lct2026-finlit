import 'contract.dart';

/// Причина настроения Финни (карточка A12, ТЗ 2.5.10.3) — общая для
/// `WorldGame` и `FakeWorld`.
///
/// Правило: последнее, что **изменило** 😊 ([causeCode] — `reasonCode`
/// действия, [causeDelta] — на сколько), объясняет настроение. Нет такой
/// причины — фраза по уровню 😊. Итоги недели всегда меняют 😊 (остывание),
/// поэтому причина не тянется с прошлых недель.
MoodReason moodReasonFor({
  required int happiness,
  required WeekPhase phase,
  String? causeCode,
  int causeDelta = 0,
}) {
  if (causeCode != null && causeDelta != 0) {
    final bool up = causeDelta > 0;
    final MoodReason? cause = switch (causeCode) {
      'leisure.done' =>
        const MoodReason('mood.leisure', 'Финни отдохнул — настроение лучше.'),
      'buy.goal' =>
        const MoodReason('mood.goal', 'Цель достигнута — Финни очень рад!'),
      'buy.item' => const MoodReason('mood.new_thing', 'Обновка радует Финни.'),
      'pet.tap' =>
        const MoodReason('mood.pet', 'Питомец рядом — Финни веселее.'),
      'sleep.bonus' =>
        const MoodReason('mood.slept', 'Финни выспался — настроение лучше.'),
      'job.payout' => up
          ? null
          : const MoodReason(
              'mood.hard_shift', 'Финни постарался на смене и немного устал.'),
      'bills.family_help' => const MoodReason('mood.family_help',
          'Семье пришлось помочь со счетами — Финни неловко.'),
      'week.energy_out' =>
        const MoodReason('mood.tired', 'Силы кончились — Финни устал.'),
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
