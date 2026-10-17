import '../../domain/phrases.dart';
import '../../domain/world/goal_eta.dart';

/// Срок до цели одной короткой строкой — для списка целей при выборе
/// (путь ребёнка 16.10, дефект 11: «Собака 3200» выглядела так же близкой,
/// как «Рыбка 400»). Расчёт — [goalEta] (ТЗ 2.5.7.4, `06-formuly.md` §5.1),
/// здесь только слова.
///
/// null — срока пока нет (ни одного взноса в копилку): под списком тогда одна
/// строка [goalEtaNoDeposit], а не одно и то же у каждой цели.
String? goalEtaShort(GoalEta? e) {
  if (e == null) return 'накоплено уже хватает';
  final int? weeks = e.weeks;
  if (weeks == null) return null;
  return 'примерно $weeks ${Phrases.weekWord(weeks)}';
}

/// Почему срока нет — пока не было ни одного взноса.
const String goalEtaNoDeposit =
    'Срок посчитаем после первого взноса в копилку — по тому, сколько '
    'получается откладывать.';
