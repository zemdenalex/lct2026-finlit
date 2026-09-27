import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'core/theme.dart';
import 'routes.dart';

class FinniApp extends StatelessWidget {
  const FinniApp({super.key});

  /// Потолок системного увеличения шрифта (§3.6.4). Тесты доступности
  /// проверяют каждый экран ровно на этом масштабе, поэтому число живёт
  /// в одном месте: поднять его, не прогнав их, нельзя.
  static const double maxTextScale = 1.5;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Финни',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      // Приложение только на русском: TalkBack должен говорить «Назад»,
      // а не «Back».
      locale: const Locale('ru'),
      supportedLocales: const <Locale>[Locale('ru')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // 🔴 Тёмной темы нет намеренно — см. комментарий в core/theme.dart.
      initialRoute: AppRoutes.boot,
      // В браузере начальный маршрут берётся из адресной строки: после
      // перезагрузки на `#/home` стек собирался бы как [заставка, /home],
      // и заставка заменяла бы верхний экран, а не себя. Запуск всегда идёт
      // через заставку — она сама решает, куда дальше, как на телефоне.
      onGenerateInitialRoutes: (String _) => <Route<void>>[
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: AppRoutes.boot),
          builder: appRoutes[AppRoutes.boot]!,
        ),
      ],
      routes: appRoutes,
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData mq = MediaQuery.of(context);
        return MediaQuery(
          // §3.6.4: «читаемость сохраняется при системном увеличении шрифта».
          // Масштаб не отключается, а ограничивается: базовый текст здесь уже
          // 18 sp, и при 1,5 это 27 — крупнее, чем у большинства приложений
          // при 2×. Выше детская вёрстка с крупными кнопками начинает
          // переполняться, и вместо читаемости получается обрезанный текст.
          data: mq.copyWith(
            textScaler: mq.textScaler.clamp(
              minScaleFactor: 1.0,
              maxScaleFactor: maxTextScale,
            ),
          ),
          child: child!,
        );
      },
    );
  }
}

/// Экран загрузки: читает профиль с диска и решает, куда вести.
class BootScreen extends StatefulWidget {
  const BootScreen({super.key});

  @override
  State<BootScreen> createState() => _BootScreenState();
}

class _BootScreenState extends State<BootScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _boot());
  }

  Future<void> _boot() async {
    final AppState app = context.read<AppState>();
    await app.boot();
    if (!mounted) return;
    final bool hasPet = app.game.ledger.isNotEmpty ||
        app.game.profile.plans.isNotEmpty;
    await Navigator.of(context).pushReplacementNamed<void, void>(
      hasPet ? AppRoutes.home : AppRoutes.onboarding,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        // Статичная заставка без анимации: бесконечный индикатор не даёт
        // виджет-тестам сойтись и зря будит GPU на старте, который по §3.4
        // обязан укладываться в пять секунд.
        body: Center(child: Text('Финни', style: _bootTitle)),
      );
}

/// Надпись заставки — той же гарнитурой, что заголовки в игре.
final TextStyle _bootTitle = AppType.title(34);
