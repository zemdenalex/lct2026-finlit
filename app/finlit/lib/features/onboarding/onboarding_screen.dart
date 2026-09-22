import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../core/feel.dart';
import '../../core/finni_art.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../domain/models/envelope.dart';
import '../../domain/models/pet.dart';
import '../../domain/models/profile.dart';
import '../../routes.dart';

/// Знакомство с игрой (§2.5.1) — и оно же подсказка (§2.5.1.3).
///
/// 🔴 Один экран на две роли. §2.5.1.3 требует «возможность вернуться к
/// подсказке в любой момент», и второй, отдельный экран справки означал бы
/// два текста, которые расходятся на третьей правке. Роль различается по
/// [Navigator.canPop]: если вернуться некуда — это первый запуск, и в конце
/// стоит «Поехали»; если есть куда — это подсказка с главного, и в конце
/// стоит «Закрыть».
///
/// §2.5.1.2: работа в гостевом режиме. Здесь не спрашивается ни имя ребёнка,
/// ни возраст, ни почта — §3.5.1 требует, чтобы обязательный сценарий
/// проходился без сбора персональных данных.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next(int total) {
    if (_index >= total - 1) {
      _finish();
      return;
    }
    _goTo(_index + 1);
  }

  void _back() {
    if (_index == 0) return;
    _goTo(_index - 1);
  }

  /// Переход к странице знакомства.
  ///
  /// 🔴 §3.6.7: при выключённых анимациях (или системном «уменьшить
  /// движение») страница меняется мгновенно. Ветка нужна именно ветка:
  /// [PageController.animateToPage] с нулевой длительностью не «не
  /// анимирует», а падает на assert внутри DrivenScrollActivity.
  void _goTo(int page) {
    if (!context.motionOn) {
      _pages.jumpToPage(page);
      return;
    }
    // Переход страницы — не украшение, а обратная связь на нажатие, поэтому
    // длительность короткая.
    _pages.animateToPage(
      page,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
    );
  }

  void _finish() {
    if (Navigator.canPop(context)) {
      // Подсказка, открытая с главного: возвращаемся туда, откуда пришли.
      Navigator.pop(context);
      return;
    }
    Navigator.pushReplacementNamed<void, void>(context, AppRoutes.petCreate);
  }

  @override
  Widget build(BuildContext context) {
    // Профиль нужен только для картинки: если ребёнок уже собрал своего
    // Финни, подсказка показывает именно его. Тип нулевой — экран обязан
    // открываться и до того, как появилось состояние игры (§2.5.1.2).
    final AppState? app = context.watch<AppState?>();
    final bool ready = app != null && app.ready;
    final PetSpecies species =
        ready ? app.game.profile.species : PetSpecies.squirrel;
    final PetPalette palette =
        ready ? app.game.profile.palette : PetPalette.mint;
    final String petName = ready ? app.game.profile.petName : 'Финни';

    final List<_Slide> slides = <_Slide>[
      _Slide(
        // §2.5.1.1: цель игры. «Учишь», а не «ухаживаешь»: ребёнок здесь
        // в роли того, кто умеет, а не того, кого отчитывают за питомца.
        text: 'Это $petName. Ты учишь его обращаться с монетками.',
        picture: Center(
          child: FinniView(
            species: species,
            palette: palette,
            stage: PetStage.novice,
            meters: const PetMeters(fullness: 8, cleanliness: 8, mood: 9),
            size: 180,
          ),
        ),
      ),
      const _Slide(
        text: 'Монетки живут в трёх конвертах.',
        picture: _EnvelopesPicture(),
      ),
      const _Slide(
        // §2.5.1.1 дословно: три типа решений — потратить на обязательное,
        // потратить на желаемое, отложить.
        text: 'Каждую монетку ты решаешь, куда отправить.',
        picture: _DecisionsPicture(),
      ),
      const _Slide(
        text: 'Монетки приходят за дела — и когда-нибудь заканчиваются.',
        picture: _CoinsPicture(),
      ),
    ];

    final bool canPop = Navigator.canPop(context);
    final bool last = _index == slides.length - 1;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Как играть'),
        leading: canPop
            ? IconButton(
                tooltip: 'Закрыть подсказку',
                icon: const Pictogram(Pic.cross, color: AppColors.ink),
                onPressed: () => Navigator.pop(context),
              )
            : null,
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: slides.length,
                onPageChanged: (int i) => setState(() => _index = i),
                itemBuilder: (BuildContext context, int i) => _SlideView(
                  slide: slides[i],
                  number: i + 1,
                  total: slides.length,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.md, 0, Gap.md, Gap.md),
              child: Column(
                children: <Widget>[
                  _Dots(index: _index, total: slides.length),
                  const SizedBox(height: Gap.sm),
                  FilledButton(
                    onPressed: () => _next(slides.length),
                    child: Text(
                      last ? (canPop ? 'Закрыть' : 'Поехали') : 'Дальше',
                    ),
                  ),
                  SizedBox(
                    height: TapSize.min,
                    child: _index == 0
                        ? const SizedBox.shrink()
                        : TextButton(
                            onPressed: _back,
                            child: const Text('Назад'),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Одна страница знакомства: крупная картинка и одна короткая фраза.
///
/// Растровых ассетов в проекте нет принципиально (§3.3 — право на
/// использование изображений), поэтому картинка — это [FinniView] или иконки.
class _Slide {
  const _Slide({required this.text, required this.picture});

  final String text;
  final Widget picture;
}

class _SlideView extends StatelessWidget {
  const _SlideView({
    required this.slide,
    required this.number,
    required this.total,
  });

  final _Slide slide;
  final int number;
  final int total;

  @override
  Widget build(BuildContext context) {
    // Прокрутка внутри страницы: при системном увеличении шрифта (§3.6.4)
    // картинка и фраза перестают помещаться на маленьком экране, и лучше
    // проскроллить, чем обрезать.
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.md),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Semantics(
            label: 'Страница $number из $total',
            child: slide.picture,
          ),
          const SizedBox(height: Gap.lg),
          Text(
            slide.text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 22,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// Три конверта — иконками и цветами из [AppColors]. Цвет не единственный
/// носитель смысла (§3.6.5): рядом иконка и подпись.
class _EnvelopesPicture extends StatelessWidget {
  const _EnvelopesPicture();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final Envelope e in Envelope.values)
          Flexible(
            child: Column(
              children: <Widget>[
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: AppColors.bgOf(e),
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.of(e), width: 3),
                  ),
                  child: Pictogram(AppColors.picOf(e),
                      size: 40, color: AppColors.of(e)),
                ),
                const SizedBox(height: Gap.sm),
                Text(
                  e.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.of(e),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Три типа решений (§2.5.1.1) — строками, а не колонками: фразы длинные,
/// и в три колонки они переполняются на 360 dp при увеличенном шрифте.
class _DecisionsPicture extends StatelessWidget {
  const _DecisionsPicture();

  @override
  Widget build(BuildContext context) {
    const List<(Envelope, String)> decisions = <(Envelope, String)>[
      (Envelope.needs, 'Потратить на нужное'),
      (Envelope.wants, 'Потратить на то, что хочется'),
      (Envelope.savings, 'Отложить в копилку'),
    ];
    return Column(
      children: <Widget>[
        for (final (Envelope e, String label) in decisions)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.sm),
            child: Container(
              constraints: const BoxConstraints(minHeight: TapSize.min),
              padding: const EdgeInsets.all(Gap.md),
              decoration: BoxDecoration(
                color: AppColors.bgOf(e),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.of(e), width: 2),
              ),
              child: Row(
                children: <Widget>[
                  Pictogram(AppColors.picOf(e), size: 30, color: AppColors.of(e)),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Монетки приходят за дела и заканчиваются.
class _CoinsPicture extends StatelessWidget {
  const _CoinsPicture();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        const Pictogram(Pic.task, size: 64, color: AppColors.needs),
        const SizedBox(height: Gap.sm),
        const Pictogram(Pic.arrowDown, size: 32, color: AppColors.inkSoft),
        const SizedBox(height: Gap.sm),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: Gap.xs,
          children: List<Widget>.generate(
            5,
            (int i) => Pictogram(
              Pic.coin,
              size: 40,
              // Последние монетки полупрозрачные: видно, что они кончаются.
              color: AppColors.coin.withValues(alpha: i < 3 ? 1 : 0.35),
            ),
          ),
        ),
      ],
    );
  }
}

/// Индикатор страниц. Подпись словами — потому что точки не читает
/// ни экранный диктор, ни ребёнок, который их не заметил.
class _Dots extends StatelessWidget {
  const _Dots({required this.index, required this.total});

  final int index;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Страница ${index + 1} из $total',
      excludeSemantics: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List<Widget>.generate(total, (int i) {
          final bool on = i == index;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xs),
            child: Container(
              width: on ? 14 : 12,
              height: on ? 14 : 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? AppColors.primary : Colors.transparent,
                border: Border.all(
                  color: on ? AppColors.primary : AppColors.line,
                  width: 2,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
