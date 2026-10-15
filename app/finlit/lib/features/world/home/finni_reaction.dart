import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/icons.dart';
import '../../../core/theme.dart';
import '../../../core/world_theme.dart';
import '../../../domain/world/contract.dart';
import '../../../domain/world/fridge_stock.dart';

/// Реакция Финни (вариант A, выбор Дениса 15.10, `docs/final/pet-react`):
/// после решения Финни на 1,5 с меняет позу, над головой — строка причины;
/// в покое над ним одна строка состояния. Экономику не трогает: только то,
/// что уже есть в снимке мира.

/// Эмоция Финни. Позы нарисованы для радости и усталости; грусть и голод
/// пока обычной позой со строкой (арт — `docs/final/prompty-finni-final.txt`).
enum FinniMood { calm, joy, tired, sad, hungry }

/// Эмоция + одна строка для ребёнка.
@immutable
class FinniReaction {
  const FinniReaction(this.mood, this.line);

  final FinniMood mood;
  final String line;

  @override
  bool operator ==(Object other) =>
      other is FinniReaction && other.mood == mood && other.line == line;

  @override
  int get hashCode => Object.hash(mood, line);

  @override
  String toString() => 'FinniReaction($mood: $line)';
}

/// Тег позы в `finni_poses` для эмоции и облика; null — обычная поза.
String? finniPoseTag(FinniMood mood, int look) => switch (mood) {
      FinniMood.joy => 'joy-$look',
      FinniMood.tired => 'sleep-$look',
      _ => null,
    };

/// Строка состояния над Финни — всегда, коротко. [tiredBelow] — ⚡ самого
/// дешёвого действия: меньше — Финни устал.
FinniReaction finniStatus(
  ResourceSnapshot s, {
  required bool living,
  required double tiredBelow,
}) {
  // Пустой холодильник — не голод и не штраф (fridge_stock.dart): Финни
  // доест дома в итогах недели. Строка — факт, без «купи».
  if (living && s.mealsPerWeek > 0 && fridgeOf(s).portions == 0) {
    return const FinniReaction(FinniMood.hungry, 'Холодильник пуст');
  }
  if (living && s.energy + 1e-9 < tiredBelow) {
    return const FinniReaction(FinniMood.tired, 'Устал, пора спать');
  }
  if (s.happiness <= 30) {
    return const FinniReaction(FinniMood.sad, 'Грустно');
  }
  if (s.happiness >= 70) {
    return const FinniReaction(FinniMood.joy, 'Отличное настроение');
  }
  return const FinniReaction(FinniMood.calm, 'Всё хорошо');
}

/// Что изменилось между двумя снимками — одна реакция или null. Порядок —
/// от главного: рост, цель, голод, усталость, грусть, настроение, еда.
FinniReaction? reactionFor(
  ResourceSnapshot before,
  ResourceSnapshot after, {
  required double tiredBelow,
}) {
  if (after.stage.index > before.stage.index) {
    return const FinniReaction(FinniMood.joy, 'Финни вырос!');
  }
  final int toGoal = after.goal - before.goal;
  if (toGoal > 0) return FinniReaction(FinniMood.joy, '+$toGoal на цель!');
  if (after.weekNo > before.weekNo) {
    return const FinniReaction(FinniMood.joy, 'Новая неделя!');
  }
  final int foodBefore = fridgeOf(before).portions;
  final int foodAfter = fridgeOf(after).portions;
  if (foodBefore > 0 && foodAfter == 0) {
    return const FinniReaction(
        FinniMood.hungry, 'Холодильник пуст — доем дома в конце недели');
  }
  if (after.energy < before.energy - 1e-9 && after.energy + 1e-9 < tiredBelow) {
    return const FinniReaction(FinniMood.tired, 'Устал: пора спать');
  }
  if (before.want > 0 && after.want == 0 && after.goal == 0) {
    return const FinniReaction(FinniMood.sad, 'На цель ничего не осталось');
  }
  final int mood = after.happiness - before.happiness;
  if (mood >= 5) return const FinniReaction(FinniMood.joy, 'Стало веселее!');
  if (mood <= -5) return const FinniReaction(FinniMood.sad, 'Стало грустнее');
  if (foodAfter > foodBefore) {
    return const FinniReaction(FinniMood.joy, 'Еда есть!');
  }
  return null;
}

/// Строка над головой Финни: в покое — состояние, после решения — причина
/// (ярче, с рамкой). [hearts] — Финни погладили. Касания не ловит: Финни под
/// ней нажимается как раньше.
class FinniBadge extends StatelessWidget {
  const FinniBadge({
    super.key,
    required this.status,
    this.reaction,
    this.hearts = 0,
    this.maxWidth = 236,
  });

  final FinniReaction status;
  final FinniReaction? reaction;

  /// Номер поглаживания: новое число — новые сердечки (ключ анимации).
  final int hearts;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final FinniReaction? r = reaction;
    final bool motion =
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    final Widget label = Container(
      key: ValueKey<String>(
        r == null ? 'finni:status' : 'finni:reaction:${r.line}',
      ),
      constraints: BoxConstraints(maxWidth: maxWidth),
      padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: 4),
      decoration: BoxDecoration(
        color: WorldColors.panel.withValues(alpha: r == null ? 0.78 : 0.94),
        borderRadius: BorderRadius.circular(Radii.chip),
        border: r == null ? null : Border.all(color: _edge(r.mood), width: 2),
      ),
      child: Text(
        r?.line ?? status.line,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: r == null ? 14 : 15,
          height: 1.2,
          fontWeight: r == null ? FontWeight.w500 : FontWeight.w700,
          color: r == null ? WorldColors.textSoft : WorldColors.text,
        ),
      ),
    );
    return IgnorePointer(
      child: Semantics(
        liveRegion: r != null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (hearts > 0) _Hearts(key: ValueKey<int>(hearts), motion: motion),
            AnimatedSwitcher(
              duration:
                  motion ? const Duration(milliseconds: 150) : Duration.zero,
              child: label,
            ),
            const SizedBox(height: Gap.xs),
          ],
        ),
      ),
    );
  }

  static Color _edge(FinniMood m) => switch (m) {
        FinniMood.joy => WorldColors.gold,
        FinniMood.sad || FinniMood.hungry => WorldColors.wants,
        FinniMood.tired => WorldColors.textMute,
        FinniMood.calm => WorldColors.line,
      };
}

/// Два сердечка поднимаются и тают (0,9 с). «Анимации» выкл. — стоят.
class _Hearts extends StatelessWidget {
  const _Hearts({super.key, required this.motion});

  final bool motion;

  @override
  Widget build(BuildContext context) {
    Widget hearts(double t) => Opacity(
          opacity: motion ? (1 - t).clamp(0.0, 1.0) : 1,
          child: Transform.translate(
            offset: Offset(0, motion ? -18 * t : 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Transform.rotate(
                  angle: -math.pi / 14,
                  child: const Pictogram(
                    Pic.heart,
                    size: 20,
                    color: WorldColors.wants,
                  ),
                ),
                const SizedBox(width: Gap.xs),
                const Pictogram(Pic.heart, size: 26, color: WorldColors.wants),
              ],
            ),
          ),
        );
    return SizedBox(
      key: const ValueKey<String>('finni:hearts'),
      height: 30,
      child: motion
          ? TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: 1),
              duration: const Duration(milliseconds: 900),
              builder: (BuildContext context, double t, Widget? _) => hearts(t),
            )
          : hearts(0),
    );
  }
}
