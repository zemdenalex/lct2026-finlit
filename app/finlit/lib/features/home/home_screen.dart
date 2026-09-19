import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../core/feel.dart';
import '../../core/finni_art.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/economy/savings_rules.dart';
import '../../domain/game.dart';
import '../../domain/ledger/ledger_fold.dart';
import '../../domain/models/envelope.dart';
import '../../domain/models/goal.dart';
import '../../domain/models/pet.dart';
import '../../domain/models/task.dart';
import '../../routes.dart';

/// Главный экран (§2.5.3).
///
/// Требование пункта дословно: питомец, доступный баланс, сумма накоплений,
/// текущая цель, основные показатели состояния и активное задание видны
/// **одновременно, без сложной навигации**. Поэтому здесь один скролл без
/// вкладок, а разделы — крупными плитками внизу, а не в нижней навигации.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppState app = context.watch<AppState>();
    if (!app.ready) {
      return const Scaffold(body: Center(child: Text('Финни')));
    }

    final Game g = app.game;
    final GameSnapshot snap = g.snapshot;
    final Goal? goal = g.goal;
    final GoalForecast? f = g.forecast;
    final List<GameTask> tasks = g.availableTasks;

    return Scaffold(
      appBar: AppBar(
        title: Text('Неделя ${snap.periodNo}'),
        actions: <Widget>[
          if (app.demoMode)
            IconButton(
              tooltip: 'Демонстрационный режим',
              icon: const Pictogram(Pic.flask, color: AppColors.primary),
              onPressed: () => Navigator.pushNamed(context, AppRoutes.demo),
            ),
          IconButton(
            tooltip: 'Подсказка',
            icon: const Pictogram(Pic.question, color: AppColors.primary),
            onPressed: () =>
                Navigator.pushNamed(context, AppRoutes.onboarding),
          ),
          IconButton(
            tooltip: 'Настройки',
            icon: const Pictogram(Pic.sliders, color: AppColors.primary),
            onPressed: () => Navigator.pushNamed(context, AppRoutes.settings),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.md, 0, Gap.md, Gap.xl),
          children: <Widget>[
            _PetBlock(app: app, snap: snap),
            const SizedBox(height: Gap.md),
            _WalletBlock(app: app, snap: snap),
            const SizedBox(height: Gap.md),
            _GoalBlock(goal: goal, forecast: f, savings: snap.wallet.savings),
            const SizedBox(height: Gap.md),
            _TaskBlock(tasks: tasks),
            const SizedBox(height: Gap.md),
            _MainAction(app: app),
            const SizedBox(height: Gap.lg),
            const _Sections(),
          ],
        ),
      ),
    );
  }
}

class _PetBlock extends StatelessWidget {
  const _PetBlock({required this.app, required this.snap});

  final AppState app;
  final GameSnapshot snap;

