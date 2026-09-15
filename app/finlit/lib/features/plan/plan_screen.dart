import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/economy/period_rules.dart';
import '../../domain/game.dart';
import '../../domain/ledger/ledger_fold.dart';
import '../../domain/models/envelope.dart';
import 'plan_hints.dart';

/// План бюджета (§2.5.5).
///
/// Экран живёт в двух состояниях, и переключает их не вкладка, а сама игра:
/// пока план не подтверждён — раскладка монеток (§2.5.5.1–2), после
/// подтверждения — сравнение плана с фактом (§2.5.5.3).
class PlanScreen extends StatelessWidget {
  const PlanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppState app = context.watch<AppState>();
    if (!app.ready) {
      return const Scaffold(body: Center(child: Text('Финни')));
    }

    final Game g = app.game;
    final Allocation? plan = g.currentPlan;

    return Scaffold(
      appBar: AppBar(title: Text('План на неделю ${g.periodNo}')),
      body: SafeArea(
        child: plan == null
            ? _Editor(
                available: g.snapshot.wallet.unallocated,
                minNeeds: cheapestNeedsBasket(app.content),
                onConfirm: (Allocation draft) => _confirm(context, app, draft),
              )
            : _PlanVsFact(
                plan: plan,
                fact: LedgerFold.factOfPeriod(g.ledger, g.periodNo),
                tolerance: app.content.economy.planTolerance,
              ),
      ),
    );
  }

  /// §2.5.5.3: подтверждение плана.
  ///
  /// Действие принадлежит экрану, а не редактору: сразу после подтверждения
  /// редактор исчезает (на его месте — сравнение с фактом), и его контекст
  /// становится непригодным для показа карточки последствия.
  Future<void> _confirm(
    BuildContext context,
    AppState app,
    Allocation draft,
  ) async {
    final NavigatorState nav = Navigator.of(context);
    await app.act((Game game) => game.confirmPlan(draft));
    if (!context.mounted) return;
    final ActionResult? f = app.lastFeedback;
    if (f != null) await showFeedback(context, f);
    if (!context.mounted) return;
    if (nav.canPop()) nav.pop();
  }
}

// ─────────────────────────── раскладка монеток ───────────────────────────

class _Editor extends StatefulWidget {
  const _Editor({
    required this.available,
    required this.minNeeds,
    required this.onConfirm,
  });

  final int available;

  /// Цена самого дешёвого набора еды и воды — только для мягкой подсказки.
  final int minNeeds;

  final Future<void> Function(Allocation draft) onConfirm;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  /// Черновик плана. Живёт в состоянии экрана, потому что §2.5.5.3 разрешает
  /// менять план сколько угодно **до** подтверждения: в журнал попадает
  /// только подтверждённый.
  Allocation _draft = const Allocation();
  bool _busy = false;

  int get _left => widget.available - _draft.total;

  void _change(Envelope e, int delta) {
    if (delta > 0 && _left <= 0) return;
    if (delta < 0 && _draft.byEnvelope(e) <= 0) return;
    setState(() => _draft = _draft.plus(e, delta));
  }

  /// Подсказка про еду и воду. Возвращает null, когда показывать нечего:
  /// это именно подсказка, а не проверка — подтверждение она не блокирует.
  String? get _needsHint {
    if (widget.minNeeds <= 0) return null;
    if (_draft.needs >= widget.minNeeds) return null;
    return 'На еду и воду нужно хотя бы ${widget.minNeeds} '
        '${Coins.word(widget.minNeeds)}.';
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme t = Theme.of(context).textTheme;

    if (widget.available <= 0) {
      return _EmptyWallet();
    }

    return Column(
      children: <Widget>[
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(Gap.md, Gap.md, Gap.md, Gap.lg),
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  'Разложи ${widget.available} ${Coins.word(widget.available)}',
                  style: t.displaySmall,
                ),
              ),
              const SizedBox(height: Gap.xs),
              Text('Сначала «Нужное», потом «Копилка».', style: t.bodyMedium),
              const SizedBox(height: Gap.lg),
              for (final Envelope e in Envelope.values) ...<Widget>[
                _EnvelopeRow(
                  envelope: e,
                  amount: _draft.byEnvelope(e),
                  canAdd: _left > 0,
                  canRemove: _draft.byEnvelope(e) > 0,
                  onAdd: () => _change(e, 1),
                  onRemove: () => _change(e, -1),
                ),
                const SizedBox(height: Gap.xs),
                Text(e.hint,
                    style: const TextStyle(
                        fontSize: 15, color: AppColors.inkSoft)),
                if (e == Envelope.needs && _needsHint != null) ...<Widget>[
                  const SizedBox(height: Gap.sm),
                  _SoftHint(text: _needsHint!),
                ],
                const SizedBox(height: Gap.md),
              ],
            ],
          ),
        ),
        _Footer(
          left: _left,
          busy: _busy,
          onConfirm: () async {
            setState(() => _busy = true);
            await widget.onConfirm(_draft);
            if (mounted) setState(() => _busy = false);
          },
        ),
      ],
    );
  }
}

