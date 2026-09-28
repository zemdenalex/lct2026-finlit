import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/art/asset_registry.dart';
import '../../../core/feel.dart';
import '../../../core/theme.dart';
import '../../../domain/world/contract.dart';
import '../home/room_scene.dart';
import '../world_layout.dart';
import '../world_routes.dart';
import '../world_state.dart';
import 'onboarding_steps.dart';
import '../../../core/world_theme.dart';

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
  static const int _stepNick = OnboardingProgress.stepNickname;
  static const int _stepFinni = OnboardingProgress.stepFinni;
  static const int _stepMoney = OnboardingProgress.stepMoney;
  static const int _stepGoal = OnboardingProgress.stepGoal;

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

  /// Идёт сохранение шага — «Дальше» и «Назад» ждут.
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final WorldState ws = context.read<WorldState>();
    final OnboardingProgress saved = ws.onboarding;
    _profile = WorldProfile.of(saved);
    _nick = TextEditingController(text: saved.nickname);
    _name = TextEditingController(text: saved.finniName);
    _goalId = ws.snapshot.activeGoalId;
    // Продолжаем с сохранённого шага, но шаги 4–5 решает фаза мира (A14).
    // «Готово» здесь — последний шаг: экран открыли заново уже после.
    final int resume = saved.resumeFrom(phase: ws.phase, snapshot: ws.snapshot);
    _step = resume > _stepGoal ? _stepGoal : resume;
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

  bool get _canGoOn =>
      !_busy &&
      switch (_step) {
        _stepNick => _nickText.isNotEmpty &&
            _nickText.length <= OnboardingProgress.maxNameLength,
        _stepMoney => _canPlan,
        _stepGoal => _goalId != null,
        _ => true,
      };

  bool get _canPlan {
    final WorldState ws = context.read<WorldState>();
    if (ws.phase != WeekPhase.planning) return true;
    return _needs + _wants + _goal <= ws.snapshot.unallocated;
  }

  void _say(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Облик сохраняется в мире сразу при выборе — превью и сохранение
  /// меняются вместе.
  void _pickLook({String? species, int? look, FinniGender? gender}) {
    setState(() => _profile =
        _profile.copyWith(species: species, look: look, gender: gender));
    unawaited(context
        .read<WorldState>()
        .setFinniLook(species: species, look: look, gender: gender));
  }

  /// Шаг «ник»: мир сохраняет ник и сам переводит на шаг облика.
  Future<WorldResult> _saveNick(WorldState ws) => ws.setNickname(_nickText);

  /// Шаг «облик и имя»: облик (с выбранным по умолчанию) и имя.
  Future<WorldResult> _saveLookAndName(WorldState ws) async {
    final WorldResult look = await ws.setFinniLook(
        species: _profile.species,
        look: _profile.look,
        gender: _profile.gender);
    if (!look.ok) return look;
    return ws.setFinniName(_name.text);
  }

  Future<void> _next() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _advance();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _advance() async {
    final WorldState ws = context.read<WorldState>();
    switch (_step) {
      case _stepNick:
        final WorldResult r = await _saveNick(ws);
        if (!mounted) return;
        if (!r.ok) return _say(r.reason);
      case _stepFinni:
        final WorldResult r = await _saveLookAndName(ws);
        if (!mounted) return;
        if (!r.ok) return _say(r.reason);
        _profile = _profile.copyWith(finniName: ws.onboarding.finniName);
        if (ws.phase == WeekPhase.onboarding) {
          final WorldResult w = ws.act((World w) => w.startWeek());
          if (!w.ok) return _say(w.reason);
          _weekReason = w.reason;
          _presetPlan(ws.snapshot);
        }
      case _stepMoney:
        if (ws.phase == WeekPhase.planning) {
          final WorldResult r = ws.act(
              (World w) => w.plan(needs: _needs, wants: _wants, goal: _goal));
          if (!r.ok) return _say(r.reason);
        }
        await ws.setOnboardingStep(_stepGoal);
        if (!mounted) return;
      case _stepGoal:
        await ws.setOnboardingStep(OnboardingProgress.stepDone);
        if (!mounted) return;
        unawaited(Navigator.pushReplacementNamed<void, void>(
            context, WorldRoutes.room));
        return;
      default:
        await ws.setOnboardingStep(_step + 1);
        if (!mounted) return;
    }
    setState(() => _step++);
  }

  Future<void> _back() async {
    if (_step == 0 || _busy) return;
    final WorldState ws = context.read<WorldState>();
    setState(() => _busy = true);
    // Уже набранное не теряется: ник и имя сохраняются и при «Назад».
    if (_step == _stepFinni) await _saveLookAndName(ws);
    if (_step == _stepNick && _nickText.isNotEmpty) await _saveNick(ws);
    await ws.setOnboardingStep(_step - 1);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _step--;
    });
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
      // ТЗ 3.6.7: с выключенными анимациями лист не выезжает, а появляется.
      sheetAnimationStyle: AnimationStyle(
        duration: context.motion(const Duration(milliseconds: 250)),
        reverseDuration: context.motion(const Duration(milliseconds: 200)),
      ),
      builder: (BuildContext c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Gap.md, 0, Gap.md, Gap.lg),
          child: Text(onboardingHint(_step, _finniName),
              style: const TextStyle(
                  fontSize: 18, height: 1.4, color: WorldColors.text)),
        ),
      ),
    );
  }

  Widget _body(AssetRegistry? reg, WorldState ws, {bool showArt = true}) =>
      switch (_step) {
        0 => IntroStep(registry: reg, profile: _profile, showArt: showArt),
        1 => const DecisionsStep(),
        _stepNick =>
          NickStep(controller: _nick, onChanged: () => setState(() {})),
        _stepFinni => LookStep(
            registry: reg,
            profile: _profile,
            showArt: showArt,
            name: _name,
            onPick: (String species, int look) =>
                _pickLook(species: species, look: look),
            onGender: (FinniGender g) => _pickLook(gender: g),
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
            goals: onboardingGoals(ws.world.catalog),
            finniName: _finniName,
            chosen: _goalId,
            reason: _goalReason,
            onChoose: _chooseGoal,
          ),
      };

  Widget _backButton() => IconButton(
        tooltip: 'Назад',
        iconSize: 28,
        icon: const Icon(Icons.arrow_back),
        onPressed: _back,
      );

  Widget _helpButton() => IconButton(
        tooltip: 'Подсказка',
        iconSize: 28,
        icon: const Icon(Icons.help_outline),
        onPressed: _help,
      );

  Widget _steps(WorldState ws, {bool showArt = true}) =>
      FutureBuilder<AssetRegistry?>(
        future: _registry,
        builder: (BuildContext c, AsyncSnapshot<AssetRegistry?> s) =>
            AnimatedSwitcher(
          duration: context.motion(Motion.state),
          child: KeyedSubtree(
            key: ValueKey<int>(_step),
            child: _body(s.data, ws, showArt: showArt),
          ),
        ),
      );

  /// [compact] — альбомная: кнопка 56 dp вместо 64, чтобы шагу осталась
  /// высота.
  Widget _nextButton({bool compact = false}) {
    final bool last = _step == _total - 1;
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        key: const ValueKey<String>('onboarding-next'),
        style: compact
            ? FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(TapSize.min))
            : null,
        onPressed: _canGoOn ? _next : null,
        child: Text(switch (_step) {
          0 => 'Начать',
          _stepMoney => 'Готово',
          _ when last => 'Поехали',
          _ => 'Дальше',
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final WorldState ws = context.watch<WorldState>();
    return OrientationSplit(
      landscape: (BuildContext context) => _landscape(ws),
      portrait: (BuildContext context) => _portrait(ws),
    );
  }

  /// Альбомная — основная: слева комната с Финни (выбранный облик виден
  /// сразу), справа шаг и кнопка «Дальше»; шапка — одна строка.
  Widget _landscape(WorldState ws) => Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                height: 52,
                child: Row(
                  children: <Widget>[
                    if (_step == 0)
                      const SizedBox(width: Gap.md)
                    else
                      _backButton(),
                    Text('Шаг ${_step + 1} из $_total',
                        style: AppType.title(18, color: WorldColors.text)),
                    Expanded(
                      child: StepBar(
                        step: _step,
                        total: _total,
                        padding: const EdgeInsets.symmetric(horizontal: Gap.md),
                      ),
                    ),
                    _helpButton(),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints box) {
                    final double side =
                        (box.maxWidth * 0.36).clamp(200.0, 420.0).toDouble();
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        SizedBox(
                          width: side,
                          child: Padding(
                            padding:
                                const EdgeInsets.fromLTRB(Gap.md, 0, 0, Gap.md),
                            child: ClipRRect(
                              borderRadius:
                                  BorderRadius.circular(Radii.envelope),
                              child: _Stage(
                                  profile: _profile,
                                  snapshot: ws.snapshot,
                                  suitcase: _step == 0),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Expanded(child: _steps(ws, showArt: false)),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                    Gap.md, Gap.xs, Gap.md, Gap.md),
                                child: _nextButton(compact: true),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );

  Widget _portrait(WorldState ws) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: _step == 0 ? null : _backButton(),
          title: Text('Шаг ${_step + 1} из $_total'),
          actions: <Widget>[_helpButton()],
        ),
        body: SafeArea(
          child: Column(
            children: <Widget>[
              StepBar(step: _step, total: _total),
              Expanded(child: _steps(ws)),
              Padding(
                padding:
                    const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.md),
                child: _nextButton(),
              ),
            ],
          ),
        ),
      );
}