  @override
  Widget build(BuildContext context) {
    final Game g = app.game;
    return Column(
      children: <Widget>[
        FinniView(
          species: g.profile.species,
          palette: g.profile.palette,
          stage: snap.stage,
          meters: snap.meters,
          accessories: g.profile.accessories,
          size: 168,
        ),
        Text(g.profile.petName,
            style: Theme.of(context).textTheme.headlineSmall),
        Text(snap.stage.title,
            style: const TextStyle(fontSize: 16, color: AppColors.inkSoft)),
        const SizedBox(height: Gap.sm),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(Gap.md),
            child: Column(
              children: <Widget>[
                for (final Meter m in Meter.values) ...<Widget>[
                  MeterRow(meter: m, value: snap.meters.byMeter(m)),
                  if (m != Meter.values.last) const SizedBox(height: Gap.sm),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _WalletBlock extends StatelessWidget {
  const _WalletBlock({required this.app, required this.snap});

  final AppState app;
  final GameSnapshot snap;

  @override
  Widget build(BuildContext context) {
    final Wallet w = snap.wallet;
    final Allocation? plan = app.game.currentPlan;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Semantics(
                    header: true,
                    child: const Text('У тебя есть',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w700)),
                  ),
                ),
                Coins(w.available, size: 26),
              ],
            ),
            if (w.unallocated > 0)
              Padding(
                padding: const EdgeInsets.only(top: Gap.xs),
                child: Text(
                  'Из них ${w.unallocated} ещё не разложены по конвертам',
                  style:
                      const TextStyle(fontSize: 15, color: AppColors.inkSoft),
                ),
              ),
            const SizedBox(height: Gap.md),
            Row(
              children: <Widget>[
                for (final Envelope e in Envelope.values) ...<Widget>[
                  Expanded(
                    child: EnvelopeCard(
                      envelope: e,
                      compact: true,
                      amount: e == Envelope.savings
                          ? w.savings
                          : w.envelopes.byEnvelope(e),
                      planned: plan?.byEnvelope(e),
                      onTap: () => Navigator.pushNamed(
                        context,
                        e == Envelope.savings
                            ? AppRoutes.savings
                            : AppRoutes.shop,
                      ),
                    ),
                  ),
                  if (e != Envelope.values.last) const SizedBox(width: Gap.sm),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GoalBlock extends StatelessWidget {
  const _GoalBlock({
    required this.goal,
    required this.forecast,
    required this.savings,
  });

  final Goal? goal;
  final GoalForecast? forecast;
  final int savings;

  @override
  Widget build(BuildContext context) {
    if (goal == null) {
      return Card(
        child: ListTile(
          contentPadding: const EdgeInsets.all(Gap.md),
          leading: const Pictogram(Pic.flag,
              size: 32, color: AppColors.savings),
          title: const Text('Цель пока не выбрана',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          subtitle: const Text('Выбери, на что копить — так виднее, зачем '
              'откладывать'),
          onTap: () => Navigator.pushNamed(context, AppRoutes.savings),
        ),
      );
    }

    final GoalForecast f = forecast!;
    final double ratio =
        goal!.price == 0 ? 0 : (savings / goal!.price).clamp(0, 1);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Pictogram(Pic.flag, size: 26, color: AppColors.savings),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(goal!.title,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Gap.sm),
            // Карта монеток: сетка кружков, часть закрашена. Это не украшение —
            // прямая рекомендация кембриджского исследования Whitebread &
            // Bingham (2013): детям помогают «tangible activities such as making
            // a savings chart… colouring in some coins on the chart».
            _CoinChart(saved: savings, total: goal!.price),
            const SizedBox(height: Gap.sm),
            Semantics(
              label: 'Накоплено $savings из ${goal!.price}',
              excludeSemantics: true,
              child: Row(
                children: <Widget>[
                  Coins(savings),
                  Text('  из  ',
                      style: TextStyle(
                          fontSize: 16, color: AppColors.inkSoft)),
                  Coins(goal!.price, color: AppColors.inkSoft),
                  const Spacer(),
                  Text('${(ratio * 100).round()}%',
                      style: const TextStyle(
                          fontSize: 16, color: AppColors.inkSoft)),
                ],
              ),
            ),
            const SizedBox(height: Gap.xs),
            Text(
              f.reached
                  ? 'Цель набрана!'
                  : f.weeks == null
                      ? f.reason!
                      : 'Если откладывать по ${f.averageDeposit}, '
                          'осталось примерно ${f.weeks} нед.',
              style: const TextStyle(fontSize: 16, color: AppColors.inkSoft),
            ),
          ],
        ),
      ),
    );
  }
}

/// Сетка монеток: закрашенные — накопленные.
class _CoinChart extends StatelessWidget {
  const _CoinChart({required this.saved, required this.total});

  final int saved;
  final int total;

  @override
  Widget build(BuildContext context) {
    // При крупных числах одна точка = несколько монеток, иначе сетка
    // перестаёт читаться.
    final int step = total <= 40 ? 1 : (total / 40).ceil();
    final int dots = (total / step).ceil();
    final int filled = (saved / step).floor().clamp(0, dots);
    return Wrap(
      spacing: 5,
      runSpacing: 5,
      children: List<Widget>.generate(dots, (int i) {
        final bool on = i < filled;
        return Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on ? AppColors.coin : Colors.transparent,
            border: Border.all(
                color: on ? AppColors.coin : AppColors.line, width: 2),
          ),
        );
      }),
    );
  }
}

class _TaskBlock extends StatelessWidget {
  const _TaskBlock({required this.tasks});

  final List<GameTask> tasks;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) {
      return const SizedBox.shrink();
    }
    final GameTask t = tasks.first;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.all(Gap.md),
        leading: const Pictogram(Pic.task, size: 32, color: AppColors.needs),
        title: Text(t.title,
            style:
                const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        subtitle: Text('${t.topic.title} · награда ${t.reward}'),
        trailing: const Pictogram(Pic.arrowRight,
            size: 28, color: AppColors.inkSoft),
        onTap: () => Navigator.pushNamed(context, AppRoutes.tasks),
      ),
    );
  }
}

