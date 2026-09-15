import 'dart:math' as math;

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
  });

  final PetSpecies species;
  final PetPalette palette;
  final PetStage stage;
  final PetMeters meters;
  final Set<String> accessories;
  final double size;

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
          ),
        ),
      ),
    );
  }
}

class _FinniPainter extends CustomPainter {
  _FinniPainter({
    required this.species,
    required this.palette,
    required this.stage,
    required this.meters,
    required this.accessories,
  });

  final PetSpecies species;
  final FinniPalette palette;
  final PetStage stage;
  final PetMeters meters;
  final Set<String> accessories;

  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.shortestSide;
    final Offset c = Offset(size.width / 2, size.height / 2);

    // Стадия развития видна и по росту, и по деталям — размер не единственный
    // признак, иначе на скриншоте разницы не будет.
    final double grow = switch (stage) {
      PetStage.novice => 0.86,
      PetStage.saver => 0.94,
      PetStage.planner => 1.0,
    };

    final Paint body = Paint()..color = palette.body;
    final Paint shade = Paint()..color = palette.shade;
    final Paint belly = Paint()..color = palette.belly;
    final Paint ink = Paint()..color = const Color(0xFF2B2B33);

    final double headR = s * 0.26 * grow;
    final Offset head = c.translate(0, -s * 0.10 * grow);
    final double bodyR = s * 0.23 * grow;
    final Offset torso = c.translate(0, s * 0.19 * grow);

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

    // Лапы
    for (final double dx in <double>[-0.55, 0.55]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: torso.translate(bodyR * dx, bodyR * 0.85),
          width: bodyR * 0.62,
          height: bodyR * 0.40,
        ),
        shade,
      );
    }

    _ears(canvas, head, headR, body, shade);

    // Голова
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

    _face(canvas, head, headR, ink);
    _muzzle(canvas, head, headR, ink, belly);

    if (accessories.contains('hat')) _hat(canvas, head, headR);
    if (stage == PetStage.planner) _piggyBank(canvas, torso, bodyR, shade);
  }

  void _tail(Canvas canvas, Offset torso, double r, Paint shade, Paint body) {
    final Path tail = Path();
    switch (species) {
      case PetSpecies.cat:
        tail
          ..moveTo(torso.dx + r * 0.85, torso.dy + r * 0.2)
          ..cubicTo(
            torso.dx + r * 1.9, torso.dy + r * 0.1,
            torso.dx + r * 1.7, torso.dy - r * 1.2,
            torso.dx + r * 0.95, torso.dy - r * 0.95,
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
      case PetSpecies.cat:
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

  void _face(Canvas canvas, Offset head, double r, Paint ink) {
    final bool sleepy = meters.fullness <= 3 || meters.mood <= 3;
    final double eyeDx = r * (species == PetSpecies.owl ? 0.40 : 0.33);
    final double eyeDy = -r * 0.06;
    final double eyeR = r * (species == PetSpecies.owl ? 0.20 : 0.13);

    for (final double sgn in <double>[-1, 1]) {
      final Offset e = head.translate(sgn * eyeDx, eyeDy);
      if (species == PetSpecies.owl) {
        canvas.drawCircle(e, eyeR * 1.5, Paint()..color = palette.belly);
      }
      if (sleepy) {
        // Прикрытые глаза — «задумался», а не «страдает». §3.5 запрещает
        // запугивать; ни в одном состоянии Финни не плачет.
        canvas.drawArc(
          Rect.fromCircle(center: e, radius: eyeR),
          math.pi,
          math.pi,
          false,
          Paint()
            ..color = ink.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * 0.075
            ..strokeCap = StrokeCap.round,
        );
      } else {
        canvas.drawCircle(e, eyeR, ink);
        canvas.drawCircle(
          e.translate(eyeR * 0.32, -eyeR * 0.32),
          eyeR * 0.34,
          Paint()..color = Colors.white,
        );
      }
    }
  }

  void _muzzle(Canvas canvas, Offset head, double r, Paint ink, Paint belly) {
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

    final bool happy = meters.mood >= 7;
    final double mouthW = r * 0.30;
    final double curve = happy ? r * 0.20 : r * 0.06;
    final Path mouth = Path()
      ..moveTo(m.dx - mouthW, m.dy + r * 0.10)
      ..quadraticBezierTo(m.dx, m.dy + r * 0.10 + curve, m.dx + mouthW,
          m.dy + r * 0.10);
    canvas.drawPath(mouth, line);

    if (species == PetSpecies.cat) {
      for (final double sgn in <double>[-1, 1]) {
        for (final double dy in <double>[-0.06, 0.06]) {
          canvas.drawLine(
            m.translate(sgn * r * 0.22, r * dy),
            m.translate(sgn * r * 0.78, r * (dy * 2.2 - 0.04)),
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

  /// У третьей стадии появляется своя копилка — признак, который видно
  /// на статичном скриншоте, а не только по размеру.
  void _piggyBank(Canvas canvas, Offset torso, double r, Paint shade) {
    final Offset p = torso.translate(-r * 1.15, r * 0.55);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: p, width: r * 0.72, height: r * 0.58),
        Radius.circular(r * 0.16),
      ),
      Paint()..color = const Color(0xFFE9B949),
    );
    canvas.drawLine(
      p.translate(-r * 0.16, -r * 0.20),
      p.translate(r * 0.16, -r * 0.20),
      Paint()
        ..color = const Color(0xFF8A6A12)
        ..strokeWidth = r * 0.07
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_FinniPainter old) =>
      old.species != species ||
      old.palette.body != palette.body ||
      old.stage != stage ||
      old.meters != meters ||
      old.accessories.length != accessories.length;
}