/// Конверт и две кнопки. Слайдера и поля ввода здесь нет намеренно:
/// семилетка не печатает и не попадает в тонкую ручку слайдера,
/// а шаг в одну монетку делает результат предсказуемым.
class _EnvelopeRow extends StatelessWidget {
  const _EnvelopeRow({
    required this.envelope,
    required this.amount,
    required this.canAdd,
    required this.canRemove,
    required this.onAdd,
    required this.onRemove,
  });

  final Envelope envelope;
  final int amount;
  final bool canAdd;
  final bool canRemove;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Expanded(
          child:
              EnvelopeCard(envelope: envelope, amount: amount, compact: true),
        ),
        const SizedBox(width: Gap.sm),
        _StepButton(
          icon: Icons.remove,
          envelope: envelope,
          label: 'Убрать монетку из конверта «${envelope.title}»',
          onPressed: canRemove ? onRemove : null,
        ),
        const SizedBox(width: Gap.sm),
        _StepButton(
          icon: Icons.add,
          envelope: envelope,
          label: 'Положить монетку в конверт «${envelope.title}»',
          onPressed: canAdd ? onAdd : null,
        ),
      ],
    );
  }
}

/// Кнопка −1/+1. Квадрат [TapSize.min] — §3.6.3 просит 48, детям мало.
class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.envelope,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final Envelope envelope;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final bool on = onPressed != null;
    final Color c = AppColors.of(envelope);
    return Semantics(
      button: true,
      enabled: on,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: on ? AppColors.bgOf(envelope) : AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            width: TapSize.min,
            height: TapSize.min,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: on ? c : AppColors.line, width: 2),
            ),
            child: Icon(icon, size: 30, color: on ? c : AppColors.inkSoft),
          ),
        ),
      ),
    );
  }
}

/// Мягкая подсказка: объясняет, но не запрещает (§2.2 «безопасная ошибка»).
class _SoftHint extends StatelessWidget {
  const _SoftHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(
        color: AppColors.needsBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.needs.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Icon(Icons.lightbulb_outline, size: 22, color: AppColors.needs),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Text(
              '$text Можно положить меньше — тогда Финни проголодается, '
              'и это поправимо на следующей неделе.',
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }
}

/// Остаток и подтверждение.
///
/// §2.5.5.2: остаток виден всегда, а сумма распределения не может превысить
/// доступный бюджет — «+1» просто перестаёт работать, когда монеток в руках
/// не осталось.
///
/// Полоса намеренно низкая: на экране 360×640 с крупным шрифтом (§3.1.2,
/// §3.6.4) каждая лишняя строка здесь отнимается у конвертов, а конверты —
/// это и есть экран.
class _Footer extends StatelessWidget {
  const _Footer({
    required this.left,
    required this.busy,
    required this.onConfirm,
  });

  final int left;
  final bool busy;
  final Future<void> Function() onConfirm;

  @override
  Widget build(BuildContext context) {
    final TextTheme t = Theme.of(context).textTheme;
    final bool ready = left == 0;
    return Container(
      padding: const EdgeInsets.all(Gap.md),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(
            label: 'Осталось разложить: $left ${Coins.word(left)}',
            excludeSemantics: true,
            child: Row(
              children: <Widget>[
                // §3.6.5: состояние помечено иконкой и словом, цвет — третий
                // канал, а не единственный.
                Icon(ready ? Icons.check_circle : Icons.back_hand_outlined,
                    size: 24,
                    color: ready ? AppColors.needs : AppColors.inkSoft),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Text('Осталось разложить', style: t.titleMedium),
                ),
                Coins(left, size: 24),
              ],
            ),
          ),
          const SizedBox(height: Gap.sm),
          // Короткая подпись, почему кнопка пока не работает (§2.2: сказать,
          // что произошло и что можно сделать, а не «нельзя»).
          Text(
            ready ? 'Можно подтверждать.' : 'Положи монетки в конверты.',
            style: const TextStyle(fontSize: 16, color: AppColors.inkSoft),
          ),
          const SizedBox(height: Gap.sm),
          FilledButton.icon(
            icon: const Icon(Icons.check),
            label: const Text('Готово'),
            onPressed: ready && !busy
                ? () async {
                    await onConfirm();
                  }
                : null,
          ),
        ],
      ),
    );
  }
}