/// Главное действие недели. Ровно одно — чтобы ребёнок не выбирал,
/// с чего начать.
class _MainAction extends StatelessWidget {
  const _MainAction({required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    final Game g = app.game;
    if (g.unexpectedPending) {
      return FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: AppColors.wants),
        icon: const Pictogram(Pic.umbrella, color: Colors.white),
        label: const Text('У Финни промокли лапы'),
        onPressed: () => Navigator.pushNamed(context, AppRoutes.savings),
      );
    }
    return switch (g.phase) {
      PeriodPhase.closing => FilledButton.icon(
          icon: const Pictogram(Pic.play, color: Colors.white),
          label: const Text('Начать новую неделю'),
          onPressed: () async {
            await app.act((Game game) => game.startPeriod());
            if (context.mounted && app.lastFeedback != null) {
              // Карманные пришли — это главное «получилось» недели.
              await showFeedback(context, app.lastFeedback!, cue: Cue.earn);
            }
            if (context.mounted) {
              await Navigator.pushNamed(context, AppRoutes.plan);
            }
          },
        ),
      PeriodPhase.planning => FilledButton.icon(
          icon: const Pictogram(Pic.wallet, color: Colors.white),
          label: const Text('Разложить монетки'),
          onPressed: () => Navigator.pushNamed(context, AppRoutes.plan),
        ),
      PeriodPhase.living => FilledButton.icon(
          icon: const Pictogram(Pic.check, color: Colors.white),
          label: const Text('Завершить неделю'),
          onPressed: () async {
            // §3.6.8: действие, заметно меняющее прогресс, требует
            // подтверждения. Закрытие недели необратимо — начисляются очки
            // заботы, затухают показатели, приходит новая неделя, — а до
            // сих пор оно случалось от одного касания.
            final bool ok = await _confirmCloseWeek(context, app) ?? false;
            if (!ok || !context.mounted) return;
            await app.closePeriod();
            if (context.mounted) {
              await Navigator.pushNamed(context, AppRoutes.progress);
            }
          },
        ),
    };
  }
}

/// Подтверждение закрытия недели. Текст называет, что именно изменится,
/// а не спрашивает «вы уверены?»: семилетка на «уверены?» отвечает «да»
/// не читая.
Future<bool?> _confirmCloseWeek(BuildContext context, AppState app) {
  final int left = app.game.snapshot.wallet.unallocated;
  return showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: const Text('Закончить неделю?', style: TextStyle(fontSize: 22)),
      content: Text(
        left > 0
            ? 'У тебя ещё $left ${Coins.word(left)} не разложены по '
                'конвертам. Неделя закончится, Финни подведёт итоги, и '
                'вернуться назад будет нельзя.'
            : 'Финни подведёт итоги недели, покажет, что получилось, и '
                'начнётся новая неделя. Вернуться назад будет нельзя.',
        style: const TextStyle(fontSize: 16),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Ещё не всё'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Закончить'),
        ),
      ],
    ),
  );
}

class _Sections extends StatelessWidget {
  const _Sections();

  @override
  Widget build(BuildContext context) {
    // §2.5.3.2: с главного экрана доступны план бюджета, задания, покупки,
    // накопления, прогресс и раздел для взрослого.
    const List<(Pic, String, String)> items = <(Pic, String, String)>[
      (Pic.wallet, 'План', AppRoutes.plan),
      (Pic.shop, 'Покупки', AppRoutes.shop),
      (Pic.task, 'Задания', AppRoutes.tasks),
      (Pic.jar, 'Копилка', AppRoutes.savings),
      (Pic.chart, 'Прогресс', AppRoutes.progress),
      (Pic.dictionary, 'Словарик', AppRoutes.glossary),
      (Pic.family, 'Взрослым', AppRoutes.adult),
    ];
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: Gap.sm,
      crossAxisSpacing: Gap.sm,
      childAspectRatio: 1.0,
      children: <Widget>[
        for (final (Pic i, String t, String r) in items)
          SectionTile(
            icon: i,
            title: t,
            onTap: () => Navigator.pushNamed(context, r),
          ),
      ],
    );
  }
}
