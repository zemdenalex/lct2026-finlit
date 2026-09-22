import 'dart:math' as math;

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';

import '../domain/models/pet.dart';
import '../domain/models/profile.dart';

/// Финни рисуется кодом, а не картинками.
///
/// 🔴 Это не красивость, а ответ на §3.3 ТЗ: «все использованные изображения,
/// шрифты, звуки и библиотеки должны иметь право на использование». Векторный
/// питомец, нарисованный в этом файле, не имеет правообладателя кроме команды,
/// не весит ни килобайта в APK, масштабируется без потерь и не требует
/// экспорта из Figma в спринте, где дизайнер занят экранами.
///
/// Девять визуально различимых комбинаций (§2.6) получаются как
/// три вида × три расцветки; аксессуары и стадии добавляют ещё.
class FinniPalette {
  const FinniPalette(this.body, this.shade, this.belly);

  final Color body;
  final Color shade;
  final Color belly;

  static FinniPalette of(PetPalette p) => switch (p) {
        PetPalette.mint =>
          const FinniPalette(Color(0xFF7FD1AE), Color(0xFF3C9C77), Color(0xFFE9F8F1)),
        PetPalette.apricot =>
          const FinniPalette(Color(0xFFF2A65A), Color(0xFFC0702A), Color(0xFFFDF0E2)),
        PetPalette.lilac =>
          const FinniPalette(Color(0xFFB9A0E3), Color(0xFF7B5EA7), Color(0xFFF2ECFB)),
      };
}

class FinniView extends StatelessWidget {
  const FinniView({
    super.key,
    required this.species,
    required this.palette,
    required this.stage,
    required this.meters,
    this.accessories = const <String>{},
    this.size = 180,
    this.grow,
    this.hop,
  });

  final PetSpecies species;
  final PetPalette palette;
  final PetStage stage;
  final PetMeters meters;
  final Set<String> accessories;
  final double size;

  /// Рост на новую стадию: 0 — начало движения, 1 — покой.
  ///
  /// Кривую задаёт вызывающий экран ([Motion.stageCurve] с перелётом), здесь
  /// значение только читается. Не задан — Финни не растёт: §6 разрешает
  /// движение исключительно в ответ на действие ребёнка, поэтому по
  /// умолчанию питомец неподвижен.
  final Animation<double>? grow;

  /// Кивок в ответ на действие: 0 — начало, 1 — покой.
  final Animation<double>? hop;

  @override
  Widget build(BuildContext context) {
    // §3.6.5: настроение читается не только по мимике, но и подписью рядом —
    // подпись рисует вызывающий экран. Здесь — доступное описание для TalkBack.
    return Semantics(
      label: '${species.title}, ${palette.title.toLowerCase()}. '
          '${stage.title}. ${Meter.mood.label(meters.mood)}',
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _FinniPainter(
            species: species,
            palette: FinniPalette.of(palette),
            stage: stage,
            meters: meters,
            accessories: accessories,
            grow: grow,
            hop: hop,
          ),
        ),
      ),
    );
  }
}

class _FinniPainter extends CustomPainter {
  /// 🔴 `repaint` — единственный способ анимировать здесь: кадр движения
  /// тогда не проходит ни build, ни layout, а только перерисовку. Оборачивать
  /// питомца в `Transform`/`AnimatedBuilder` было бы перестроением дерева
  /// на каждый кадр ради двух чисел.
  _FinniPainter({
    required this.species,
    required this.palette,
    required this.stage,
    required this.meters,
    required this.accessories,
    this.grow,
    this.hop,
  }) : super(repaint: Listenable.merge(<Listenable?>[grow, hop]));

  final PetSpecies species;
  final FinniPalette palette;
  final PetStage stage;
  final PetMeters meters;
  final Set<String> accessories;
  final Animation<double>? grow;
  final Animation<double>? hop;

  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.shortestSide;
    final Offset c = Offset(size.width / 2, size.height / 2);

