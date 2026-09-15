import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'data/content_loader.dart';
import 'data/storage.dart';
import 'domain/content.dart';
import 'domain/custom_goal.dart';
import 'domain/economy/period_rules.dart';
import 'domain/game.dart';
import 'domain/models/pet.dart';
import 'domain/models/profile.dart';

/// Ключи файлов профиля. Обычный и тестовый профиль живут отдельно —
/// сброс демонстрационного (§2.5.13) не должен трогать игру ребёнка.
const String _kMain = 'profile';
const String _kDemo = 'profile_demo';

/// Состояние приложения поверх игрового ядра.
///
/// Здесь нет ни одной формулы: всё вычисляет [Game]. Этот класс только
/// сохраняет, загружает и уведомляет виджеты.
class AppState extends ChangeNotifier {
  AppState(this._storage);

  final Storage _storage;

  GameContent? _content;
  Game? _game;
  bool _demoMode = false;
  ActionResult? _lastFeedback;
  PeriodOutcome? _lastOutcome;
  PetStage? _stageBefore;

  bool get ready => _game != null;
  GameContent get content => _content!;
  Game get game => _game!;
  bool get demoMode => _demoMode;
  ActionResult? get lastFeedback => _lastFeedback;
  PeriodOutcome? get lastOutcome => _lastOutcome;

  /// Стадия сменилась после последнего действия — экран показывает карточку
  /// «Финни научился» (§2.5.10, третий пункт).
  PetStage? takeStageUp() {
    final PetStage? before = _stageBefore;
    _stageBefore = null;
    if (before == null) return null;
    return before == game.snapshot.stage ? null : game.snapshot.stage;
  }

  Future<void> boot() async {
    await _loadContent();
    final Map<String, Object?>? saved = await _storage.read(_kMain);
    _game = saved == null
        ? Game(content: content, profile: GameProfile.fresh(isDemo: false))
        : Game.fromJson(saved, content);
    CustomGoals.restore(content, _game!.profile.goalId);
    notifyListeners();
  }

  Future<void> _loadContent() async {
    final int scale = _game?.profile.settings.scale ?? 1;
    _content = await ContentLoader(rootBundle.loadString).load(scale: scale);
  }

  /// Переключение между игрой ребёнка и тестовым профилем (§2.5.13).
  Future<void> setDemoMode(bool on) async {
    if (_demoMode == on) return;
    await save();
    _demoMode = on;
    final Map<String, Object?>? saved = await _storage.read(on ? _kDemo : _kMain);
    _game = saved == null
        ? Game(content: content, profile: GameProfile.fresh(isDemo: on))
        : Game.fromJson(saved, content);
    CustomGoals.restore(content, _game!.profile.goalId);
    notifyListeners();
  }

  Future<void> save() async {
    if (_game == null) return;
    await _storage.write(_demoMode ? _kDemo : _kMain, _game!.toJson());
  }

  /// Сброс тестового профиля к исходному состоянию (§2.5.13).
  Future<void> resetDemoProfile() async {
    await _storage.delete(_kDemo);
    if (_demoMode) {
      _game = Game(content: content, profile: GameProfile.fresh(isDemo: true));
      notifyListeners();
    }
  }

  /// Удаление профиля ребёнка. Доступно взрослому без обращения к
  /// разработчику (§3.5, предпоследний пункт).
  Future<void> deleteChildProfile() async {
    await _storage.delete(_kMain);
    if (!_demoMode) {
      _game = Game(content: content, profile: GameProfile.fresh(isDemo: false));
      notifyListeners();
    }
  }

  /// Любое игровое действие проходит здесь: результат становится карточкой
  /// последствия (§2.5.9), состояние сохраняется, виджеты обновляются.
  Future<void> act(ActionResult Function(Game g) action) async {
    _stageBefore = game.snapshot.stage;
    _lastFeedback = action(game);
    await save();
    notifyListeners();
  }

  Future<void> closePeriod() async {
    _stageBefore = game.snapshot.stage;
    _lastOutcome = game.closePeriod();
    _lastFeedback = null;
    await save();
    notifyListeners();
  }

  Future<void> updateProfile(GameProfile p) async {
    final bool scaleChanged =
        p.settings.scale != game.profile.settings.scale;
    game.updateProfile(p);
    if (scaleChanged) await _loadContent();
    await save();
    notifyListeners();
  }

  void clearFeedback() {
    _lastFeedback = null;
    _lastOutcome = null;
    notifyListeners();
  }
}
