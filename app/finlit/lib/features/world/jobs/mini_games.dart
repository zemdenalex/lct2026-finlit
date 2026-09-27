import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import 'games/cashier_game.dart';
import 'games/consultant_game.dart';
import 'games/courier_game.dart';
import 'games/gardener_game.dart';
import 'games/programmer_game.dart';

/// Игра кончилась: оценка эффективности 0..1.
///
/// 🔴 Оценка влияет только на бонус сверху — ставка с карточки не
/// уменьшается от ошибок (`docs/game/job-cashier.md`, P4).
typedef MiniGameDone = void Function(double score);

/// Что экран смены передаёт мини-игре.
@immutable
class MiniGameArgs {
  const MiniGameArgs({
    required this.jobId,
    required this.onDone,
    this.variant,
    this.round = 0,
  });

  final String jobId;

  /// Уровень (курьер, программист) или null.
  final String? variant;

  /// Номер раунда для выбора контента «по кругу» (опыт = число смен).
  final int round;

  /// Вызвать один раз, когда ребёнок закончил смену.
  final MiniGameDone onDone;
}

typedef MiniGameBuilder = Widget Function(
    BuildContext context, MiniGameArgs args);

/// Запись реестра: подсказка «?» и сама игра.
@immutable
class MiniGame {
  const MiniGame({required this.help, required this.build});

  /// Текст «Как играть» для кнопки «?».
  final String help;

  final MiniGameBuilder build;
}

/// Реестр мини-игр по `jobId`. Новая работа — одна запись здесь и один файл
/// в `games/<job>_game.dart`. Нет записи — [placeholderGame].
const Map<String, MiniGame> miniGames = <String, MiniGame>{
  'cashier': MiniGame(help: cashierHelp, build: buildCashierGame),
  'consultant': MiniGame(help: consultantHelp, build: buildConsultantGame),
  'gardener': MiniGame(help: gardenerHelp, build: buildGardenerGame),
  'courier': MiniGame(help: courierHelp, build: buildCourierGame),
  'programmer': MiniGame(help: programmerHelp, build: buildProgrammerGame),
};

/// Игра для работы без своей мини-игры: одна кнопка «Сделать» (оценка 1).
const MiniGame placeholderGame = MiniGame(
  help: 'Эта работа пока без мини-игры: нажми «Сделать», и смена засчитана.',
  build: _buildPlaceholder,
);

MiniGame miniGameFor(String jobId) => miniGames[jobId] ?? placeholderGame;

Widget _buildPlaceholder(BuildContext context, MiniGameArgs args) =>
    _PlaceholderGame(args: args);

class _PlaceholderGame extends StatelessWidget {
  const _PlaceholderGame({required this.args});

  final MiniGameArgs args;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Здесь скоро будет мини-игра. Пока просто сделай работу.',
              style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: Gap.md),
          FilledButton.icon(
            key: const ValueKey<String>('game:placeholder:do'),
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(TapSize.primary)),
            onPressed: () => args.onDone(1),
            icon: const Icon(Icons.check_rounded),
            label: const Text('Сделать'),
          ),
        ],
      );
}
