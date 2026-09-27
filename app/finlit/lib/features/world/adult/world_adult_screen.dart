import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../domain/world/contract.dart';
import '../../adult/parent_questions.dart' show ChildQuestion, ChildQuestions;
import '../demo/world_checklist.dart';
import '../shop/shop_kit.dart';
import '../world_catalog.dart';
import '../world_routes.dart';
import '../world_state.dart';

/// S14 — раздел взрослого на новом мире (`docs/game/adult-section.md`).
///
/// Барьер (пример на умножение; неверно — раздел просто закрывается), чему
/// учит игра, общий прогресс из снимка, вопросы для разговора дома, правило
/// бонуса, сброс профиля с подтверждением → онбординг, вход в «Проверку».
///
/// 🔴 Без оценок ребёнка: ни процентов, ни «ошибок», ни рейтингов.
///
/// 🟡 Чего нет в контракте: журнал (темы по событиям и сменам «платежи»,
/// «дождался / передумал»), настройки (звук, анимации, крупные числа),
/// действие бонуса взрослого (К4 не решён). Показано то, что есть.
class WorldAdultScreen extends StatefulWidget {
  const WorldAdultScreen({super.key, this.random});

  /// Для тестов — предсказуемый пример.
  final Random? random;

  static const Key questionKey = ValueKey<String>('adult:question');
  static const Key answerKey = ValueKey<String>('adult:answer');

  @override
  State<WorldAdultScreen> createState() => _WorldAdultScreenState();
}

class _WorldAdultScreenState extends State<WorldAdultScreen> {
  final TextEditingController _answer = TextEditingController();
  late final Random _random = widget.random ?? Random();
  late int _left;
  late int _right;
  bool _unlocked = false;
  bool _wrong = false;

  @override
  void initState() {
    super.initState();
    _newChallenge();
  }

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  /// Двузначное на однозначное: взрослый решит в уме, 7-летний — вряд ли.
  void _newChallenge() {
    _left = 11 + _random.nextInt(29);
    _right = 3 + _random.nextInt(7);
  }

  Future<void> _tryUnlock() async {
    if (int.tryParse(_answer.text.trim()) == _left * _right) {
      WorldDemoSession.adultOpened = true;
      setState(() {
        _unlocked = true;
        _wrong = false;
        _answer.clear();
      });
      return;
    }
    // Спека: неверно — просто закрыть. Закрыть некуда — новый пример.
    final NavigatorState nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
      return;
    }
    setState(() {
      _wrong = true;
      _newChallenge();
      _answer.clear();
    });
  }

  void _back() {
    final NavigatorState nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacementNamed(WorldRoutes.room);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.paper,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: IconButton(
            key: const ValueKey<String>('adult:back'),
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: 'Назад',
            onPressed: _back,
          ),
          title: const Text('Взрослым'),
          actions: <Widget>[
            IconButton(
              key: const ValueKey<String>('adult:help'),
              tooltip: 'Что здесь?',
              onPressed: () => showHelp(
                  context,
                  'Раздел для взрослого',
                  'Здесь нет игры: чему учит приложение, общий прогресс без '
                      'оценок, вопросы для разговора дома и управление '
                      'данными.\n\nВход — через пример на умножение, чтобы '
                      'ребёнок случайно не сбросил игру.'),
              icon: const Text('?',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: _unlocked ? const _Content() : _barrier(context),
        ),
      );

  Widget _barrier(BuildContext context) => ListView(
        padding: const EdgeInsets.all(Gap.md),
        children: <Widget>[
          Semantics(
            header: true,
            child: const Text('Этот раздел — для взрослого', style: kitTitle),
          ),
          const SizedBox(height: Gap.sm),
          const Text(
              'Решите пример, чтобы войти. Неверный ответ закроет '
              'раздел.',
              style: kitSoft),
          const SizedBox(height: Gap.md),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text('$_left × $_right',
                    key: WorldAdultScreen.questionKey,
                    style: const TextStyle(
                        fontSize: 32, fontWeight: FontWeight.w800)),
                const SizedBox(height: Gap.sm),
                TextField(
                  key: WorldAdultScreen.answerKey,
                  controller: _answer,
                  keyboardType: TextInputType.number,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  style: const TextStyle(fontSize: 22),
                  onSubmitted: (String _) => _tryUnlock(),
                  decoration: InputDecoration(
                    labelText: 'Ответ',
                    errorText:
                        _wrong ? 'Не сходится. Вот другой пример.' : null,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: Gap.sm),
                FilledButton.icon(
                  key: const ValueKey<String>('adult:enter'),
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  onPressed: _tryUnlock,
                  icon: const Icon(Icons.lock_open_rounded),
                  label: const Text('Войти', style: TextStyle(fontSize: 16)),
                ),
              ],
            ),
          ),
        ],
      );
}