    // Рост и кивок — это преобразование холста, а не другая картинка:
    // ни одна из формул ниже про них не знает.
    //
    // Масштаб держится в пределах 0.86…1.03 (перелёт кривой): крупнее —
    // и Финни вылезет за отведённый ему квадрат, а список его обрежет.
    final double scale = grow == null ? 1.0 : 0.86 + 0.14 * grow!.value;
    // Кивок: сначала пригнулся, потом вернулся с перелётом вверх.
    final double nod = hop == null ? 0.0 : s * 0.05 * (1 - hop!.value);
    canvas.save();
    canvas.translate(c.dx, c.dy + nod);
    canvas.scale(scale);
    canvas.translate(-c.dx, -c.dy);

    // 🔴 Стадия меняет не масштаб, а пропорции. Разница в 14 % по размеру
    // на статичном экране не видна вовсе: рядом не с чем сравнить. Видно
    // другое — что у малыша голова больше туловища, а к третьей стадии
    // силуэт вытягивается. Это тот же приём, которым отличают детёныша
    // от взрослого во всей мультипликации.
    final ({double grow, double headK, double bodyK, double gap}) f =
        switch (stage) {
      PetStage.novice => (grow: 0.90, headK: 0.295, bodyK: 0.190, gap: 0.075),
      PetStage.saver => (grow: 0.96, headK: 0.265, bodyK: 0.225, gap: 0.110),
      PetStage.planner => (grow: 1.00, headK: 0.240, bodyK: 0.250, gap: 0.140),
    };

    final Paint body = Paint()..color = palette.body;
    final Paint shade = Paint()..color = palette.shade;
    final Paint belly = Paint()..color = palette.belly;
    final Paint ink = Paint()..color = const Color(0xFF2B2B33);

    /// Настроение как непрерывная величина, а не два состояния.
    final double joy = (meters.mood / PetMeters.max).clamp(0.0, 1.0);

    final double headR = s * f.headK * f.grow;
    final Offset head = c.translate(0, -s * f.gap * f.grow);
    final double bodyR = s * f.bodyK * f.grow;
    final Offset torso = c.translate(0, s * (f.gap + 0.09) * f.grow);

    _tail(canvas, torso, bodyR, shade, body);

    // Туловище
    canvas.drawOval(
      Rect.fromCenter(
          center: torso, width: bodyR * 2.05, height: bodyR * 1.85),
      body,
    );
    canvas.drawOval(
      Rect.fromCenter(
          center: torso.translate(0, bodyR * 0.16),
          width: bodyR * 1.25,
          height: bodyR * 1.1),
      belly,
    );

