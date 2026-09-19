import 'dart:async';

import 'package:flutter/material.dart';

import 'package:provider/provider.dart';

import '../app_state.dart';
import '../domain/game.dart' show ActionResult;
import '../domain/phrases.dart';
import 'feel.dart';
import 'icons.dart';
import 'speaker.dart';
import '../domain/models/envelope.dart';
import '../domain/models/pet.dart';
import 'theme.dart';

/// Сумма монеток. Всегда с подписью и иконкой: «12» без единицы измерения
/// семилетке ничего не говорит.
class Coins extends StatelessWidget {
  const Coins(this.amount, {super.key, this.size = 20, this.color});

  final int amount;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$amount ${_word(amount)}',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Pictogram(Pic.coin, size: size, color: color ?? AppColors.coin),
          const SizedBox(width: Gap.xs),
          Text('$amount',
              style: TextStyle(
                fontSize: size,
                fontWeight: FontWeight.w800,
                color: color ?? AppColors.ink,
              )),
        ],
      ),
    );
  }

  static String _word(int n) {
    final int m10 = n % 10;
    final int m100 = n % 100;
    if (m100 >= 11 && m100 <= 14) return 'монеток';
    if (m10 == 1) return 'монетка';
    if (m10 >= 2 && m10 <= 4) return 'монетки';
    return 'монеток';
  }

  /// «раз / раза / раз» — для числа решений, а не монеток.
  static String timesWord(int n) => Phrases.timesWord(n);

  static String word(int n) => _word(n);

  /// Винительный падеж: «взять одну монетку», а не «взять 1 монетка».
  ///
  /// Мелочь, которая сразу видна ребёнку и взрослому: согласование
  /// числительного с существительным — первое, на чём спотыкается
  /// подставленный в шаблон текст.
  static String wordAccusative(int n) {
    final int m10 = n % 10;
    final int m100 = n % 100;
    if (m100 >= 11 && m100 <= 14) return 'монеток';
    if (m10 == 1) return 'монетку';
    if (m10 >= 2 && m10 <= 4) return 'монетки';
    return 'монеток';
  }
}

/// Шкала состояния питомца.
///
/// §3.6.5: цвет не единственный носитель смысла — рядом иконка, подпись
/// словами и заполненные точки, которые видно в градациях серого.
///
/// Точки загораются по одной (§6 «Движения»): показатель вырос на две —
/// видно, что загорелись именно две, и какие. Мгновенная перерисовка этого
/// не показывает: число точек меняется, а что изменилось — нет.
class MeterRow extends StatefulWidget {
  const MeterRow({super.key, required this.meter, required this.value});

  final Meter meter;
  final int value;

  /// Сколько точек горит при таком значении. Одна точка — два очка.
  static int dotsOf(int value) => (value / 2).round().clamp(0, 5);

  @override
  State<MeterRow> createState() => _MeterRowState();
}

class _MeterRowState extends State<MeterRow>
    with SingleTickerProviderStateMixin {
  /// 🔴 Создаётся в initState, а не лениво при объявлении: поле, до которого
  /// впервые дошли из dispose, создаёт тикер на уже отсоединённом элементе.
  late final AnimationController _fill;

  /// Сколько точек горело до роста — с них начинается заливка.
  late int _from;

  @override
  void initState() {
    super.initState();
    _fill = AnimationController(
      vsync: this,
      duration: Motion.meterDot,
      // 1 — покой: точки уже на местах. Первый кадр экрана ничего не
      // разжигает, иначе шкала «наливалась» бы при каждом открытии экрана,
      // а §6 разрешает движение только в ответ на действие.
      value: 1,
    );
    _from = MeterRow.dotsOf(widget.value);
  }

  @override
  void didUpdateWidget(MeterRow old) {
    super.didUpdateWidget(old);
    final int before = MeterRow.dotsOf(old.value);
    final int now = MeterRow.dotsOf(widget.value);
    if (now == before) return;
    // 🔴 Без setState: didUpdateWidget вызывается внутри перестроения, и
    // следом кадр всё равно строится заново — второй запрос только помечал
    // бы элемент грязным посреди сборки.
    //
    // Убавление показывается сразу: «стало меньше» — не радость, растягивать
    // её на секунду незачем.
    if (now < before) {
      _from = now;
      _fill.value = 1;
      return;
    }
    _from = before;
    _fill
      ..duration = context.motion(Motion.meterDot * (now - before))
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${widget.meter.title}: ${widget.meter.label(widget.value)}, '
          '${widget.value} из ${PetMeters.max}',
      excludeSemantics: true,
      child: Row(
        children: <Widget>[
          Pictogram(_pic, size: 22, color: AppColors.inkSoft),
          const SizedBox(width: Gap.sm),
          // Подпись занимает столько, сколько есть: фиксированная колонка
          // в 92 dp ломала «перекусил бы» на две строки при ширине 360.
          Expanded(
            child: Text(
              widget.meter.label(widget.value),
              maxLines: 1,
              overflow: TextOverflow.fade,
              softWrap: false,
              style: const TextStyle(fontSize: 16, color: AppColors.ink),
            ),
          ),
          const SizedBox(width: Gap.sm),
          // 🔴 Точки рисует painter, а не пять Container'ов: кадр заливки
          // не проходит ни build, ни layout — только repaint по тику.
          CustomPaint(
            size: const Size(_MeterDots.width, _MeterDots.dot),
            painter: _MeterDots(
              progress: _fill,
              from: _from,
              to: MeterRow.dotsOf(widget.value),
            ),
          ),
        ],
      ),
    );
  }

  Pic get _pic => switch (widget.meter) {
        Meter.fullness => Pic.bowl,
        Meter.cleanliness => Pic.drop,
        Meter.mood => Pic.smile,
      };
}

