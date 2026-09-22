import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../domain/models/catalog_item.dart';
import '../domain/models/goal.dart';
import '../domain/models/pet.dart';
import '../domain/models/profile.dart';
import 'feel.dart';
import 'finni_art.dart';
import 'theme.dart';

/// Мир Финни: комната в разрезе дерева.
///
/// 🔴 Главная мысль из анализа игровых референсов команды: «ребёнок должен
/// копить не ради денег, а ради изменения своего мира». Поэтому здесь три
/// слоя, и каждый отвечает на решение ребёнка:
///
/// 1. **Вещи, которые остаются** (`Game.keepsakes`): купленный мячик лежит
///    на полу, книжки стоят на полке, наклейки — на стене. Покупка появляется
///    в пространстве, а не исчезает в списке (Animal Crossing).
/// 2. **Мечта** — выбранная цель стоит в комнате чертежом: пунктирный контур,
///    который закрашивается снизу вверх по мере накопления. Желанное видно
///    заранее (SimCity), и прогресс — это не полоска, а сама вещь.
/// 3. **Стадия** — обстановка, которую Финни завёл сам: у Копилкина коврик и
///    лампа, у Хранителя — доска с планом на стене. Рост показан умениями
///    и самостоятельностью, а не возрастом.
///
/// Ничего здесь не двигается само: сцена статична, пока ребёнок ничего не
/// сделал (§6 направления, §3.6.7).
class RoomScene {
  const RoomScene({
    required this.stage,
    required this.keepsakes,
    this.goal,
    this.saved = 0,
  });

  final PetStage stage;
  final List<(CatalogItem item, int count)> keepsakes;
  final Goal? goal;
  final int saved;

  /// Доля накопленного — от 0 до 1.
  double get ratio => goal == null || goal!.price <= 0
      ? 0
      : (saved / goal!.price).clamp(0.0, 1.0);

  bool get reached => goal != null && saved >= goal!.price;

  int countOf(String icon) {
    int n = 0;
    for (final (CatalogItem i, int c) in keepsakes) {
      if (i.icon == icon) n += c;
    }
    return n;
  }

  /// Вещи без своего места в комнате (новые позиции каталога).
  /// §2.5.14: новая позиция не должна требовать правки кода — она просто
  /// появится коробкой на полке.
  int get otherCount {
    int n = 0;
    for (final (CatalogItem i, int c) in keepsakes) {
      if (!_placed.contains(i.icon)) n += c;
    }
    return n;
  }

  static const Set<String> _placed = <String>{'star', 'ball', 'book', 'hat'};

  /// Описание для TalkBack — что стоит в комнате.
  String describe() {
    final List<String> things = <String>[
      for (final (CatalogItem i, int c) in keepsakes)
        c > 1 ? '${i.title} ×$c' : i.title,
    ];
    return things.isEmpty
        ? 'Комната Финни. Пока здесь пусто — вещи, которые ты купишь, '
            'появятся тут.'
        : 'Комната Финни. Здесь: ${things.join(', ')}.';
  }

  @override
  bool operator ==(Object other) =>
      other is RoomScene &&
      other.stage == stage &&
      other.goal?.id == goal?.id &&
      other.goal?.price == goal?.price &&
      other.saved == saved &&
      _sameKeepsakes(other.keepsakes, keepsakes);

  @override
  int get hashCode => Object.hash(stage, goal?.id, saved, keepsakes.length);

  static bool _sameKeepsakes(
      List<(CatalogItem, int)> a, List<(CatalogItem, int)> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].$1.id != b[i].$1.id || a[i].$2 != b[i].$2) return false;
    }
    return true;
  }
}

/// Геометрия комнаты в долях сцены — общая для художника и для виджета,
/// который кладёт поверх Финни и подписи.
abstract final class RoomLayout {
  /// Отношение высоты сцены к ширине.
  static const double aspect = 0.74;

  /// Пол комнаты (доля высоты).
  static const double floorY = 0.84;

  /// Где стоит Финни: центр по горизонтали и размер (доли ширины).
  static const double finniX = 0.36;
  static const double finniSize = 0.44;

