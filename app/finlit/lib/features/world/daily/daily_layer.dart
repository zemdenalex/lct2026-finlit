import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme.dart';
import '../../../domain/world/contract.dart';
import '../world_state.dart';
import 'daily_card.dart';
import 'daily_rules.dart';

/// Карточка «Сегодня» над экраном [child] (комнатой), у кнопки «Сейчас»
/// (`room:now`): над ней в портрете, под ней в альбомной (там «Сейчас» —
/// вверху боковой панели). Комната о карточке не знает.
///
/// Дел нет (флаг `day_cycle.daily_activities` выключен) — ничего не рисует.
class DailyLayer extends StatefulWidget {
  const DailyLayer({super.key, required this.child});

  final Widget child;

  /// Ключ кнопки, к которой прижата карточка.
  static const String anchor = 'room:now';

  @override
  State<DailyLayer> createState() => _DailyLayerState();
}

class _DailyLayerState extends State<DailyLayer> {
  final GlobalKey _childKey = GlobalKey();
  Rect? _anchor;

  /// После каждого кадра — где «Сейчас» (раскладка меняется с размером
  /// экрана и фазой недели). Сходится за кадр: перерисовка только при сдвиге.
  void _measure(Duration _) {
    if (!mounted) return;
    final Rect? r = _rectOf(DailyLayer.anchor);
    if (r != _anchor) setState(() => _anchor = r);
  }

  Rect? _rectOf(String key) {
    final BuildContext? root = _childKey.currentContext;
    final RenderObject? me = context.findRenderObject();
    if (root == null || me is! RenderBox || !me.hasSize) return null;
    final ValueKey<String> want = ValueKey<String>(key);
    Element? found;
    void visit(Element e) {
      if (found != null) return;
      if (e.widget.key == want) {
        found = e;
        return;
      }
      e.visitChildElements(visit);
    }

    (root as Element).visitChildElements(visit);
    final RenderObject? ro = found?.renderObject;
    if (ro is! RenderBox || !ro.hasSize || !ro.attached) return null;
    return ro.localToGlobal(Offset.zero, ancestor: me) & ro.size;
  }

  @override
  Widget build(BuildContext context) {
    final WorldState ws = context.watch<WorldState>();
    final DailyRules? rules = DailyRules.of(ws.world);
    final Widget child = KeyedSubtree(key: _childKey, child: widget.child);
    if (rules == null || ws.phase != WeekPhase.living) return child;
    WidgetsBinding.instance.addPostFrameCallback(_measure);
    final Rect? a = _anchor;
    return LayoutBuilder(
      builder: (BuildContext c, BoxConstraints box) {
        final double h = box.maxHeight;
        final bool above = a != null && a.center.dy > h / 2;
        return Stack(
          children: <Widget>[
            child,
            if (a != null)
              Positioned(
                left: a.left,
                width: a.width,
                top: above ? null : a.bottom + Gap.xs,
                bottom: above ? h - a.top + Gap.xs : null,
                child: DailyCard(rules: rules),
              ),
          ],
        );
      },
    );
  }
}
