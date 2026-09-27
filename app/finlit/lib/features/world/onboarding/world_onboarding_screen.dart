import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/art/asset_registry.dart';
import '../../../core/feel.dart';
import '../../../core/theme.dart';
import '../../../domain/world/contract.dart';
import '../world_routes.dart';
import '../world_state.dart';
import 'onboarding_steps.dart';

/// S0 «Финни переезжает» — шесть шагов первого запуска
/// (`docs/game/onboarding.md`).
///
/// 1 комната и цель игры · 2 три решения · 3 ник · 4 облик и имя Финни ·
/// 5 первые карманные и конверты (`startWeek` + `plan`) · 6 первая цель
/// (`chooseGoal`) → комната S1.
///
/// 🔴 Неделя 1 стартует ровно один раз: `startWeek` зовётся только из
/// [WeekPhase.onboarding]. Экран, открытый заново посреди онбординга,
/// начинает с шага, который соответствует фазе мира.
class WorldOnboardingScreen extends StatefulWidget {
  const WorldOnboardingScreen({super.key});

  @override
  State<WorldOnboardingScreen> createState() => _WorldOnboardingScreenState();
}

class _WorldOnboardingScreenState extends State<WorldOnboardingScreen> {
  static const int _total = 6;
  static const int _stepMoney = 4;
  static const int _stepGoal = 5;

  final Future<AssetRegistry?> _registry = AssetRegistry.load()
      .then<AssetRegistry?>((AssetRegistry r) => r,
          onError: (Object _) => null);

  late final TextEditingController _nick;
  late final TextEditingController _name;
  late WorldProfile _profile;
  late int _step;

  /// Раскладка шага 5, пока не подтверждена.
  int _needs = 0;
  int _wants = 0;
  int _goal = 0;

  /// Итог `startWeek` — фраза Финни на шаге 5.
  String? _weekReason;

  /// Выбранная цель и фраза мира про неё.
  String? _goalId;
  String? _goalReason;

  @override
  void initState() {
    super.initState();
    final WorldState ws = context.read<WorldState>();
    _profile = ws.profile;
    _nick = TextEditingController(text: _profile.childNick);
    _name = TextEditingController(text: _profile.finniName);
    _goalId = ws.snapshot.activeGoalId;
    _step = switch (ws.phase) {
      WeekPhase.onboarding => 0,
      WeekPhase.weekStart || WeekPhase.planning => _stepMoney,
      _ => _stepGoal,
    };
    if (ws.phase == WeekPhase.planning) _presetPlan(ws.snapshot);
  }

  @override
  void dispose() {
    _nick.dispose();
    _name.dispose();
    super.dispose();
  }

  /// По умолчанию всё — в НУЖНО, сколько просит счёт недели (400/0/0 на
  /// первой неделе). Ребёнок может переложить.
  void _presetPlan(ResourceSnapshot s) {
    final int toBill =
        s.weeklyBill < s.unallocated ? s.weeklyBill : s.unallocated;
    _needs = toBill;
    _wants = 0;
    _goal = 0;
  }

  String get _nickText => _nick.text.trim();

  String get _finniName {
    final String n = _name.text.trim();
    return n.isEmpty ? 'Финни' : n;
  }

  bool get _canGoOn => switch (_step) {
        2 => _nickText.isNotEmpty && _nickText.length <= 16,
        _stepMoney => _canPlan,
        _stepGoal => _goalId != null,
        _ => true,
      };

  bool get _canPlan {
    final WorldState ws = context.read<WorldState>();
    if (ws.phase != WeekPhase.planning) return true;
    return _needs + _wants + _goal <= ws.snapshot.unallocated;
  }

  void _saveProfile() {
    _profile = _profile.copyWith(childNick: _nickText, finniName: _finniName);
    context.read<WorldState>().setProfile(_profile);
  }

  void _say(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _next() {
    final WorldState ws = context.read<WorldState>();
    switch (_step) {
      case 2:
      case 3:
        _saveProfile();
        if (_step == 3 && ws.phase == WeekPhase.onboarding) {
          final WorldResult r = ws.act((World w) => w.startWeek());
          if (!r.ok) return _say(r.reason);
          _weekReason = r.reason;
          _presetPlan(ws.snapshot);
        }
      case _stepMoney:
        if (ws.phase == WeekPhase.planning) {
          final WorldResult r = ws.act(
              (World w) => w.plan(needs: _needs, wants: _wants, goal: _goal));
          if (!r.ok) return _say(r.reason);
        }
      case _stepGoal:
        _saveProfile();
        Navigator.pushReplacementNamed<void, void>(context, WorldRoutes.room);
        return;
    }
    setState(() => _step++);
  }

  void _back() {
    if (_step == 0) return;
    if (_step == 2 || _step == 3) _saveProfile();
    setState(() => _step--);
  }

  void _chooseGoal(String id) {
    final WorldResult r =
        context.read<WorldState>().act((World w) => w.chooseGoal(id));
    setState(() {
      if (r.ok) _goalId = id;
      _goalReason = r.reason;
    });
  }

  void _help() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Gap.md, 0, Gap.md, Gap.lg),
          child: Text(onboardingHint(_step, _finniName),
              style: const TextStyle(
                  fontSize: 18, height: 1.4, color: AppColors.ink)),
        ),
      ),
    );
  }

  Widget _body(AssetRegistry? reg, WorldState ws) => switch (_step) {
        0 => IntroStep(registry: reg, profile: _profile),
        1 => const DecisionsStep(),
        2 => NickStep(controller: _nick, onChanged: () => setState(() {})),
        3 => LookStep(
            registry: reg,
            profile: _profile,
            name: _name,
            onPick: (String species, int look) => setState(() =>
                _profile = _profile.copyWith(species: species, look: look)),
          ),
        _stepMoney => MoneyStep(
            snapshot: ws.snapshot,
            planning: ws.phase == WeekPhase.planning,
            reason: _weekReason,
            needs: _needs,
            wants: _wants,
            goal: _goal,
            onChange: (int n, int w, int g) => setState(() {
              _needs = n;
              _wants = w;
              _goal = g;
            }),
          ),
        _ => GoalStep(
            saved: ws.snapshot.goal,
            finniName: _finniName,
            chosen: _goalId,
            reason: _goalReason,
            onChoose: _chooseGoal,
          ),
      };

  @override
  Widget build(BuildContext context) {
    final WorldState ws = context.watch<WorldState>();
    final bool last = _step == _total - 1;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: _step == 0
            ? null
            : IconButton(
                tooltip: 'Назад',
                iconSize: 28,
                icon: const Icon(Icons.arrow_back),
                onPressed: _back,
              ),
        title: Text('Шаг ${_step + 1} из $_total'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Подсказка',
            iconSize: 28,
            icon: const Icon(Icons.help_outline),
            onPressed: _help,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            StepBar(step: _step, total: _total),
            Expanded(
              child: FutureBuilder<AssetRegistry?>(
                future: _registry,
                builder: (BuildContext c, AsyncSnapshot<AssetRegistry?> s) =>
                    AnimatedSwitcher(
                  duration: context.motion(Motion.state),
                  child: KeyedSubtree(
                    key: ValueKey<int>(_step),
                    child: _body(s.data, ws),
                  ),
                ),
              ),
            ),
            Padding(
              padding:
                  const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.md),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const ValueKey<String>('onboarding-next'),
                  onPressed: _canGoOn ? _next : null,
                  child: Text(switch (_step) {
                    0 => 'Начать',
                    _stepMoney => 'Готово',
                    _ when last => 'Поехали',
                    _ => 'Дальше',
                  }),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