class _EmptyWallet extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(Gap.lg),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          const Icon(Icons.account_balance_wallet_outlined,
              size: 56, color: AppColors.inkSoft),
          const SizedBox(height: Gap.md),
          Text('Раскладывать пока нечего',
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center),
          const SizedBox(height: Gap.sm),
          const Text(
            'Монетки приходят в начале недели. Начни новую неделю '
            'на главном экране.',
            style: TextStyle(fontSize: 16),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────── план против факта ───────────────────────────

/// §2.5.5.3: «после подтверждения отображается сравнение плана
/// с фактическими расходами».
class _PlanVsFact extends StatelessWidget {
  const _PlanVsFact({
    required this.plan,
    required this.fact,
    required this.tolerance,
  });

  final Allocation plan;
  final Allocation fact;
  final int tolerance;

  @override
  Widget build(BuildContext context) {
    final TextTheme t = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.md, Gap.md, Gap.md, Gap.xl),
      children: <Widget>[
        Semantics(
          header: true,
          child: Text('План и что получается', style: t.headlineSmall),
        ),
        const SizedBox(height: Gap.sm),
        Text(
          'План на эту неделю уже подтверждён. Видно, сколько ты задумал '
          'и сколько ушло на самом деле.',
          style: t.bodyMedium,
        ),
        const SizedBox(height: Gap.xs),
        Text(
          'Разница до $tolerance ${Coins.word(tolerance)} — это нормально.',
          style: const TextStyle(fontSize: 15, color: AppColors.inkSoft),
        ),
        const SizedBox(height: Gap.md),
        for (final Envelope e in Envelope.values) ...<Widget>[
          _FactCard(
            envelope: e,
            planned: plan.byEnvelope(e),
            actual: fact.byEnvelope(e),
            tolerance: tolerance,
          ),
          const SizedBox(height: Gap.md),
        ],
      ],
    );
  }
}

class _FactCard extends StatelessWidget {
  const _FactCard({
    required this.envelope,
    required this.planned,
    required this.actual,
    required this.tolerance,
  });

  final Envelope envelope;
  final int planned;
  final int actual;
  final int tolerance;

  @override
  Widget build(BuildContext context) {
    // 🔴 Норма считается доменом и она асимметрична: недорасход по «Хочу»
    // нарушением не считается — Термины ТЗ прямо называют отказ от
    // необязательной покупки и её перенос не ошибкой пользователя.
    final bool ok = PeriodRules.withinNorm(
      envelope: envelope,
      planned: planned,
      actual: actual,
      tolerance: tolerance,
    );
    final bool isSavings = envelope == Envelope.savings;
    final Color c = AppColors.of(envelope);
    final String status = ok
        ? 'в норме'
        : isSavings
            ? 'отложено меньше плана'
            : 'ушло больше плана';
    final String? note = ok
        ? (!isSavings && actual < planned
            ? 'Часть монеток осталась нетронутой. Перенести покупку '
                'на другую неделю — не ошибка.'
            : null)
        : isSavings
            ? 'В копилку ушло меньше, чем задумано. Даже одна монетка '
                'приближает цель.'
            : 'Так бывает. В следующем плане можно положить сюда побольше.';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(AppColors.iconOf(envelope), size: 26, color: c),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(envelope.title,
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: c)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Gap.sm),
            _Line(label: 'По плану', amount: planned),
            const SizedBox(height: Gap.xs),
            _Line(label: isSavings ? 'Отложено' : 'Потрачено', amount: actual),
            const SizedBox(height: Gap.sm),
            // §3.6.5: статус подписан словом и помечен иконкой, цвет — третий
            // канал, а не единственный.
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(ok ? Icons.check_circle : Icons.info_outline,
                    size: 22, color: ok ? AppColors.needs : AppColors.wants),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Text(status,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            if (note != null) ...<Widget>[
              const SizedBox(height: Gap.xs),
              Text(note,
                  style:
                      const TextStyle(fontSize: 15, color: AppColors.inkSoft)),
            ],
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.amount});

  final String label;
  final int amount;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label: $amount ${Coins.word(amount)}',
      excludeSemantics: true,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(label, style: const TextStyle(fontSize: 16)),
          ),
          Coins(amount),
        ],
      ),
    );
  }
}
