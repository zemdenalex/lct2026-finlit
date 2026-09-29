import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;

import '../../core/world_theme.dart';

/// Двигатель ходьбы от джойстика: пока ручка отведена, каждые кадр двигает
/// точку на `направление × скорость × время` и отдаёт её [onStep]. Ручка в
/// центре — тикер стоит, кадров не просит.
class JoystickDriver {
  JoystickDriver(TickerProvider vsync, {required this.onStep}) {
    _ticker = vsync.createTicker(_tick);
  }

  /// Шаг: сколько секунд прошло и куда смотрит ручка.
  final void Function(double seconds, Offset direction) onStep;

  late final Ticker _ticker;
  Offset _dir = Offset.zero;
  Duration _last = Duration.zero;

  /// Ручка отведена — Финни идёт.
  bool get moving => _dir != Offset.zero;

  void set(Offset dir) {
    _dir = dir.distance < 0.15 ? Offset.zero : dir;
    if (moving && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    } else if (!moving && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _tick(Duration elapsed) {
    final double dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (dt <= 0 || dt > 0.25) return;
    onStep(dt, _dir);
  }

  void dispose() {
    if (_ticker.isActive) _ticker.stop();
    _ticker.dispose();
  }
}

/// Плавающий джойстик — один на комнату и город (Денис, 29.09, 15:42:
/// «пусть виртуальный джойстик возникает в любом месте экрана, по которому
/// водит игрок… одинаковое управление и в доме и в городе»).
///
/// Постоянно его не видно. Палец лёг на сцену и повёл — под пальцем круг с
/// ручкой, Финни идёт; палец поднят — круга нет. Касание предмета или
/// здания — по-прежнему его действие: короткое касание — не ход пальцем.
///
/// [holdToStart] — для города, где простой ход пальцем листает карту:
/// джойстик появляется, если палец задержался на месте [hold] (как «нажать
/// и держать»), и дальше ведёт Финни. В комнате листать нечего — джойстик
/// сразу от хода пальцем. Выключенные «Анимации» — экран не включает его
/// вовсе ([enabled]).
class FloatingJoystick extends StatefulWidget {
  const FloatingJoystick({
    super.key,
    required this.child,
    required this.onChanged,
    this.enabled = true,
    this.holdToStart = false,
  });

  final Widget child;

  /// Направление ручки (длина 0…1); отпустил — ноль.
  final ValueChanged<Offset> onChanged;
  final bool enabled;
  final bool holdToStart;

  /// Диаметр круга, dp: палец семилетки.
  static const double size = 96;

  /// Сколько держать палец в городе, чтобы вместо прокрутки взять Финни.
  static const Duration hold = Duration(milliseconds: 250);

  /// Ход ручки: она целиком внутри круга.
  static const double travel = size / 2 - size * 0.21;

  @override
  State<FloatingJoystick> createState() => _FloatingJoystickState();
}

class _FloatingJoystickState extends State<FloatingJoystick> {
  Offset? _center;
  Offset _knob = Offset.zero;

  void _start(Offset at) {
    setState(() {
      _center = at;
      _knob = Offset.zero;
    });
  }

  void _move(Offset at) {
    final Offset? c = _center;
    if (c == null) return;
    Offset d = at - c;
    const double t = FloatingJoystick.travel;
    if (d.distance > t) d = d / d.distance * t;
    setState(() => _knob = d);
    widget.onChanged(d / t);
  }

  void _end() {
    if (_center == null) return;
    widget.onChanged(Offset.zero);
    setState(() => _center = null);
  }

  @override
  void didUpdateWidget(FloatingJoystick old) {
    super.didUpdateWidget(old);
    if (!widget.enabled && _center != null) {
      _center = null;
      widget.onChanged(Offset.zero);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final Widget detector = widget.holdToStart
        ? RawGestureDetector(
            behavior: HitTestBehavior.translucent,
            gestures: <Type, GestureRecognizerFactory>{
              LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<
                  LongPressGestureRecognizer>(
                () => LongPressGestureRecognizer(
                    duration: FloatingJoystick.hold, debugOwner: this),
                (LongPressGestureRecognizer r) => r
                  ..onLongPressStart =
                      ((LongPressStartDetails d) => _start(d.localPosition))
                  ..onLongPressMoveUpdate =
                      ((LongPressMoveUpdateDetails d) => _move(d.localPosition))
                  ..onLongPressEnd = ((_) => _end())
                  ..onLongPressCancel = _end,
              ),
            },
            child: widget.child,
          )
        : GestureDetector(
            // Центр — где палец лёг, а не где ход распознан (после сдвига).
            dragStartBehavior: DragStartBehavior.down,
            onPanStart: (DragStartDetails d) => _start(d.localPosition),
            onPanUpdate: (DragUpdateDetails d) => _move(d.localPosition),
            onPanEnd: (_) => _end(),
            onPanCancel: _end,
            child: widget.child,
          );
    final Offset? c = _center;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        detector,
        if (c != null)
          Positioned(
            left: c.dx - FloatingJoystick.size / 2,
            top: c.dy - FloatingJoystick.size / 2,
            child: IgnorePointer(child: JoystickPad(knob: _knob)),
          ),
      ],
    );
  }
}

/// Вид плавающего джойстика: круг и ручка. Касания не ловит — их ведёт
/// [FloatingJoystick]. От TalkBack скрыт: у него кнопки и касания мест.
class JoystickPad extends StatelessWidget {
  const JoystickPad({super.key, required this.knob});

  final Offset knob;

  @override
  Widget build(BuildContext context) {
    const double size = FloatingJoystick.size;
    const double k = size * 0.42;
    return ExcludeSemantics(
      child: SizedBox.square(
        key: const ValueKey<String>('joystick:pad'),
        dimension: size,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: WorldColors.panel.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                  border: Border.all(color: WorldColors.line, width: 2),
                ),
              ),
            ),
            Positioned(
              left: size / 2 + knob.dx - k / 2,
              top: size / 2 + knob.dy - k / 2,
              width: k,
              height: k,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: WorldColors.raised,
                  shape: BoxShape.circle,
                  border: Border.all(color: WorldColors.gold, width: 2),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
