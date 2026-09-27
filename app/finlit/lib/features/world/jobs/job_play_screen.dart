import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/feel.dart';
import '../../../core/theme.dart';
import '../../../domain/world/contract.dart';
import '../home/world_hud.dart';
import '../world_routes.dart';
import '../world_state.dart';
import 'mini_games.dart';

/// Смена (S7) и её итог (S7r): карточка → мини-игра → оплата и ползунок
/// «на цель» (`docs/game/job-cashier.md`, `job-consultant.md`).
///
/// 🔴 Числа карточки — только из `world.offer`, экран их не пересчитывает.
/// ⚡ списывается лишь в `completeJob`: вышел из игры — ничего не потрачено.
/// Мини-игры — реестр [miniGames] (`mini_games.dart`).
class JobPlayScreen extends StatefulWidget {
  const JobPlayScreen({super.key, this.args});

  /// Для тестов; из таблицы маршрутов — аргумент маршрута.
  final JobPlayArgs? args;

  @override
  State<JobPlayScreen> createState() => _JobPlayScreenState();
}

enum _Stage { offer, play, result }

class _JobPlayScreenState extends State<JobPlayScreen> {
  _Stage _stage = _Stage.offer;

  /// Карточка, показанная перед игрой: ставка с неё и на итоге.
  JobOffer? _shownOffer;
  WorldResult? _result;
  WorldResult? _deposit;
  double _toGoal = 0;
  int _round = 0;

  JobPlayArgs? get _args {
    if (widget.args != null) return widget.args;
    final Object? a = ModalRoute.of(context)?.settings.arguments;
    return a is JobPlayArgs ? a : null;
  }