/// Пять точек показателя: от [from] загоревшихся к [to].
class _MeterDots extends CustomPainter {
  _MeterDots({
    required this.progress,
    required this.from,
    required this.to,
  }) : super(repaint: progress);

  static const double dot = 14;
  static const double step = 18;
  static const double width = step * 5;

  final Animation<double> progress;
  final int from;
  final int to;

  // 🔴 Paint'ы — поля, а не локальные переменные: `paint()` на анимации
  // вызывается каждый кадр, и создание объекта там — мусор на ровном месте.
  final Paint _ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
  final Paint _core = Paint()
    ..style = PaintingStyle.fill
    ..color = AppColors.primary;

  @override
  void paint(Canvas canvas, Size size) {
    final double lit = from + (to - from) * progress.value;
    for (int i = 0; i < 5; i++) {
      // Сколько залито именно в этой точке: 0 — пустая, 1 — горит.
      final double k = (lit - i).clamp(0.0, 1.0);
      final Offset c = Offset(i * step + dot / 2, size.height / 2);
      _ring.color = Color.lerp(AppColors.line, AppColors.primary, k)!;
      canvas.drawCircle(c, dot / 2 - 1, _ring);
      if (k > 0) canvas.drawCircle(c, dot / 2 * k, _core);
    }
  }

  @override
  bool shouldRepaint(_MeterDots old) =>
      old.from != from || old.to != to || old.progress != progress;
}

/// Число, которое досчитывает до нового значения, а не прыгает.
///
/// Конечное значение всегда равно модели: анимируется только показ. Подпись
/// («монетки») берётся из [value], а не из промежуточного числа — иначе
/// слово мигало бы на каждом кадре.
class CountUp extends StatelessWidget {
  const CountUp({super.key, required this.value, required this.builder});

  final int value;
  final Widget Function(BuildContext context, int shown) builder;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      // begin не задан: первый показ числа — не событие, досчитывать
      // от нуля при открытии экрана было бы тем самым «движением само
      // по себе», которое §6 запрещает.
      tween: Tween<double>(end: value.toDouble()),
      duration: context.motion(Motion.count),
      curve: Motion.travel,
      builder: (BuildContext c, double v, Widget? _) =>
          builder(c, v.round()),
    );
  }
}

/// Конверт: цвет, иконка, название, сумма. Четыре канала смысла вместо одного.
class EnvelopeCard extends StatelessWidget {
  const EnvelopeCard({
    super.key,
    required this.envelope,
    required this.amount,
    this.planned,
    this.onTap,
    this.compact = false,
  });