  /// Где стоит мечта.
  static const Rect goalBox = Rect.fromLTRB(0.62, 0.50, 0.88, 0.84);
}

class RoomPainter extends CustomPainter {
  RoomPainter(this.scene);

  final RoomScene scene;

  @override
  void paint(Canvas canvas, Size size) => _Room(canvas, size, scene).draw();

  @override
  bool shouldRepaint(RoomPainter old) => old.scene != scene;
}

class _Room {
  _Room(this.c, this.size, this.scene, {double? lineScale})
      : w = size.width,
        h = size.height,
        line = Paint()
          ..color = AppColors.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = (lineScale ?? size.width) * 0.007
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round;

  final Canvas c;
  final Size size;
  final RoomScene scene;
  final double w;
  final double h;
  final Paint line;

  Offset p(double x, double y) => Offset(x * w, y * h);
  Rect r(double l, double t, double rr, double b) =>
      Rect.fromLTRB(l * w, t * h, rr * w, b * h);

  void fill(Path path, Color color, {bool stroke = true}) {
    c.drawPath(path, Paint()..color = color);
    if (stroke) c.drawPath(path, line);
  }

  late final RRect room = RRect.fromRectAndCorners(
    r(0.08, 0.20, 0.92, 0.95),
    topLeft: Radius.circular(w * 0.2),
    topRight: Radius.circular(w * 0.2),
    bottomLeft: Radius.circular(w * 0.04),
    bottomRight: Radius.circular(w * 0.04),
  );

  void draw() {
    // Крона выходит за верх ствола — но не за край сцены.
    c.clipRect(Offset.zero & size);
    _sky();
    _tree();
    c.save();
    c.clipRRect(room);
    _interior();
    _stageDecor();
    _keepsakes();
    _goal();
    c.restore();
    // Край дупла поверх всего, что внутри: так вещи не «вылезают» из ствола.
    c.drawRRect(
        room,
        Paint()
          ..color = SceneColors.barkDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.022);
    c.drawRRect(room.inflate(w * 0.011), line);
  }

  // ───────────────────────────── снаружи ─────────────────────────────

