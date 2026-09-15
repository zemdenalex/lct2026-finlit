import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../core/speaker.dart';
import '../../core/theme.dart';
import '../../domain/models/profile.dart';
import '../../routes.dart';

/// Настройки (§3.6).
///
/// Требования пункта, из которых собран экран:
/// §3.6.7 — «звуки и анимации можно отключить; критически важная информация
///           не передаётся только звуком»;
/// §3.6.4 — «читаемость сохраняется при системном увеличении шрифта»;
/// §3.5   — в детской части нет внешних ссылок, поэтому «О приложении»
///           здесь — текст, а не ссылка на сайт.
///
/// Экран без собственного состояния: каждый переключатель пишет в профиль
/// через [AppState.updateProfile], а профиль сохраняется на диск.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  /// Версия приложения. Захардкожена сознательно: package_info_plus — это
  /// ещё одна зависимость и плагин с нативной частью ради одной строки,
  /// которую всё равно правит человек при выпуске.
  static const String version = '0.1.0';

  @override
  Widget build(BuildContext context) {
    final AppState app = context.watch<AppState>();
    if (!app.ready) {
      return const Scaffold(body: Center(child: Text('Настройки')));
    }

    final GameProfile profile = app.game.profile;
    final GameSettings s = profile.settings;

    Future<void> apply(GameSettings next) =>
        app.updateProfile(profile.copyWith(settings: next));

    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.md, Gap.md, Gap.md, Gap.xl),
          children: <Widget>[
            _Group(
              title: 'Как играть',
              children: <Widget>[
                _SwitchRow(
                  icon: Icons.volume_up_outlined,
                  title: 'Звуки',
                  subtitle: 'Короткие звуки при монетках и покупках.',
                  value: s.soundOn,
                  onChanged: (bool v) => apply(s.copyWith(soundOn: v)),
                ),
                _SwitchRow(
                  icon: Icons.animation,
                  title: 'Анимации',
                  subtitle: 'Движение Финни и монеток. Выключите, если '
                      'движение отвлекает или укачивает.',
                  value: s.animationsOn,
                  onChanged: (bool v) => apply(s.copyWith(animationsOn: v)),
                ),
                // 🔴 Переключатель существует, только если озвучка реально
                // работает. Синтезатор системный: без русского голоса
                // «Читать вслух» ничего не включает, а тумблер, который
                // ничего не делает, — это обещание, которое продукт не
                // выполняет. Лучше честная строка, чем мёртвая ручка.
                if (Speaker.instance.available)
                  _SwitchRow(
                    icon: Icons.record_voice_over_outlined,
                    title: 'Читать вслух',
                    // Честная подпись: озвучены не все экраны, а объяснения —
                    // те самые карточки «что изменилось и почему» (§2.2).
                    subtitle: 'Ключевые объяснения можно прослушать. '
                        'Работает офлайн, голосом системы.',
                    value: s.readAloud,
                    onChanged: (bool v) => apply(s.copyWith(readAloud: v)),
                  )
                else
                  const _InfoRow(
                    icon: Icons.voice_over_off_outlined,
                    title: 'Читать вслух',
                    subtitle: 'Озвучка недоступна: на устройстве нет русского '
                        'голоса. Всё, что говорит Финни, написано на экране — '
                        'без озвучки игра полная.',
                  ),
                if (Speaker.instance.available)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                        Gap.md, 0, Gap.md, Gap.sm),
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.volume_up_outlined),
                      label: const Text('Проверить голос'),
                      // Взрослому нужно услышать звук до того, как он отдаст
                      // телефон ребёнку: громкость, язык и сам факт речи
                      // проверяются здесь, а не посреди игры.
                      onPressed: () =>
                          Speaker.instance.speak('Привет! Я Финни.'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(TapSize.min),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: Gap.md),
            // §3.6.7, вторая половина: «критически важная информация не
            // передаётся только звуком». Это свойство приложения, а не
            // переключатель, поэтому оно здесь написано, а не включается.
            const _Note(
              icon: Icons.hearing_disabled_outlined,
              text: 'Со звуком и без звука игра одинаковая: всё важное — '
                  'сколько монеток, что изменилось и почему — всегда написано '
                  'на экране. Звук ничего не сообщает в одиночку.',
            ),
            const SizedBox(height: Gap.md),
            _Group(
              title: 'Числа',
              children: <Widget>[
                _SwitchRow(
                  icon: Icons.calculate_outlined,
                  title: 'Числа покрупнее',
                  subtitle: 'Для тех, кто уже уверенно считает до ста.',
                  value: s.bigNumbers,
                  onChanged: (bool v) async {
                    // 🔴 Переключатель меняет масштаб всей экономики: цены,
                    // карманные и цели пересчитываются и перезагружаются из
                    // контента. Это «действие, заметно меняющее прогресс»
                    // по §3.6 — значит, через подтверждение.
                    final bool ok = await _confirmScale(context, on: v);
                    if (!ok) return;
                    await apply(s.copyWith(bigNumbers: v));
                  },
                ),
              ],
            ),
            const SizedBox(height: Gap.md),
            _Group(
              title: 'О приложении',
              children: <Widget>[
                const _InfoRow(
                  icon: Icons.family_restroom,
                  title: 'Возрастная маркировка 0+',
                  subtitle: 'Игра без насилия, азарта, рекламы и покупок '
                      'внутри приложения.',
                ),
                const _InfoRow(
                  icon: Icons.phonelink_lock_outlined,
                  title: 'Данные только на устройстве',
                  subtitle: 'Приложение работает без сети и без аккаунта. '
                      'Ничего никуда не отправляется.',
                ),
                const _InfoRow(
                  icon: Icons.info_outline,
                  title: 'Финни, версия $version',
                  subtitle: 'Учебная игра о карманных деньгах для детей '
                      '7–11 лет.',
                ),
                // §2.5.13: демонстрационный режим существует «для экспертной
                // проверки», а найти его эксперт должен с первого запуска.
                // Единственная ссылка на главном экране показывалась только
                // когда режим уже включён, — то есть путь внутрь был замкнут
                // сам на себя. Здесь он открыт всегда.
                _InfoRow(
                  icon: Icons.science_outlined,
                  title: 'Демонстрационный режим (для проверки)',
                  subtitle: 'Переключает игру на отдельный тестовый профиль '
                      'и открывает экран «Проверка». Игру ребёнка не трогает: '
                      'она ждёт на своём месте.',
                  onTap: () => Navigator.pushNamed(context, AppRoutes.demo),
                ),
                const _InfoRow(
                  icon: Icons.lock_outline,
                  title: 'Раздел для взрослого',
                  // Ссылки наружу в детской части запрещены §3.5, поэтому
                  // это подсказка, а не кнопка: путь к разделу один и тот же
                  // с главного экрана, и взрослый его запоминает.
                  subtitle: 'Сброс и удаление данных, а также подсказки для '
                      'разговора с ребёнком — на главном экране, плитка '
                      '«Взрослым».',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool> _confirmScale(BuildContext context, {required bool on}) async {
  final bool? answer = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: Text(on ? 'Включить крупные числа?' : 'Вернуть обычные числа?',
          style: const TextStyle(fontSize: 22)),
      content: Text(
        on
            ? 'Карманные, цены и цели станут в пять раз больше: вместо 10 '
                'монеток в неделю — 50. Игровые числа перезагрузятся. '
                'Накопленное не пропадёт, но суммы на экранах будут другими.'
            : 'Карманные, цены и цели вернутся к суммам в пределах двадцати. '
                'Игровые числа перезагрузятся. Накопленное не пропадёт.',
        style: const TextStyle(fontSize: 16),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Отмена'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
              minimumSize: const Size(120, TapSize.min)),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Продолжить'),
        ),
      ],
    ),
  );
  return answer ?? false;
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: Gap.xs, bottom: Gap.sm),
          child: Semantics(
            header: true,
            child: Text(title,
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w700)),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Gap.xs),
            child: Column(children: children),
          ),
        ),
      ],
    );
  }
}

/// Строка-переключатель.
///
/// SwitchListTile сам выдаёт корректную семантику (роль «переключатель» и
/// состояние), поэтому своего Semantics здесь нет — второй слой только
/// сломал бы озвучку.
class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: TapSize.min),
      child: SwitchListTile.adaptive(
        value: value,
        onChanged: onChanged,
        contentPadding: const EdgeInsets.symmetric(
            horizontal: Gap.md, vertical: Gap.xs),
        secondary: Icon(icon, size: 26, color: AppColors.primary),
        title: Text(title,
            style:
                const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle,
            style: const TextStyle(fontSize: 16, color: AppColors.inkSoft)),
        isThreeLine: false,
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: TapSize.min),
      child: ListTile(
        onTap: onTap,
        trailing: onTap == null ? null : const Icon(Icons.chevron_right),
        contentPadding: const EdgeInsets.symmetric(
            horizontal: Gap.md, vertical: Gap.xs),
        leading: Icon(icon, size: 26, color: AppColors.primary),
        title: Text(title,
            style:
                const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle,
            style: const TextStyle(fontSize: 16, color: AppColors.inkSoft)),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(
        color: AppColors.needsBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 24, color: AppColors.needs),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 16)),
          ),
        ],
      ),
    );
  }
}