  final Envelope envelope;
  final int amount;
  final int? planned;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final Color c = AppColors.of(envelope);
    return Semantics(
      button: onTap != null,
      label: 'Конверт «${envelope.title}», $amount ${Coins.word(amount)}'
          '${planned == null ? '' : ', по плану $planned'}',
      excludeSemantics: true,
      child: Material(
        color: AppColors.bgOf(envelope),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            constraints: BoxConstraints(minHeight: compact ? 72 : TapSize.primary + 24),
            padding: EdgeInsets.all(compact ? Gap.sm : Gap.md),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: c.withValues(alpha: 0.35), width: 2),
            ),
            child: Column(
              crossAxisAlignment: compact
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (compact) ...<Widget>[
                  // 🔴 Иконка над названием, а не рядом. Три карточки в ряд
                  // на 360 dp дают около 112 dp на карточку, и «Копилка»
                  // рядом с иконкой ломалась на три строки. Тесты этого
                  // не ловили: Text переносит слова, а не переполняется.
                  Pictogram(AppColors.picOf(envelope), size: 22, color: c),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      envelope.title,
                      maxLines: 1,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: c),
                    ),
                  ),
                ] else
                  Row(
                    children: <Widget>[
                      Pictogram(AppColors.picOf(envelope), size: 22, color: c),
                      const SizedBox(width: Gap.xs),
                      Expanded(
                        child: Text(envelope.title,
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: c)),
                      ),
                    ],
                  ),
                const SizedBox(height: Gap.xs),
                Coins(amount, size: compact ? 20 : 24),
                if (planned != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('по плану $planned',
                        style: const TextStyle(
                            fontSize: 14, color: AppColors.inkSoft)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Крупная кнопка раздела на главном экране.
class SectionTile extends StatelessWidget {
  const SectionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.badge,
  });

  final Pic icon;
  final String title;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: badge == null ? title : '$title, $badge',
      excludeSemantics: true,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            constraints: const BoxConstraints(minHeight: TapSize.primary + 16),
            padding: const EdgeInsets.symmetric(
                horizontal: Gap.sm, vertical: Gap.sm),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line, width: 2),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Pictogram(icon, size: 30, color: AppColors.primary),
                const SizedBox(height: Gap.xs),
                Text(title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600)),
                if (badge != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(badge!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 13, color: AppColors.inkSoft)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Хочет ли ребёнок слушать объяснения и может ли устройство их прочитать.
///
/// Читается через try/catch: карточку последствия показывают и виджет-тесты,
/// где провайдера над деревом нет, и падать из-за озвучки она не должна.
bool _canSpeak(BuildContext context) {
  if (!Speaker.instance.available) return false;
  // 🔴 «Звуки» выключают и голос тоже. Раньше речь висела только на
  // `readAloud`, и ребёнок, выключивший звуки, продолжал слушать Финни:
  // §3.6.7 обещает тишину, а приложение её не давало.
  if (!context.soundOn) return false;
  try {
    return context.read<AppState>().game.profile.settings.readAloud;
  } on Object {
    return false;
  }
}

/// Карточка последствия (§2.5.9): что изменилось · почему · что дальше.
///
/// Здесь же — единственный отклик на действие: карточка показывается после
/// каждого игрового события, поэтому новый экран получает звук §3.6.7
/// даром и не может забыть его подключить.
Future<void> showFeedback(
  BuildContext context,
  ActionResult f, {
  Cue cue = Cue.done,
}) {
  unawaited(context.cue(cue));
  final bool speak = _canSpeak(context);
  if (speak) {
    Speaker.instance.speak(
      <String>[f.title, f.text, if (f.nextStep != null) f.nextStep!].join('. '),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    // §3.6.7: с выключёнными анимациями карточка не выезжает, а появляется.
    sheetAnimationStyle: AnimationStyle(
      duration: context.motion(const Duration(milliseconds: 250)),
      reverseDuration: context.motion(const Duration(milliseconds: 200)),
    ),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (BuildContext ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(f.title,
                        style: Theme.of(ctx).textTheme.headlineSmall),
                  ),
                ),
                if (speak)
                  IconButton(
                    tooltip: 'Прослушать',
                    iconSize: 30,
                    constraints: const BoxConstraints(
                        minWidth: TapSize.min, minHeight: TapSize.min),
                    icon: const Pictogram(Pic.sound,
                        size: 30, color: AppColors.primary),
                    onPressed: () => Speaker.instance.speak(
                      <String>[
                        f.title,
                        f.text,
                        if (f.nextStep != null) f.nextStep!,
                      ].join('. '),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: Gap.sm),
            Text(f.text, style: Theme.of(ctx).textTheme.bodyLarge),
            if (f.nextStep != null) ...<Widget>[
              const SizedBox(height: Gap.md),
              Container(
                padding: const EdgeInsets.all(Gap.md),
                decoration: BoxDecoration(
                  color: AppColors.needsBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Pictogram(Pic.arrowRight,
                        size: 22, color: AppColors.needs),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: Text(f.nextStep!,
                          style: const TextStyle(fontSize: 16)),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: Gap.lg),
            FilledButton(
              onPressed: () {
                Speaker.instance.stop();
                Navigator.of(ctx).pop();
              },
              child: const Text('Понятно'),
            ),
          ],
        ),
      ),
    ),
  );
}