  /// Назад и «К доске работ»: смена ещё не сдана — ничего не потрачено.
  void _back() {
    final NavigatorState nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacementNamed(WorldRoutes.jobs);
    }
  }

  void _toRoom() {
    final NavigatorState nav = Navigator.of(context);
    bool atRoom = false;
    nav.popUntil((Route<dynamic> r) {
      if (r.settings.name == WorldRoutes.room) atRoom = true;
      return atRoom || r.isFirst;
    });
    if (!atRoom) nav.pushReplacementNamed(WorldRoutes.room);
  }

  void _help(MiniGame game) {
    showDialog<void>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: const Text('Как играть'),
        content: SingleChildScrollView(child: Text(game.help)),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(c).pop(),
              child: const Text('Понятно')),
        ],
      ),
    );
  }

  void _start(JobOffer offer, WorldState ws) => setState(() {
        _shownOffer = offer;
        _round = ws.snapshot.experience;
        _stage = _Stage.play;
      });

  void _finish(JobPlayArgs args, double score) {
    final WorldState ws = context.read<WorldState>();
    final WorldResult r = ws.act((World w) => w.completeJob(args.jobId,
        variant: args.variant, score: score.clamp(0.0, 1.0)));
    setState(() {
      _result = r;
      _toGoal = 0;
      _stage = _Stage.result;
    });
    if (r.ok) context.cue(Cue.earn);
  }

  void _depositNow() {
    final int amount = _toGoal.round();
    final WorldResult r =
        context.read<WorldState>().act((World w) => w.depositToGoal(amount));
    setState(() => _deposit = r);
    if (r.ok) context.cue(Cue.done);
  }

  @override
  Widget build(BuildContext context) {
    final WorldState ws = context.watch<WorldState>();
    final JobPlayArgs? args = _args;
    final MiniGame game = miniGameFor(args?.jobId ?? '');
    final JobOffer? offer =
        args == null ? null : ws.world.offer(args.jobId, variant: args.variant);
    final String title = offer?.title ?? 'Смена';
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          key: const ValueKey<String>('job:back'),
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Назад',
          iconSize: 28,
          constraints: const BoxConstraints(
              minWidth: TapSize.min, minHeight: TapSize.min),
          onPressed: _back,
        ),
        title: Text(title),
        actions: <Widget>[
          IconButton(
            key: const ValueKey<String>('job:help'),
            icon: const Icon(Icons.help_outline_rounded),
            tooltip: 'Как играть',
            iconSize: 28,
            constraints: const BoxConstraints(
                minWidth: TapSize.min, minHeight: TapSize.min),
            onPressed: () => _help(game),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: <Widget>[
            WorldHud(snapshot: ws.snapshot),
            Expanded(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.lg),
                child: AnimatedSwitcher(
                  duration: context.motion(Motion.state),
                  child: KeyedSubtree(
                    key: ValueKey<_Stage>(_stage),
                    child: switch (_stage) {
                      _Stage.offer => _offerCard(context, ws, args, offer),
                      _Stage.play => game.build(
                          context,
                          MiniGameArgs(
                            jobId: args!.jobId,
                            variant: args.variant,
                            round: _round,
                            onDone: (double s) => _finish(args, s),
                          ),
                        ),
                      _Stage.result => _resultCard(context, ws),
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _offerCard(
      BuildContext context, WorldState ws, JobPlayArgs? args, JobOffer? offer) {
    final TextTheme text = Theme.of(context).textTheme;
    if (args == null || offer == null) {
      return _Note(
        icon: Icons.info_rounded,
        text: args == null
            ? 'Работа не выбрана. Вернись к доске «Требуется…».'
            : 'Такой работы нет.',
      );
    }
    String? why;
    if (offer.locked) {
      why = offer.lockedReason;
    } else if (ws.phase != WeekPhase.living) {
      why = 'Сначала план недели: разложи карманные по конвертам.';
    } else if (offer.shiftsLeft <= 0) {
      why = 'На этой неделе смен здесь больше нет.';
    } else if (ws.snapshot.energy + 1e-9 < offer.energyCost) {
      why = 'Нужно ⚡ ${WorldHud.energyText(offer.energyCost)}, есть '
          '${WorldHud.energyText(ws.snapshot.energy)}.';
    }
    return Column(
      key: const ValueKey<String>('job:offer'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _Row(
          icon: '💰',
          label: 'Заплатят',
          value: '${offer.pay}',
          valueKey: 'job:offer:pay',
        ),
        _Row(
          icon: '⭐',
          label: 'Ещё за эффективность',
          value: 'до ${offer.efficiencyBonusMax}',
        ),
        _Row(
          icon: '⚡',
          label: 'Потратишь энергии',
          value: WorldHud.energyText(offer.energyCost),
          valueKey: 'job:offer:energy',
        ),
        _Row(
          icon: '📅',
          label: 'Смен на неделе осталось',
          value: '${offer.shiftsLeft}',
        ),
        const SizedBox(height: Gap.xs),
        Text(
          'Ставка ${offer.basePay}'
          '${offer.experiencePercent > 0 ? ', опыт +${offer.experiencePercent} %' : ''}'
          '${offer.stageStep > 1 ? ', ×${offer.stageStep} за город' : ''}. '
          'Ошибки оплату не уменьшают.',
          style: text.bodyLarge,
        ),
        if (why != null) ...<Widget>[
          const SizedBox(height: Gap.sm),
          _Note(icon: Icons.lock_rounded, text: why),
        ],
        const SizedBox(height: Gap.md),
        FilledButton.icon(
          key: const ValueKey<String>('job:start'),
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(TapSize.primary)),
          onPressed: why == null ? () => _start(offer, ws) : null,
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Начать смену'),
        ),
      ],
    );
  }

  Widget _resultCard(BuildContext context, WorldState ws) {
    final TextTheme text = Theme.of(context).textTheme;
    final WorldResult r = _result!;
    final int pay = _shownOffer?.pay ?? r.coins;
    final int bonus = r.coins - pay;
    final int earned = r.coins;
    final int maxGoal = earned < ws.snapshot.free ? earned : ws.snapshot.free;
    final bool deposited = _deposit?.ok ?? false;
    return Column(
      key: const ValueKey<String>('job:result'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (r.ok) ...<Widget>[
          Text('Смена сделана!', style: text.titleLarge),
          const SizedBox(height: Gap.sm),
          _Row(
              icon: '💰',
              label: 'Оплата',
              value: '+$pay',
              valueKey: 'job:result:pay'),
          _Row(
              icon: '⭐',
              label: 'За эффективность',
              value: '+${bonus < 0 ? 0 : bonus}',
              valueKey: 'job:result:bonus'),
          _Row(
              icon: '⚡',
              label: 'Энергии потрачено',
              value: WorldHud.energyText(-r.energy)),
          const SizedBox(height: Gap.sm),
          _Note(icon: Icons.chat_bubble_rounded, text: r.reason),
          if (maxGoal > 0 && !deposited) ...<Widget>[
            const SizedBox(height: Gap.md),
            Text('Сколько отложить на цель? 🐷 ${_toGoal.round()}',
                key: const ValueKey<String>('job:slider:value'),
                style: text.titleMedium),
            Slider(
              key: const ValueKey<String>('job:slider'),
              value: _toGoal.clamp(0, maxGoal.toDouble()),
              max: maxGoal.toDouble(),
              divisions: maxGoal,
              label: '${_toGoal.round()}',
              semanticFormatterCallback: (double v) =>
                  'На цель ${v.round()} из $maxGoal',
              onChanged: (double v) => setState(() {
                _toGoal = v;
                _deposit = null;
              }),
            ),
            OutlinedButton.icon(
              key: const ValueKey<String>('job:deposit'),
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(TapSize.min)),
              onPressed: _toGoal.round() > 0 ? _depositNow : null,
              icon: const Icon(Icons.savings_rounded),
              label: Text('Отложить ${_toGoal.round()} на цель'),
            ),
          ],
          if (_deposit != null) ...<Widget>[
            const SizedBox(height: Gap.sm),
            _Note(
                icon: _deposit!.ok
                    ? Icons.check_circle_rounded
                    : Icons.info_rounded,
                text: _deposit!.reason),
          ],
        ] else ...<Widget>[
          _Note(
            icon: Icons.info_rounded,
            text: r.nextStep == null ? r.reason : '${r.reason} ${r.nextStep}.',
          ),
        ],
        const SizedBox(height: Gap.md),
        FilledButton.icon(
          key: const ValueKey<String>('job:toBoard'),
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(TapSize.min)),
          onPressed: _back,
          icon: const Icon(Icons.work_rounded),
          label: const Text('К доске работ'),
        ),
        const SizedBox(height: Gap.sm),
        OutlinedButton.icon(
          key: const ValueKey<String>('job:toRoom'),
          style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(TapSize.min)),
          onPressed: _toRoom,
          icon: const Icon(Icons.home_rounded),
          label: const Text('Домой'),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    required this.value,
    this.valueKey,
  });

  final String icon;
  final String label;
  final String value;
  final String? valueKey;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Gap.xs),
        child: Row(
          children: <Widget>[
            Text(icon, style: const TextStyle(fontSize: 20)),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Text(label, style: Theme.of(context).textTheme.bodyLarge),
            ),
            const SizedBox(width: Gap.sm),
            Text(
              value,
              key: valueKey == null ? null : ValueKey<String>(valueKey!),
              style: AppType.number(20),
            ),
          ],
        ),
      );
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(Radii.chip),
          border: Border.all(color: AppColors.line, width: 1.5),
        ),
        child: Padding(
          padding: const EdgeInsets.all(Gap.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(icon, color: AppColors.primary),
              const SizedBox(width: Gap.sm),
              Expanded(
                child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
              ),
            ],
          ),
        ),
      );
}
