import 'package:flutter/material.dart';

import '../../../core/icons.dart';
import '../../../core/theme.dart';
import '../../../core/world_theme.dart';

/// Варианты HUD для модели «день по энергии» (созвон 15.10: D1 сытость рядом
/// с энергией, D2/D7 день и вечер, D3 прогресс и ачивки) при правиле «в HUD не
/// больше трёх значений». Страница для Дениса: `docs/final/hud-day-energy/`.
///
/// 🟡 Только для рендера вариантов: в приложении — [HudLook.asIs]. Числа
/// сытости и время суток — моковые ([dayMock]), домена ещё нет (контракт
/// придёт от back). После выбора Дениса остаётся один вид, файл уходит.
enum HudLook {
  /// 0 — как сдано: монеты, энергия, настроение; сытости и времени нет.
  asIs,

  /// A — HUD прежний; сытость — полоской над Финни (и на холодильнике).
  fedOnFinni,

  /// B — «силы»: энергия и сытость одной двойной шкалой в одной ячейке.
  doubleBar,

  /// C — HUD: монеты, энергия, сытость; настроение — на самом Финни.
  moodOnFinni,

  /// D — как сдано, пока Финни сыт; сытость ниже трети встаёт на место
  /// настроения, настроение уходит на Финни.
  fedWhenLow,
}

/// Сытость в HUD вместо настроения (C всегда, D — только когда мало).
bool get fedInHud =>
    hudLook == HudLook.moodOnFinni ||
    (hudLook == HudLook.fedWhenLow && dayMock.fed < 0.3);

/// Время суток игрового дня (D7: день и вечер; ночь — экран сна).
enum DayTime { day, evening, night }

HudLook hudLook = HudLook.asIs;

/// Моковые значения для рендера вариантов (домена сытости и дня ещё нет).
class DayMock {
  const DayMock({this.fed = 0.6, this.day = 3, this.time = DayTime.day});

  /// Сытость 0..1.
  final double fed;

  /// Номер игрового дня.
  final int day;
  final DayTime time;
}

DayMock dayMock = const DayMock();

/// 🟡 Цвет сытости — временный, из текущей палитры (`wants`): Денис палитру
/// ещё не выбрал.
const Color fedColor = WorldColors.wants;

String dayTimeWord(DayTime t) => switch (t) {
      DayTime.day => 'день',
      DayTime.evening => 'вечер',
      DayTime.night => 'ночь',
    };

/// Тонировка комнаты по времени суток. ⚠ Ассета нет: у каждой стадии одна
/// картинка с одним временем суток (Москва — день, город — ночь, деревня —
/// закат), поэтому вечер и ночь — цветом поверх, а не своей картинкой окна.
Color? roomTint() => hudLook == HudLook.asIs
    ? null
    : switch (dayMock.time) {
        DayTime.day => null,
        DayTime.evening => const Color(0x59FF7A2E),
        DayTime.night => const Color(0xB30A1030),
      };

/// Метка времени в HUD: «День 3 · вечер» со значком солнца или луны.
class DayTimeChip extends StatelessWidget {
  const DayTimeChip({super.key});

  @override
  Widget build(BuildContext context) {
    final DayMock m = dayMock;
    return Semantics(
      label: 'День ${m.day}, ${dayTimeWord(m.time)}',
      excludeSemantics: true,
      child: Row(
        key: const ValueKey<String>('hud:daytime'),
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          switch (m.time) {
            DayTime.day => const Icon(Icons.wb_sunny_rounded,
                size: 18, color: WorldColors.gold),
            DayTime.evening => const Icon(Icons.wb_twilight_rounded,
                size: 18, color: WorldColors.gold),
            DayTime.night =>
              const Pictogram(Pic.moon, size: 18, color: WorldColors.gold),
          },
          const SizedBox(width: 4),
          Text('День ${m.day}',
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  shadows: <Shadow>[
                    Shadow(
                        color: Color(0x99000000),
                        offset: Offset(0, 1),
                        blurRadius: 2),
                  ])),
        ],
      ),
    );
  }
}

/// Тонкая полоска значения (как под числами HUD).
class ValueBar extends StatelessWidget {
  const ValueBar(this.value, this.color, {super.key, this.height = 5});

  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: LinearProgressIndicator(
          value: value.clamp(0.0, 1.0),
          minHeight: height,
          color: color,
          backgroundColor: const Color(0x40FFFFFF),
        ),
      );
}

/// Сытость у Финни (вариант A): значок миски и полоска — слева от строки
/// состояния над ним.
class FedOnFinni extends StatelessWidget {
  const FedOnFinni({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Сытость ${(dayMock.fed * 100).round()} из 100',
        excludeSemantics: true,
        child: SizedBox(
          key: const ValueKey<String>('finni:fed'),
          width: 44,
          child: Row(
            children: <Widget>[
              const Pictogram(Pic.bowl, size: 18, color: fedColor),
              const SizedBox(width: 4),
              Expanded(child: ValueBar(dayMock.fed, fedColor, height: 6)),
            ],
          ),
        ),
      );
}

/// Настроение у Финни (вариант C): смайлик и число слева от строки.
class MoodOnFinni extends StatelessWidget {
  const MoodOnFinni(this.mood, {super.key});

  final int mood;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Настроение $mood из 100',
        excludeSemantics: true,
        child: Row(
          key: const ValueKey<String>('finni:mood'),
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Pictogram(Pic.smile, size: 18, color: WorldColors.mood),
            const SizedBox(width: 3),
            Text('$mood', style: AppType.number(15, color: WorldColors.text)),
          ],
        ),
      );
}

/// Значок «Прогресс» с числом новых наград (D3). В приложении — как есть.
/// Новых наград на кнопке «Прогресс» (рендер вариантов; домен — у Мастера).
int progressNew = 0;

Widget progressIcon(Widget icon) => hudLook == HudLook.asIs && progressNew == 0
    ? icon
    : Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          icon,
          Positioned(
            right: -10,
            top: -4,
            child: Container(
              key: const ValueKey<String>('room:nav:progress:new'),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: WorldColors.gold,
                borderRadius: BorderRadius.circular(WorldRadii.tag),
              ),
              child: Text('${progressNew > 0 ? progressNew : 2}',
                  style: AppType.number(11, color: WorldColors.onGold)),
            ),
          ),
        ],
      );