  void _sky() {
    final Rect all = Offset.zero & size;
    c.drawRect(
      all,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[SceneColors.skyTop, SceneColors.skyLow],
        ).createShader(all),
    );
    for (final (double x, double y, double k) in <(double, double, double)>[
      (0.10, 0.10, 1.0),
      (0.90, 0.16, 0.8),
    ]) {
      final Paint cloud = Paint()..color = SceneColors.cloud;
      c.drawCircle(p(x, y), w * 0.045 * k, cloud);
      c.drawCircle(p(x + 0.05 * k, y - 0.03), w * 0.055 * k, cloud);
      c.drawCircle(p(x + 0.1 * k, y), w * 0.04 * k, cloud);
    }
  }

  void _tree() {
    // Крона — пучки листвы над стволом.
    Path crown = Path();
    for (final (double x, double y, double rr) in <(double, double, double)>[
      (0.18, 0.08, 0.13), (0.34, 0.02, 0.15), (0.52, 0.00, 0.16),
      (0.70, 0.03, 0.15), (0.85, 0.09, 0.12), (0.06, 0.16, 0.08),
      (0.95, 0.18, 0.08),
    ]) {
      crown = Path.combine(PathOperation.union, crown,
          Path()..addOval(Rect.fromCircle(center: p(x, y), radius: w * rr)));
    }
    fill(crown, SceneColors.leaf);
    // Ствол.
    final RRect trunk = RRect.fromRectAndCorners(
      r(0.02, 0.12, 0.98, 1.2),
      topLeft: Radius.circular(w * 0.28),
      topRight: Radius.circular(w * 0.28),
    );
    c.drawRRect(trunk, Paint()..color = SceneColors.bark);
    c.drawRRect(trunk, line);
    // Кора — несколько тёмных штрихов по краям ствола.
    final Paint grain = Paint()
      ..color = SceneColors.barkDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.008
      ..strokeCap = StrokeCap.round;
    for (final (double x, double y, double len) in <(double, double, double)>[
      (0.045, 0.40, 0.14), (0.05, 0.70, 0.10), (0.955, 0.36, 0.12),
      (0.95, 0.66, 0.16),
    ]) {
      c.drawLine(p(x, y), p(x, y + len), grain);
    }
    // Листья, свисающие на ствол спереди.
    Path front = Path();
    for (final (double x, double y, double rr) in <(double, double, double)>[
      (0.08, 0.17, 0.07), (0.16, 0.13, 0.06), (0.88, 0.14, 0.065),
    ]) {
      front = Path.combine(PathOperation.union, front,
          Path()..addOval(Rect.fromCircle(center: p(x, y), radius: w * rr)));
    }
    fill(front, SceneColors.leafDark);
  }

  // ───────────────────────────── внутри ─────────────────────────────

  void _interior() {
    c.drawRRect(room, Paint()..color = SceneColors.wall);
    final Paint plank = Paint()
      ..color = SceneColors.wallLine
      ..strokeWidth = w * 0.006;
    for (double x = 0.18; x < 0.92; x += 0.12) {
      c.drawLine(p(x, 0.18), p(x, RoomLayout.floorY), plank);
    }
    // Пол.
    final Rect floor = r(0.0, RoomLayout.floorY, 1.0, 1.0);
    c.drawRect(floor, Paint()..color = SceneColors.floor);
    c.drawLine(p(0, RoomLayout.floorY), p(1, RoomLayout.floorY), line);
    final Paint boards = Paint()
      ..color = SceneColors.floorLine
      ..strokeWidth = w * 0.005;
    c.drawLine(p(0, 0.895), p(1, 0.895), boards);

    // Круглое окно в небо.
    final Offset win = p(0.22, 0.40);
    final double wr = w * 0.07;
    c.drawCircle(win, wr, Paint()..color = SceneColors.skyTop);
    c.drawCircle(win.translate(wr * 0.35, wr * 0.35), wr * 0.45,
        Paint()..color = SceneColors.leaf);
    final Paint frame = Paint()
      ..color = SceneColors.barkDark
      ..strokeWidth = w * 0.01;
    c.drawLine(win.translate(-wr, 0), win.translate(wr, 0), frame);
    c.drawLine(win.translate(0, -wr), win.translate(0, wr), frame);
    c.drawCircle(
        win,
        wr,
        Paint()
          ..color = SceneColors.barkDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.016);
    c.drawCircle(win, wr + w * 0.008, line);

    // Полка на правой стене.
    final RRect shelf = RRect.fromRectAndRadius(
        r(0.60, 0.39, 0.89, 0.415), Radius.circular(w * 0.006));
    c.drawRRect(shelf, Paint()..color = SceneColors.floor);
    c.drawRRect(shelf, line);
  }

  void _stageDecor() {
    if (scene.stage == PetStage.novice) return;
    // Копилкин: коврик под Финни и лампа — «обжился».
    final Rect rug = Rect.fromCenter(
        center: p(RoomLayout.finniX + 0.02, RoomLayout.floorY + 0.03),
        width: w * 0.40,
        height: h * 0.07);
    c.drawOval(rug, Paint()..color = SceneColors.rug);
    c.drawOval(
        rug.deflate(w * 0.018),
        Paint()
          ..color = const Color(0xFF7D70D6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.008);
    c.drawOval(rug, line);

    if (scene.stage == PetStage.saver) {
      final Offset hook = p(0.53, 0.20);
      c.drawLine(hook, hook.translate(0, h * 0.09), line);
      final Path shade = Path()
        ..moveTo(hook.dx - w * 0.04, hook.dy + h * 0.15)
        ..lineTo(hook.dx - w * 0.02, hook.dy + h * 0.09)
        ..lineTo(hook.dx + w * 0.02, hook.dy + h * 0.09)
        ..lineTo(hook.dx + w * 0.04, hook.dy + h * 0.15)
        ..close();
      fill(shade, AppColors.coin);
    }

    if (scene.stage != PetStage.planner) return;
    // Хранитель: доска с планом — три листка цветов трёх конвертов.
    // Финни теперь планирует сам, и это видно на стене.
    final RRect board = RRect.fromRectAndRadius(
        r(0.43, 0.23, 0.59, 0.43), Radius.circular(w * 0.01));
    c.drawRRect(board, Paint()..color = const Color(0xFFB88452));
    c.drawRRect(board, line);
    final List<Color> notes = <Color>[
      AppColors.needsBg,
      AppColors.wantsBg,
      AppColors.savingsBg,
    ];
    for (int i = 0; i < 3; i++) {
      final Rect n = r(0.445 + i * 0.047, 0.265, 0.485 + i * 0.047, 0.345);
      c.drawRect(n, Paint()..color = notes[i]);
      c.drawRect(n, line);
      c.drawCircle(n.topCenter.translate(0, h * 0.008), w * 0.006,
          Paint()..color = AppColors.wants);
    }
    c.drawLine(p(0.45, 0.385), p(0.57, 0.385), line);
  }

  // ───────────────────────────── вещи ─────────────────────────────

  void _keepsakes() {
    // Наклейки — звёздочки вокруг окна. До пяти: дальше стена не резиновая.
    final int stars = math.min(scene.countOf('star'), 5);
    const List<(double, double)> starSpots = <(double, double)>[
      (0.34, 0.34), (0.31, 0.50), (0.17, 0.29), (0.40, 0.44), (0.13, 0.52),
    ];
    for (int i = 0; i < stars; i++) {
      _star(p(starSpots[i].$1, starSpots[i].$2), w * 0.025);
    }

    // Книжки — корешками на полке.
    final int books = math.min(scene.countOf('book'), 4);
    const List<Color> spines = <Color>[
      AppColors.savings,
      AppColors.needs,
      AppColors.wants,
      Color(0xFF3A6FB0),
    ];
    for (int i = 0; i < books; i++) {
      final double x = 0.62 + i * 0.035;
      final Rect b = r(x, 0.28 + (i.isOdd ? 0.02 : 0), x + 0.03, 0.39);
      c.drawRect(b, Paint()..color = spines[i]);
      c.drawRect(b, line);
    }

    // Прочие вещи — коробочками на полке правее книг.
    final int others = math.min(scene.otherCount, 3);
    for (int i = 0; i < others; i++) {
      final double x = 0.79 + i * 0.03 - (others - 1) * 0.015;
      final Rect b = r(x - 0.025, 0.325, x + 0.025, 0.39);
      c.drawRect(b, Paint()..color = AppColors.coin);
      c.drawRect(b, line);
      c.drawLine(b.topCenter, b.bottomCenter, line);
    }

    // Мячики — на полу слева от Финни.
    final int balls = math.min(scene.countOf('ball'), 3);
    for (int i = 0; i < balls; i++) {
      final Offset ctr = p(0.14 + i * 0.07, RoomLayout.floorY - 0.035);
      final double br = w * 0.032;
      c.drawCircle(ctr, br, Paint()..color = AppColors.wants);
      c.save();
      c.clipPath(Path()..addOval(Rect.fromCircle(center: ctr, radius: br)));
      c.drawRect(
          Rect.fromCenter(
              center: ctr, width: br * 2.2, height: br * 0.55),
          Paint()..color = Colors.white);
      c.restore();
      c.drawCircle(ctr, br, line);
    }

    // Вторая и следующие шапочки — на крючке у окна: первую носит Финни.
    if (scene.countOf('hat') > 1) {
      final Offset peg = p(0.30, 0.62);
      c.drawCircle(peg, w * 0.008, Paint()..color = SceneColors.barkDark);
      final Path hat = Path()
        ..moveTo(peg.dx - w * 0.04, peg.dy + h * 0.07)
        ..cubicTo(peg.dx - w * 0.04, peg.dy - h * 0.01, peg.dx + w * 0.04,
            peg.dy - h * 0.01, peg.dx + w * 0.04, peg.dy + h * 0.07)
        ..close();
      fill(hat, const Color(0xFFD8335F));
    }
  }

  void _star(Offset ctr, double rr) {
    final Path star = Path();
    for (int i = 0; i < 10; i++) {
      final double a = -math.pi / 2 + i * math.pi / 5;
      final double k = i.isEven ? rr : rr * 0.45;
      final Offset pt = ctr + Offset(math.cos(a) * k, math.sin(a) * k);
      if (i == 0) {
        star.moveTo(pt.dx, pt.dy);
      } else {
        star.lineTo(pt.dx, pt.dy);
      }
    }
    star.close();
    fill(star, AppColors.coin);
  }

  // ───────────────────────────── мечта ─────────────────────────────

  void _goal([Rect? at]) {
    final Rect box = at ??
        Rect.fromLTRB(
          RoomLayout.goalBox.left * w,
          RoomLayout.goalBox.top * h,
          RoomLayout.goalBox.right * w,
          RoomLayout.goalBox.bottom * h,
        );
    final Path shape = _goalShape(scene.goal?.icon, box);

    if (scene.goal == null) {
      // Цели нет — пустое место под мечту: пунктир и вопрос.
      _dashed(shape, SceneColors.blueprint);
      return;
    }

    // Чертёж: светлая подложка и пунктир…
    c.drawPath(shape, Paint()..color = Colors.white.withValues(alpha: 0.55));
    // …а снизу вверх — цвет, ровно на долю накопленного.
    final double top = box.bottom - box.height * scene.ratio;
    c.save();
    c.clipRect(Rect.fromLTRB(box.left - w, top, box.right + w, box.bottom + h));
    _goalColors(scene.goal!.icon, box);
    c.restore();
    if (scene.reached) {
      c.drawPath(shape, line);
    } else {
      _dashed(shape, SceneColors.blueprint);
      // Линия уровня — где сейчас «вода» накоплений.
      if (scene.ratio > 0) {
        c.drawLine(Offset(box.left, top), Offset(box.right, top),
            Paint()
              ..color = SceneColors.blueprint
              ..strokeWidth = w * 0.006);
      }
    }
  }

  /// Контур мечты — по ключу иконки цели.
  Path _goalShape(String? key, Rect b) {
    double x(double k) => b.left + b.width * k;
    double y(double k) => b.top + b.height * k;
    switch (key) {
      case 'house':
        return Path()
          ..moveTo(x(0.08), y(0.45))
          ..lineTo(x(0.5), y(0.08))
          ..lineTo(x(0.92), y(0.45))
          ..lineTo(x(0.85), y(0.45))
          ..lineTo(x(0.85), y(1.0))
          ..lineTo(x(0.15), y(1.0))
          ..lineTo(x(0.15), y(0.45))
          ..close();
      case 'scooter':
        return Path()
          ..addRRect(RRect.fromRectAndRadius(
              Rect.fromLTRB(x(0.08), y(0.78), x(0.92), y(0.86)),
              Radius.circular(b.width * 0.04)))
          ..addRect(Rect.fromLTRB(x(0.74), y(0.15), x(0.82), y(0.80)))
          ..addRRect(RRect.fromRectAndRadius(
              Rect.fromLTRB(x(0.60), y(0.10), x(0.98), y(0.18)),
              Radius.circular(b.width * 0.04)))
          ..addOval(Rect.fromCircle(
              center: Offset(x(0.18), y(0.90)), radius: b.width * 0.1))
          ..addOval(Rect.fromCircle(
              center: Offset(x(0.82), y(0.90)), radius: b.width * 0.1));
      case 'zoo':
        // Впечатление — большой билет, прислонённый к стене: с надрезами
        // по бокам, чтобы не читался ящиком.
        return Path.combine(
          PathOperation.difference,
          Path()
            ..addRRect(RRect.fromRectAndRadius(
                Rect.fromLTRB(x(0.06), y(0.36), x(0.94), y(1.0)),
                Radius.circular(b.width * 0.06))),
          Path()
            ..addOval(Rect.fromCircle(
                center: Offset(x(0.06), y(0.68)), radius: b.width * 0.08))
            ..addOval(Rect.fromCircle(
                center: Offset(x(0.94), y(0.68)), radius: b.width * 0.08)),
        );
      default:
        // Своя цель — подарок с бантом.
        return Path()
          ..addRect(Rect.fromLTRB(x(0.12), y(0.40), x(0.88), y(1.0)))
          ..addRect(Rect.fromLTRB(x(0.06), y(0.28), x(0.94), y(0.42)));
    }
  }

  /// Раскраска мечты: то, что станет видно по мере накопления.
  void _goalColors(String key, Rect b) {
    double x(double k) => b.left + b.width * k;
    double y(double k) => b.top + b.height * k;
    final Path shape = _goalShape(key, b);
    switch (key) {
      case 'house':
        c.drawPath(shape, Paint()..color = const Color(0xFFF2C77B));
        final Path roof = Path()
          ..moveTo(x(0.02), y(0.48))
          ..lineTo(x(0.5), y(0.06))
          ..lineTo(x(0.98), y(0.48))
          ..close();
        c.drawPath(roof, Paint()..color = AppColors.wants);
        c.drawPath(roof, line);
        final RRect door = RRect.fromRectAndCorners(
            Rect.fromLTRB(x(0.38), y(0.66), x(0.62), y(1.0)),
            topLeft: Radius.circular(b.width * 0.12),
            topRight: Radius.circular(b.width * 0.12));
        c.drawRRect(door, Paint()..color = SceneColors.barkDark);
        c.drawRRect(door, line);
        c.drawCircle(Offset(x(0.5), y(0.30)), b.width * 0.07,
            Paint()..color = SceneColors.skyTop);
        c.drawCircle(Offset(x(0.5), y(0.30)), b.width * 0.07, line);
        c.drawPath(shape, line);
      case 'scooter':
        c.drawPath(shape, Paint()..color = AppColors.savings);
        for (final double k in <double>[0.18, 0.82]) {
          c.drawCircle(Offset(x(k), y(0.90)), b.width * 0.1,
              Paint()..color = AppColors.ink);
          c.drawCircle(Offset(x(k), y(0.90)), b.width * 0.04,
              Paint()..color = Colors.white);
        }
        c.drawPath(shape, line);
      case 'zoo':
        c.drawPath(shape, Paint()..color = const Color(0xFFFFE3A3));
        _dashed(Path()
          ..moveTo(x(0.30), y(0.40))
          ..lineTo(x(0.30), y(0.96)), AppColors.ink);
        _paw(Offset(x(0.64), y(0.70)), b.width * 0.15);
        c.drawPath(shape, line);
      default:
        c.drawPath(shape, Paint()..color = AppColors.needs);
        c.drawRect(Rect.fromLTRB(x(0.44), y(0.28), x(0.56), y(1.0)),
            Paint()..color = AppColors.coin);
        c.drawPath(shape, line);
    }
  }

  void _paw(Offset ctr, double rr) {
    final Paint ink = Paint()..color = AppColors.ink;
    c.drawOval(
        Rect.fromCenter(center: ctr.translate(0, rr * 0.35), width: rr * 1.2,
            height: rr),
        ink);
    for (final (double dx, double dy) in <(double, double)>[
      (-0.55, -0.35), (-0.2, -0.7), (0.2, -0.7), (0.55, -0.35),
    ]) {
      c.drawCircle(ctr.translate(dx * rr, dy * rr), rr * 0.2, ink);
    }
  }

  /// Пунктир по контуру — «чертёж» вещи, которой ещё нет.
  void _dashed(Path path, Color color) {
    final Paint dash = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.008
      ..strokeCap = StrokeCap.round;
    final double on = w * 0.022;
    final double off = w * 0.016;
    for (final PathMetric m in path.computeMetrics()) {
      double d = 0;
      while (d < m.length) {
        c.drawPath(m.extractPath(d, math.min(d + on, m.length)), dash);
        d += on + off;
      }
    }
  }
}

