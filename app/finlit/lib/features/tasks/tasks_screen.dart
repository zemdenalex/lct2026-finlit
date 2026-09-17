import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../domain/models/task.dart';
import 'allocate_task_screen.dart';
import 'numeric_task_screen.dart';
import 'order_task_screen.dart';

/// Список заданий (§2.5.8).
///
/// Задания сгруппированы по темам — §2.5.8.1 требует минимум три темы:
/// планирование бюджета, формирование сбережений, платежи и покупки.
/// Группировка идёт по [TaskTopic], а не по вручную собранным спискам:
/// новое задание появляется в своей теме само, одним JSON-файлом (§2.5.14).
class TasksScreen extends StatelessWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppState app = context.watch<AppState>();
    if (!app.ready) {
      return const Scaffold(body: Center(child: Text('Задания')));
    }
    final List<GameTask> tasks = app.game.availableTasks;

    return Scaffold(
      appBar: AppBar(title: const Text('Задания')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.md, Gap.md, Gap.md, Gap.xl),
          children: <Widget>[
            const Text(
              'Выбери задание. Монетки приходят за дела — и остаются твоими, '
              'что бы ни получилось.',
              style: TextStyle(fontSize: 16, color: AppColors.inkSoft),
            ),
            const SizedBox(height: Gap.md),
            if (tasks.isEmpty)
              const Text(
                'На этой неделе задания закончились. Новые появятся, '
                'когда начнётся следующая неделя.',
                style: TextStyle(fontSize: 18),
              ),
            for (final TaskTopic topic in TaskTopic.values) ...<Widget>[
              if (tasks.any((GameTask t) => t.topic == topic)) ...<Widget>[
                Semantics(
                  header: true,
                  child: Text(topic.title,
                      style: Theme.of(context).textTheme.titleLarge),
                ),
                const SizedBox(height: Gap.sm),
                for (final GameTask t
                    in tasks.where((GameTask t) => t.topic == topic)) ...<Widget>[
                  _TaskCard(task: t),
                  const SizedBox(height: Gap.sm),
                ],
                const SizedBox(height: Gap.md),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.task});

  final GameTask task;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${task.title}. ${kindTitle(task.kind)}. '
          'Награда ${task.reward}',
      excludeSemantics: true,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => openTask(context, task),
          child: Container(
            constraints: const BoxConstraints(minHeight: TapSize.primary),
            padding: const EdgeInsets.all(Gap.md),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line, width: 2),
            ),
            child: Row(
              children: <Widget>[
                Pictogram(kindPic(task.kind), size: 30,
                    color: AppColors.primary),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(task.title,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text('${kindTitle(task.kind)} · награда ${task.reward}',
                          style: const TextStyle(
                              fontSize: 15, color: AppColors.inkSoft)),
                    ],
                  ),
                ),
                const Pictogram(Pic.arrowRight,
                    size: 28, color: AppColors.inkSoft),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Открытие задания: у каждого вида свой проигрыватель.
Future<void> openTask(BuildContext context, GameTask task) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (BuildContext _) => taskPlayer(task)),
  );
}

Widget taskPlayer(GameTask task) => switch (task.kind) {
      TaskKind.allocate => AllocateTaskScreen(task: task),
      TaskKind.orderAndBuy => OrderTaskScreen(task: task),
      TaskKind.numericInput => NumericTaskScreen(task: task),
    };

/// Что предстоит делать — словами, до открытия задания.
String kindTitle(TaskKind kind) => switch (kind) {
      TaskKind.allocate => 'Разложить монетки',
      TaskKind.orderAndBuy => 'Расставить по очереди',
      TaskKind.numericInput => 'Посчитать',
    };

Pic kindPic(TaskKind kind) => switch (kind) {
      TaskKind.allocate => Pic.wallet,
      TaskKind.orderAndBuy => Pic.list,
      TaskKind.numericInput => Pic.calc,
    };
