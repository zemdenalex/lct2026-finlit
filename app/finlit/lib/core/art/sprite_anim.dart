import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../feel.dart';
import 'asset_registry.dart';
import 'sprite_sheet.dart';

/// Целый масштаб пиксель-арта, который влезает в [box] по высоте.
///
/// 🔴 Только целые шаги (1× / 2× / 3×) и `FilterQuality.none` — иначе
/// пиксели плывут (`assets/README.md`, `docs/game/ui-sound-style.md`).
int pixelScaleFor(double frameHeight, double box) {
  if (frameHeight <= 0 || !box.isFinite) return 1;
  final int k = (box / frameHeight).floor();
  return k < 1 ? 1 : k;
}

/// Проигрывает тег спрайт-листа из реестра.
///
/// Анимации выключены (настройки или система) — стоит первый кадр тега:
/// ничего важного движение не несёт (ТЗ 3.6.7).
class SpriteAnim extends StatefulWidget {
  const SpriteAnim({
    super.key,
    required this.sprite,
    this.tag,
    this.scale,
    this.height,
    this.play = true,
    this.semanticLabel,
  });

  final SpriteRef sprite;

  /// Тег анимации (`idle-1`, `walk`, `sleep`, `wake`). null — все кадры.
  final String? tag;

  /// Целый масштаб. Не задан — наибольший, при котором кадр не выше [height];
  /// нет и [height] — 1×.
  final int? scale;
  final double? height;

  final bool play;
  final String? semanticLabel;

  @override
  State<SpriteAnim> createState() => _SpriteAnimState();
}

class _SpriteAnimState extends State<SpriteAnim>
    with SingleTickerProviderStateMixin {
  static final Map<String, Future<SpriteSheet>> _sheets =
      <String, Future<SpriteSheet>>{};

  SpriteSheet? _sheet;
  ui.Image? _image;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  late final Ticker _ticker = createTicker(_onTick);

  List<int> _seq = const <int>[0];
  int _step = 0;
  Duration _stepStartedAt = Duration.zero;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SpriteAnim old) {
    super.didUpdateWidget(old);
    if (old.sprite != widget.sprite) {
      _load();
    } else if (old.tag != widget.tag) {
      _restart();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTicker();
  }

  Future<void> _load() async {
    final SpriteRef ref = widget.sprite;
    final SpriteSheet sheet = await (_sheets[ref.data] ??=
        rootBundle.loadString(ref.data).then(SpriteSheet.parse));
    if (!mounted || widget.sprite != ref) return;
    _sheet = sheet;
    _resolveImage(ref.sheet);
    _restart();
  }

  void _resolveImage(String path) {
    _stopImage();
    final ImageStream stream =
        AssetImage(path).resolve(createLocalImageConfiguration(context));
    final ImageStreamListener l = ImageStreamListener((ImageInfo info, _) {
      if (!mounted) return;
      setState(() => _image = info.image);
    });
    stream.addListener(l);
    _stream = stream;
    _listener = l;
  }

  void _stopImage() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    _stream = null;
    _listener = null;
  }

  void _restart() {
    final SpriteSheet? sheet = _sheet;
    if (sheet == null) return;
    setState(() {
      _seq = sheet.sequence(widget.tag);
      _step = 0;
      _stepStartedAt = Duration.zero;
    });
    if (_ticker.isActive) _ticker.stop();
    _syncTicker();
  }

  bool get _animate =>
      widget.play && _sheet != null && _seq.length > 1 && context.motionOn;

  void _syncTicker() {
    if (_animate && !_ticker.isActive) {
      _stepStartedAt = Duration.zero;
      _ticker.start();
    } else if (!_animate && _ticker.isActive) {
      _ticker.stop();
      setState(() => _step = 0);
    }
  }

  void _onTick(Duration elapsed) {
    final SpriteSheet sheet = _sheet!;
    int step = _step;
    Duration started = _stepStartedAt;
    while (elapsed - started >= sheet.frames[_seq[step]].duration) {
      started += sheet.frames[_seq[step]].duration;
      step = (step + 1) % _seq.length;
    }
    if (step != _step) {
      setState(() {
        _step = step;
        _stepStartedAt = started;
      });
    } else {
      _stepStartedAt = started;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _stopImage();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final SpriteSheet? sheet = _sheet;
    final ui.Image? image = _image;
    if (sheet == null || image == null) {
      return SizedBox(height: widget.height);
    }
    final Rect src = sheet.frames[_seq[_step]].rect;
    final int k = widget.scale ??
        (widget.height == null ? 1 : pixelScaleFor(src.height, widget.height!));
    final Widget paint = CustomPaint(
      size: Size(src.width * k, src.height * k),
      painter: _FramePainter(image, src),
    );
    return Semantics(
      label: widget.semanticLabel,
      image: widget.semanticLabel != null,
      excludeSemantics: true,
      child: paint,
    );
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.image, this.src);

  final ui.Image image;
  final Rect src;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      image,
      src,
      Offset.zero & size,
      Paint()
        ..filterQuality = FilterQuality.none
        ..isAntiAlias = false,
    );
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.image != image || old.src != src;
}

/// Статичная пиксельная картинка (здание, фон комнаты) в целом масштабе.
class PixelImage extends StatelessWidget {
  const PixelImage(this.path,
      {super.key, this.scale = 1, this.semanticLabel, this.fallback});

  final String? path;
  final int scale;
  final String? semanticLabel;

  /// Что показать, если арта нет в реестре или файл не открылся.
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final String? p = path;
    final Widget stub = fallback ?? const SizedBox.shrink();
    if (p == null) return stub;
    return Image.asset(
      p,
      scale: 1 / scale,
      filterQuality: FilterQuality.none,
      isAntiAlias: false,
      semanticLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
      errorBuilder: (_, __, ___) => stub,
    );
  }
}