/// Сцена целиком: комната, Финни в ней и описание для TalkBack.
///
/// Касание Финни — подскок: маленький ответ на действие ребёнка, ничего не
/// меняющий в игре. Так сцена отзывается, но не «живёт сама».
class RoomView extends StatefulWidget {
  const RoomView({
    super.key,
    required this.scene,
    required this.species,
    required this.palette,
    required this.meters,
    this.accessories = const <String>{},
  });

  final RoomScene scene;
  final PetSpecies species;
  final PetPalette palette;
  final PetMeters meters;
  final Set<String> accessories;

  @override
  State<RoomView> createState() => _RoomViewState();
}

class _RoomViewState extends State<RoomView>
    with SingleTickerProviderStateMixin {
  /// 🔴 Создаются в initState, а не лениво: поле, до которого впервые
  /// дошли из dispose, создаёт тикер на уже отсоединённом элементе.
  late final AnimationController _hop;
  late final CurvedAnimation _curve;

  @override
  void initState() {
    super.initState();
    _hop = AnimationController(vsync: this, duration: Motion.nod, value: 1);
    _curve = CurvedAnimation(parent: _hop, curve: Motion.nodCurve);
  }

  @override
  void dispose() {
    _curve.dispose();
    _hop.dispose();
    super.dispose();
  }

  void _poke() {
    _hop
      ..duration = context.motion(Motion.nod)
      ..forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final double w = box.maxWidth;
        final double h = w * RoomLayout.aspect;
        final double fs = w * RoomLayout.finniSize;
        return SizedBox(
          width: w,
          height: h,
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: Semantics(
                  label: widget.scene.describe(),
                  child: RepaintBoundary(
                    child: CustomPaint(painter: RoomPainter(widget.scene)),
                  ),
                ),
              ),
              Positioned(
                left: w * RoomLayout.finniX - fs / 2,
                top: h * RoomLayout.floorY - fs * 0.92,
                child: GestureDetector(
                  onTap: _poke,
                  child: FinniView(
                    species: widget.species,
                    palette: widget.palette,
                    stage: widget.scene.stage,
                    meters: widget.meters,
                    accessories: widget.accessories,
                    size: fs,
                    hop: _curve,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Мечта отдельно от комнаты — крупно, на кусочке стены и пола. Тот же
/// рисунок, что стоит в комнате на главном: одна картинка мечты на всё
/// приложение, а не «иконка цели» в одном месте и чертёж в другом.
class DreamArt extends StatelessWidget {
  const DreamArt({super.key, required this.goal, required this.saved, this.height = 150});

  final Goal goal;
  final int saved;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _DreamPainter(goal, saved)),
      ),
    );
  }
}

class _DreamPainter extends CustomPainter {
  _DreamPainter(this.goal, this.saved);

  final Goal goal;
  final int saved;

  @override
  void paint(Canvas canvas, Size size) {
    final RRect frame = RRect.fromRectAndRadius(
        Offset.zero & size, const Radius.circular(Radii.chip));
    canvas.save();
    canvas.clipRRect(frame);
    canvas.drawRect(Offset.zero & size, Paint()..color = SceneColors.wall);
    final Paint plank = Paint()
      ..color = SceneColors.wallLine
      ..strokeWidth = 2;
    for (double x = size.width * 0.08; x < size.width; x += size.width * 0.12) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), plank);
    }
    final double floor = size.height * 0.86;
    canvas.drawRect(Rect.fromLTRB(0, floor, size.width, size.height),
        Paint()..color = SceneColors.floor);
    final double bh = size.height * 0.76;
    final double bw = bh * 0.9;
    final Rect box = Rect.fromLTWH(
        (size.width - bw) / 2, floor - bh, bw, bh);
    _Room(
      canvas,
      size,
      RoomScene(
        stage: PetStage.novice,
        keepsakes: const <(CatalogItem, int)>[],
        goal: goal,
        saved: saved,
      ),
      lineScale: bw / 0.26,
    )._goal(box);
    canvas.drawLine(Offset(0, floor), Offset(size.width, floor), Paint()
      ..color = AppColors.ink
      ..strokeWidth = 2);
    canvas.restore();
    canvas.drawRRect(
        frame,
        Paint()
          ..color = AppColors.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_DreamPainter old) =>
      old.goal.id != goal.id || old.saved != saved || old.goal.price != goal.price;
}