class _Content extends StatelessWidget {
  const _Content();

  @override
  Widget build(BuildContext context) {
    final WorldState st = context.watch<WorldState>();
    final ResourceSnapshot s = st.snapshot;
    return ListView(
      key: const ValueKey<String>('adult:list'),
      padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.lg),
      children: <Widget>[
        const _Block(
          icon: Icons.school_rounded,
          title: 'Чему учит игра',
          children: <Widget>[
            Text(
                'Каждую неделю ребёнок раскладывает карманные: НУЖНО на счета, '
                'ХОЧУ на радости, ЦЕЛЬ на мечту. Денег меньше, чем хочется, — '
                'в этом и задача.',
                style: kitText),
            SizedBox(height: Gap.xs),
            Text(
                'Заработать можно сменами на работе: сколько заплатят, видно '
                'заранее. Откладывать и ждать — такой же нормальный выбор, '
                'как купить.',
                style: kitText),
          ],
        ),
        _Block(
          icon: Icons.insights_rounded,
          title: 'Общий прогресс',
          children: <Widget>[
            const Text('Это не оценка, а то, где сейчас Финни.',
                style: kitSoft),
            const SizedBox(height: Gap.xs),
            _Line('Игровых недель: ${s.weekNo}', id: 'adult:weeks'),
            _Line('Где живёт Финни: ${stageTitle(s.stage)}'),
            _Line('Очков роста: ${s.growthPoints}'),
            _Line('Смен на работе: ${s.experience}'),
            _Line(s.activeGoalId == null
                ? 'Цель сейчас не выбрана'
                : 'Цель: ${catalogTitle(s.activeGoalId!)}, накоплено ${s.saved}'),
            _Line(s.owned.isEmpty
                ? 'Покупок-целей пока нет'
                : 'У Финни есть: '
                    '${s.owned.map(catalogTitle).join(', ')}'),
          ],
        ),
        _Block(
          icon: Icons.forum_rounded,
          title: 'О чём поговорить дома',
          children: <Widget>[
            for (final String q in _questions(s))
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.xs),
                child: Text('• $q', style: kitText),
              ),
            const SizedBox(height: Gap.xs),
            _ChildAsks(ChildQuestions.ofPeriod(s.weekNo < 1 ? 1 : s.weekNo)),
          ],
        ),
        const _Block(
          icon: Icons.volunteer_activism_rounded,
          title: 'Бонус от взрослого',
          children: <Widget>[
            Text(
                'Правило бонуса «за дела в жизни» команда ещё выбирает: '
                'монеты с пометкой «от взрослого» или дополнительное задание. '
                'Когда правило будет решено, кнопка появится здесь.',
                style: kitText),
          ],
        ),
        _Block(
          icon: Icons.tune_rounded,
          title: 'Управление',
          children: <Widget>[
            const Text(
                'Настройки звука, анимаций и крупных чисел появятся здесь '
                'вместе с сохранением нового мира.',
                style: kitSoft),
            const SizedBox(height: Gap.sm),
            OutlinedButton.icon(
              key: const ValueKey<String>('adult:demo'),
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48)),
              onPressed: () =>
                  Navigator.of(context).pushNamed(WorldRoutes.demo),
              icon: const Icon(Icons.science_rounded),
              label:
                  const Text('Режим проверки', style: TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: Gap.sm),
            OutlinedButton.icon(
              key: const ValueKey<String>('adult:reset'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () => _reset(context),
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Сбросить профиль',
                  style: TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: Gap.sm),
            const Text(
                'Всё хранится только на этом устройстве. Аккаунта нет, '
                'имя, телефон и e-mail не спрашиваются.',
                style: kitSoft),
          ],
        ),
      ],
    );
  }

  /// 2–3 открытых вопроса по тому, что видно в снимке.
  static List<String> _questions(ResourceSnapshot s) => <String>[
        if (s.weekNo == 0)
          'Спросите, на что ребёнок хотел бы копить в игре и почему.',
        if (s.activeGoalId != null)
          'Спросите, почему выбрана цель «${catalogTitle(s.activeGoalId!)}» '
              'и сколько ещё осталось отложить.',
        if (s.experience > 0)
          'Спросите, какая работа понравилась и почему за одну платят '
              'больше, чем за другую.',
        if (s.owned.any((String id) => id.startsWith('pet_')))
          'Спросите, почему корм питомцу — обязательный счёт каждую неделю.',
        'Спросите, какое решение на этой неделе было самым трудным.',
      ].take(3).toList();

  Future<void> _reset(BuildContext context) async {
    final bool yes = await showDialog<bool>(
          context: context,
          builder: (BuildContext c) => AlertDialog(
            title: const Text('Сбросить профиль?'),
            content: const SingleChildScrollView(
              child: Text(
                'Удалится всё: недели, монеты, копилка, цель, покупки, '
                'питомцы, очки роста, имя и облик Финни. Игра начнётся со '
                'знакомства. Отменить нельзя.',
                style: kitText,
              ),
            ),
            actions: <Widget>[
              TextButton(
                key: const ValueKey<String>('adult:confirm:no'),
                style: TextButton.styleFrom(minimumSize: kitButton),
                onPressed: () => Navigator.of(c).pop(false),
                child: const Text('Отмена'),
              ),
              FilledButton(
                key: const ValueKey<String>('adult:confirm:yes'),
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(c).colorScheme.error,
                  minimumSize: kitButton,
                ),
                onPressed: () => Navigator.of(c).pop(true),
                child: const Text('Сбросить'),
              ),
            ],
          ),
        ) ??
        false;
    if (!yes || !context.mounted) return;
    context.read<WorldState>().reset();
    WorldDemoSession.resetDone = true;
    await Navigator.of(context)
        .pushNamedAndRemoveUntil(WorldRoutes.onboarding, (_) => false);
  }
}

class _Block extends StatelessWidget {
  const _Block(
      {required this.icon, required this.title, required this.children});

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Gap.md),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(icon, color: AppColors.primary),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Semantics(
                        header: true, child: Text(title, style: kitTitle)),
                  ),
                ],
              ),
              const SizedBox(height: Gap.sm),
              ...children,
            ],
          ),
        ),
      );
}

class _Line extends StatelessWidget {
  const _Line(this.text, {this.id});

  final String? id;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(text,
            key: id == null ? null : ValueKey<String>(id!), style: kitText),
      );
}

class _ChildAsks extends StatelessWidget {
  const _ChildAsks(this.question);

  final ChildQuestion question;

  @override
  Widget build(BuildContext context) => Panel(
        color: AppColors.needsBg,
        padding: const EdgeInsets.all(Gap.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Row(
              children: <Widget>[
                Icon(Icons.family_restroom_rounded, color: AppColors.needs),
                SizedBox(width: Gap.sm),
                Expanded(
                  child: Text('А это ребёнок спросит у вас',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.needs)),
                ),
              ],
            ),
            Text(question.ask, style: kitText),
            Text(question.why, style: kitSoft),
          ],
        ),
      );
}
