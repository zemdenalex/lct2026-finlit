import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../domain/models/profile.dart';

/// Фоновая мелодия — авторская музыка Насти (финал, 15.10): короткий
/// отрывок по кругу. Файлы — `assets/audio/`, нарезка и громкость —
/// `docs/final/music` команды (ffmpeg, Ogg Vorbis: Opus в Ogg Android
/// читает только с 10-й версии, а у нас 8.0+).
abstract class MusicSink {
  Future<void> play(String asset);
  Future<void> stop();
  Future<void> dispose();
}

/// Настоящий плеер. В тестах не создаётся: [BackgroundMusic] без него
/// молчит, и виджет-тесты не упираются в канал платформы.
class AudioplayersSink implements MusicSink {
  final AudioPlayer _player = AudioPlayer(playerId: 'music');
  String? _now;

  @override
  Future<void> play(String asset) async {
    try {
      await _play(asset);
    } on Object catch (e) {
      // Нет звука — не беда: браузер до первого касания, занятый плеер.
      debugPrint('music: $e');
    }
  }

  Future<void> _play(String asset) async {
    if (_now == asset && _player.state == PlayerState.playing) return;
    _now = asset;
    await _player.setReleaseMode(ReleaseMode.loop);
    // Тихо: музыка под игрой, а не вместо подсказок и озвучки.
    await _player.setVolume(0.35);
    // Не забирать фокус у озвучки и чужих приложений.
    await _player.setAudioContext(AudioContext(
      android: const AudioContextAndroid(
        usageType: AndroidUsageType.game,
        contentType: AndroidContentType.music,
        audioFocus: AndroidAudioFocus.none,
      ),
    ));
    await _player.play(AssetSource(asset.replaceFirst('assets/', '')));
  }

  @override
  Future<void> stop() async {
    _now = null;
    try {
      await _player.stop();
    } on Object catch (e) {
      debugPrint('music: $e');
    }
  }

  @override
  Future<void> dispose() => _player.dispose();
}

/// Играет мелодию, пока включены «Звуки» и «Музыка» и приложение на экране;
/// свернули — пауза, вернулись — снова.
class BackgroundMusic extends StatefulWidget {
  const BackgroundMusic({super.key, required this.child, this.sink});

  /// Мелодия. Пока пример (отрывок Larghetto Насти); трек меняется заменой
  /// файла, код не трогается.
  static const String track = 'assets/audio/music.ogg';

  final Widget child;

  /// Плеер; нет — тишина (тесты, экраны без звука).
  final MusicSink? sink;

  @override
  State<BackgroundMusic> createState() => _BackgroundMusicState();
}

class _BackgroundMusicState extends State<BackgroundMusic>
    with WidgetsBindingObserver {
  bool _foreground = true;
  bool? _playing;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(widget.sink?.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    setState(() => _foreground = state == AppLifecycleState.resumed);
  }

  @override
  Widget build(BuildContext context) {
    final bool on = context.select<AppState, bool>((AppState a) =>
        a.ready &&
        a.game.profile.settings.soundOn &&
        a.game.profile.settings.musicOn);
    final bool want = on && _foreground;
    if (want != _playing) {
      _playing = want;
      final MusicSink? s = widget.sink;
      if (s != null) {
        unawaited(want ? s.play(BackgroundMusic.track) : s.stop());
      }
    }
    return widget.child;
  }
}

/// Быстрый выключатель мелодии (меню ⋮ комнаты): AppState есть — состояние
/// и переключение, нет (тесты отдельного экрана) — null.
({bool on, Future<void> Function() toggle})? musicSwitch(BuildContext context) {
  final AppState app;
  try {
    app = Provider.of<AppState>(context, listen: false);
  } on ProviderNotFoundException {
    return null;
  }
  if (!app.ready) return null;
  final GameSettings s = app.game.profile.settings;
  final bool on = s.soundOn && s.musicOn;
  return (
    on: on,
    // Включить из меню — значит слышать: «Звуки» включаются вместе с ней.
    toggle: () => app.updateProfile(app.game.profile.copyWith(
        settings: on
            ? s.copyWith(musicOn: false)
            : s.copyWith(musicOn: true, soundOn: true))),
  );
}