    // 🔴 Лапы намеренно разные. Идеальная симметрия читается как значок,
    // а не как существо: одна лапа вынесена вперёд и чуть крупнее, и этого
    // хватает, чтобы поза перестала быть чертёжной.
    canvas.drawOval(
      Rect.fromCenter(
        center: torso.translate(-bodyR * 0.62, bodyR * 0.88),
        width: bodyR * 0.70,
        height: bodyR * 0.44,
      ),
      shade,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: torso.translate(bodyR * 0.50, bodyR * 0.82),
        width: bodyR * 0.58,
        height: bodyR * 0.38,
      ),
      shade,
    );

    // Голова наклонена, и тем сильнее, чем лучше настроение. Наклон —
    // самый дешёвый способ показать живое; он же не даёт лицу совпасть
    // с вертикальной осью туловища.
    final double tilt = (0.10 + 0.11 * joy) * (species == PetSpecies.owl ? 0.6 : 1.0);
    canvas.save();
    canvas.translate(head.dx, head.dy);
    canvas.rotate(-tilt);
    canvas.translate(-head.dx, -head.dy);

    _ears(canvas, head, headR, body, shade);
    canvas.drawCircle(head, headR, body);

    if (species == PetSpecies.fox) {
      canvas.drawOval(
        Rect.fromCenter(
            center: head.translate(0, headR * 0.34),
            width: headR * 1.5,
            height: headR * 0.95),
        belly,
      );
    }

    _face(canvas, head, headR, ink, joy);
    _muzzle(canvas, head, headR, ink, belly, joy);

    if (accessories.contains('hat')) _hat(canvas, head, headR);
    canvas.restore();

    if (stage == PetStage.saver) _heldCoin(canvas, torso, bodyR);
    if (stage == PetStage.planner) _piggyBank(canvas, torso, bodyR, shade);

    canvas.restore();
  }

  void _tail(Canvas canvas, Offset torso, double r, Paint shade, Paint body) {
    final Path tail = Path();
    switch (species) {
      case PetSpecies.squirrel:
        // 🔴 Хвост уходит от туловища и не возвращается к нему. В первой
        // версии оба конца упирались в бок, и силуэт читался как ручка
        // кружки, а не как кот.
        tail
          ..moveTo(torso.dx + r * 0.80, torso.dy + r * 0.55)
          ..cubicTo(
            torso.dx + r * 1.95, torso.dy + r * 0.60,
            torso.dx + r * 2.05, torso.dy - r * 0.70,
            torso.dx + r * 1.35, torso.dy - r * 1.15,
          );
        canvas.drawPath(
          tail,
          Paint()
            ..color = shade.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * 0.28
            ..strokeCap = StrokeCap.round,
        );
      case PetSpecies.fox:
        tail
          ..moveTo(torso.dx + r * 0.7, torso.dy + r * 0.3)
          ..cubicTo(
            torso.dx + r * 2.2, torso.dy + r * 0.25,
            torso.dx + r * 1.9, torso.dy - r * 1.1,
            torso.dx + r * 0.8, torso.dy - r * 0.5,
          )
          ..close();
        canvas.drawPath(tail, shade);
      case PetSpecies.owl:
        // Крылья вместо хвоста.
        for (final double sgn in <double>[-1, 1]) {
          canvas.drawOval(
            Rect.fromCenter(
              center: torso.translate(sgn * r * 0.92, 0),
              width: r * 0.55,
              height: r * 1.35,
            ),
            shade,
          );
        }
    }
  }

  void _ears(Canvas canvas, Offset head, double r, Paint body, Paint shade) {
    switch (species) {
      case PetSpecies.squirrel:
        for (final double sgn in <double>[-1, 1]) {
          final Path ear = Path()
            ..moveTo(head.dx + sgn * r * 0.62, head.dy - r * 0.62)
            ..lineTo(head.dx + sgn * r * 0.95, head.dy - r * 1.45)
            ..lineTo(head.dx + sgn * r * 0.14, head.dy - r * 0.98)
            ..close();
          canvas.drawPath(ear, body);
        }
      case PetSpecies.fox:
        for (final double sgn in <double>[-1, 1]) {
          final Path ear = Path()
            ..moveTo(head.dx + sgn * r * 0.55, head.dy - r * 0.68)
            ..lineTo(head.dx + sgn * r * 1.05, head.dy - r * 1.75)
            ..lineTo(head.dx + sgn * r * 0.05, head.dy - r * 1.0)
            ..close();
          canvas.drawPath(ear, body);
          final Path inner = Path()
            ..moveTo(head.dx + sgn * r * 0.5, head.dy - r * 0.78)
            ..lineTo(head.dx + sgn * r * 0.86, head.dy - r * 1.48)
            ..lineTo(head.dx + sgn * r * 0.2, head.dy - r * 1.0)
            ..close();
          canvas.drawPath(inner, shade);
        }
      case PetSpecies.owl:
        for (final double sgn in <double>[-1, 1]) {
          final Path tuft = Path()
            ..moveTo(head.dx + sgn * r * 0.40, head.dy - r * 0.80)
            ..lineTo(head.dx + sgn * r * 0.70, head.dy - r * 1.42)
            ..lineTo(head.dx + sgn * r * 0.08, head.dy - r * 1.02)
            ..close();
          canvas.drawPath(tuft, shade);
        }
    }
  }

  void _face(Canvas canvas, Offset head, double r, Paint ink, double joy) {
    // Голод читается по лицу раньше, чем по шкале: это и есть обратная
    // связь, которую §2.5.9.1 требует делать заметной.
    final bool droopy = meters.fullness <= 3 || meters.mood <= 3;
    final double eyeDx = r * (species == PetSpecies.owl ? 0.40 : 0.33);
    final double eyeDy = -r * 0.06;

    // Глаза раскрываются вместе с настроением: у довольного питомца зрачок
    // крупнее. Разница небольшая, но именно она отличает «рад» от «терпит».
    final double base = r * (species == PetSpecies.owl ? 0.20 : 0.13);
    final double eyeR = base * (0.88 + 0.24 * joy);

    final Paint stroke = Paint()
      ..color = ink.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.07
      ..strokeCap = StrokeCap.round;

    for (final double sgn in <double>[-1, 1]) {
      final Offset e = head.translate(sgn * eyeDx, eyeDy);
      if (species == PetSpecies.owl) {
        canvas.drawCircle(e, eyeR * 1.5, Paint()..color = palette.belly);
      }
      if (droopy) {
        // Прикрытые глаза — «задумался», а не «страдает». §3.5 запрещает
        // запугивать; ни в одном состоянии Финни не плачет.
        canvas.drawArc(
          Rect.fromCircle(center: e, radius: eyeR),
          math.pi,
          math.pi,
          false,
          stroke,
        );
      } else {
        canvas.drawCircle(e, eyeR, ink);
        // Два блика, а не один: крупный сверху и маленький снизу. Один блик
        // читается как дефект печати, два — как влажный живой глаз.
        canvas.drawCircle(
          e.translate(eyeR * 0.34, -eyeR * 0.34),
          eyeR * 0.36,
          Paint()..color = Colors.white,
        );
        canvas.drawCircle(
          e.translate(-eyeR * 0.30, eyeR * 0.36),
          eyeR * 0.15,
          Paint()..color = Colors.white.withValues(alpha: 0.75),
        );
      }

      // 🔴 Бровь — симметричная дуга, поднятая над глазом целиком, и её
      // высота растёт с настроением. Наклонной она не бывает ни при каком
      // состоянии: поднятый внешний край читается как злость, поднятый
      // внутренний — как обида. Первая версия наклоняла внешний край, и
      // на листе превью довольный лис выглядел рассерженным.
      final double lift = eyeR * (1.55 + 0.75 * joy);
      final double arch = eyeR * (0.30 + 0.45 * joy);
      final double halfW = eyeR * 1.05;
      canvas.drawPath(
        Path()
          ..moveTo(e.dx - halfW, e.dy - lift)
          ..quadraticBezierTo(e.dx, e.dy - lift - arch, e.dx + halfW, e.dy - lift),
        stroke,
      );
    }

    // Румянец появляется только на верхнем краю настроения — это награда,
    // а не постоянная деталь.
    if (joy >= 0.8) {
      final Paint blush = Paint()
        ..color = const Color(0xFFE8748C).withValues(alpha: 0.35);
      for (final double sgn in <double>[-1, 1]) {
        canvas.drawOval(
          Rect.fromCenter(
            center: head.translate(sgn * r * 0.62, r * 0.22),
            width: r * 0.34,
            height: r * 0.20,
          ),
          blush,
        );
      }
    }
  }

  void _muzzle(
      Canvas canvas, Offset head, double r, Paint ink, Paint belly, double joy) {
    final Offset m = head.translate(0, r * 0.34);
    if (species == PetSpecies.owl) {
      final Path beak = Path()
        ..moveTo(m.dx - r * 0.14, m.dy - r * 0.05)
        ..lineTo(m.dx + r * 0.14, m.dy - r * 0.05)
        ..lineTo(m.dx, m.dy + r * 0.27)
        ..close();
      canvas.drawPath(beak, Paint()..color = const Color(0xFFE8A33D));
      return;
    }

    canvas.drawCircle(m.translate(0, -r * 0.04), r * 0.09, ink);

    final Paint line = Paint()
      ..color = ink.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.065
      ..strokeCap = StrokeCap.round;

    // Улыбка растёт плавно. Вниз рот не загибается ни при каком настроении:
    // грустный питомец — это механика вины, а §3.5 её запрещает.
    final double mouthW = r * (0.24 + 0.10 * joy);
    final double curve = r * (0.03 + 0.21 * joy);
    final Path mouth = Path()
      ..moveTo(m.dx - mouthW, m.dy + r * 0.10)
      ..quadraticBezierTo(m.dx, m.dy + r * 0.10 + curve, m.dx + mouthW,
          m.dy + r * 0.10);
    canvas.drawPath(mouth, line);

    if (species == PetSpecies.squirrel) {
      // Усы подняты к носу и укорочены: в первой версии они шли через
      // линию рта, и улыбка пропадала в них целиком.
      for (final double sgn in <double>[-1, 1]) {
        for (final double dy in <double>[-0.10, 0.02]) {
          canvas.drawLine(
            m.translate(sgn * r * 0.20, r * (dy - 0.06)),
            m.translate(sgn * r * 0.70, r * (dy * 1.8 - 0.14)),
            line,
          );
        }
      }
    }
  }

  void _hat(Canvas canvas, Offset head, double r) {
    final Paint felt = Paint()..color = const Color(0xFFD94F4F);
    final Rect brim = Rect.fromCenter(
      center: head.translate(0, -r * 0.88),
      width: r * 1.9,
      height: r * 0.34,
    );
    canvas.drawRRect(
        RRect.fromRectAndRadius(brim, Radius.circular(r * 0.17)), felt);
    final Path cap = Path()
      ..moveTo(head.dx - r * 0.72, head.dy - r * 0.95)
      ..quadraticBezierTo(
          head.dx, head.dy - r * 1.95, head.dx + r * 0.72, head.dy - r * 0.95)
      ..close();
    canvas.drawPath(cap, felt);
    canvas.drawCircle(head.translate(0, -r * 1.62), r * 0.17,
        Paint()..color = const Color(0xFFFFE08A));
  }

  /// У второй стадии появляется монетка в лапе: «уже откладывает».
  void _heldCoin(Canvas canvas, Offset torso, double r) {
    // Монетка держится перед животом обеими лапами. В первой версии она
    // лежала под лапой и читалась не как монетка, а как третья ступня.
    final Offset p = torso.translate(0, r * 0.52);
    final double cr = r * 0.40;
    canvas.drawCircle(p, cr, Paint()..color = const Color(0xFFDFA22C));
    canvas.drawCircle(
      p,
      cr * 0.74,
      Paint()
        ..color = const Color(0xFFA8720F)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.055,
    );
    // Лапы поверх монетки — иначе она выглядит приклеенной.
    for (final double sgn in <double>[-1, 1]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: p.translate(sgn * cr * 0.92, cr * 0.16),
          width: r * 0.40,
          height: r * 0.30,
        ),
        Paint()..color = palette.shade,
      );
    }
  }

  /// У третьей стадии появляется своя копилка — признак, который видно
  /// на статичном скриншоте, а не только по размеру.
  void _piggyBank(Canvas canvas, Offset torso, double r, Paint shade) {
    // 🔴 Это банка-копилка, а не сундук. Прямоугольник со щелью, который был
    // здесь раньше, на листе превью читался как жёлтый чемоданчик. Форма
    // намеренно повторяет пиктограмму конверта «Копилка» (Pic.jar):
    // один и тот же предмет в интерфейсе и на питомце.
    final Offset p = torso.translate(-r * 0.98, r * 0.62);
    final double w = r * 0.66;
    final double h = r * 0.74;

    final Paint glass = Paint()..color = const Color(0xFFBFD4EE);
    final Paint rim = Paint()..color = const Color(0xFF7D93B5);

    // Тулово банки — со скруглёнными плечиками.
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromCenter(center: p.translate(0, h * 0.10), width: w, height: h * 0.80),
        topLeft: Radius.circular(w * 0.34),
        topRight: Radius.circular(w * 0.34),
        bottomLeft: Radius.circular(w * 0.22),
        bottomRight: Radius.circular(w * 0.22),
      ),
      glass,
    );
    // Крышка и щель для монетки.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: p.translate(0, -h * 0.36), width: w * 0.82, height: h * 0.20),
        Radius.circular(w * 0.09),
      ),
      rim,
    );
    canvas.drawLine(
      p.translate(-w * 0.20, -h * 0.36),
      p.translate(w * 0.20, -h * 0.36),
      Paint()
        ..color = const Color(0xFF2B2B33)
        ..strokeWidth = r * 0.055
        ..strokeCap = StrokeCap.round,
    );
    // Монетки внутри — видно, что копилка не пустая.
    for (final (double dx, double dy) in <(double, double)>[
      (-0.18, 0.22),
      (0.16, 0.14),
      (0.00, 0.30),
    ]) {
      canvas.drawCircle(p.translate(w * dx, h * dy), w * 0.17,
          Paint()..color = const Color(0xFFDFA22C));
    }
  }

  @override
  bool shouldRepaint(_FinniPainter old) =>
      old.grow != grow ||
      old.hop != hop ||
      old.species != species ||
      old.palette.body != palette.body ||
      old.stage != stage ||
      old.meters != meters ||
      !setEquals(old.accessories, accessories);
}
