/// Тема задания (§2.5.8.1 — минимум три темы).
enum TaskTopic {
  budget('Планирую бюджет'),
  savings('Коплю'),
  payments('Покупаю');

  const TaskTopic(this.title);
  final String title;

  static TaskTopic byId(String id) =>
      TaskTopic.values.firstWhere((TaskTopic t) => t.name == id);
}

/// Тип сценария задания — определяет, какой виджет его играет.
///
/// 🔴 Типов намеренно три, а не шесть. ТЗ §2.6 требует шесть **заданий**
/// по трём темам, а не шесть механик. Каждый тип переиспользуется дважды —
/// это и экономит неделю работы, и доказывает утверждение «новое задание =
/// один JSON-файл» лучше, чем six разных виджетов.
enum TaskKind {
  /// Разложить сумму по конвертам или по вариантам.
  allocate,

  /// Расставить покупки по очерёдности и купить в своём порядке.
  orderAndBuy,

  /// Ввести число: сдача, срок, выгода.
  numericInput,
}

/// Задание или мини-сценарий (§2.5.8).
///
/// ТЗ §2.5.8.2 требует «игровую ситуацию с выбором и последствиями», которая
/// «не ограничивается выбором ответа из предложенных вариантов». Поэтому
/// ни один тип не является тестом с вариантами: ребёнок раскладывает,
/// упорядочивает или считает.
class GameTask {
  const GameTask({
    required this.id,
    required this.topic,
    required this.kind,
    required this.title,
    required this.prompt,
    required this.reward,
    required this.params,
    required this.explainAny,
    required this.explainBest,
    this.repeatable = true,
  });

  final String id;
  final TaskTopic topic;
  final TaskKind kind;
  final String title;

  /// Условие задания, короткой фразой.
  final String prompt;

  final int reward;
  final Map<String, Object?> params;

  /// Объяснение, которое выдаётся **при любом исходе** (§2.5.8.3).
  final String explainAny;

  /// Дополнение, если ребёнок нашёл лучший вариант. Не «правильно» —
  /// у большинства заданий нет одного правильного ответа.
  final String explainBest;

  /// Задание можно проходить повторно с другими числами.
  ///
  /// Иначе к 4–5 неделе активных заданий не остаётся, а §2.5.3.1 требует,
  /// чтобы активное задание было видно на главном экране всегда.
  final bool repeatable;

  static GameTask fromJson(Map<String, Object?> json, {int scale = 1}) =>
      GameTask(
        id: json['id']! as String,
        topic: TaskTopic.byId(json['topic']! as String),
        kind: TaskKind.values.byName(json['kind']! as String),
        title: json['title']! as String,
        prompt: json['prompt']! as String,
        reward: (json['reward']! as int) * scale,
        params: (json['params']! as Map<Object?, Object?>).cast<String, Object?>(),
        explainAny: json['explainAny']! as String,
        explainBest: json['explainBest']! as String,
        repeatable: (json['repeatable'] ?? true) as bool,
      );
}