/// Левая панель альбомной: комната из S1 с Финни выбранного вида и облика
/// в целом масштабе. На первом шаге рядом стоит чемодан.
class _Stage extends StatefulWidget {
  const _Stage({
    required this.profile,
    required this.snapshot,
    required this.suitcase,
  });

  final WorldProfile profile;
  final ResourceSnapshot snapshot;
  final bool suitcase;

  @override
  State<_Stage> createState() => _StageState();
}

class _StageState extends State<_Stage> {
  late final Future<RoomArt> _art = RoomArt.load();

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: <Widget>[
          FutureBuilder<RoomArt>(
            future: _art,
            builder: (BuildContext context, AsyncSnapshot<RoomArt> a) =>
                RoomScene(
              key: const ValueKey<String>('onboarding:stage'),
              art: a.data,
              stage: widget.snapshot.stage,
              species: widget.profile.species,
              idleTag: widget.profile.idleTag,
              finniName: widget.profile.finniName,
              happiness: widget.snapshot.happiness,
            ),
          ),
          if (widget.suitcase)
            const Positioned(
              right: Gap.sm,
              bottom: Gap.xs,
              child: Text('🧳',
                  style: TextStyle(fontSize: 40), semanticsLabel: 'чемодан'),
            ),
        ],
      );
}
