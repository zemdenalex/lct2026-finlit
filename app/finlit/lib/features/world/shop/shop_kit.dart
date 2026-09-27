import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../domain/world/contract.dart';
import '../home/world_hud.dart';
import '../world_catalog.dart';
import '../world_layout.dart';
import '../world_routes.dart';

/// Общее для S4 магазина, S5 зоомагазина и S9 копилки: каркас экрана,
/// конверт оплаты, превью счёта недели, подтверждение и карточка итога.

const TextStyle kitText =
    TextStyle(fontSize: 18, height: 1.3, color: AppColors.ink);
const TextStyle kitSoft =
    TextStyle(fontSize: 16, height: 1.3, color: AppColors.inkSoft);

/// Текст карточек в альбомной сетке: мельче [kitText], но не меньше 16 sp.
const TextStyle kitTextCompact =
    TextStyle(fontSize: 16, height: 1.3, color: AppColors.ink);

/// [kitText] в портрете, [kitTextCompact] в альбомной.
TextStyle kitBody(BuildContext context) =>
    WorldLayout.isLandscape(context) ? kitTextCompact : kitText;
const TextStyle kitTitle =
    TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.ink);

/// Минимальная кнопка (ТЗ: ≥ 48 dp).
const Size kitButton = Size(48, 48);

// ─────────────────────────────── счёт недели ───────────────────────────────

/// Плата за жильё сейчас: самое дорогое купленное жильё или стартовая
/// комната. 🟡 Контракт не отдаёт текущее жильё — выводится из `owned`.
int currentRent(ResourceSnapshot s) {
  int rent = roomWeeklyCost;
  for (final CatalogEntry e in catalogSection(CatalogSection.home)) {
    if (s.owned.contains(e.id)) rent = math.max(rent, e.weeklyCost);
  }
  return rent;
}

/// Каким станет счёт недели после покупки [e] — со следующей недели.
///
/// Питомец добавляет корм, жильё меняет плату, остальное счёт не трогает.
int weeklyBillAfter(ResourceSnapshot s, CatalogEntry e) => switch (e.section) {
      CatalogSection.pet => s.weeklyBill + e.weeklyCost,
      CatalogSection.home => s.weeklyBill - currentRent(s) + e.weeklyCost,
      _ => s.weeklyBill,
    };

/// Откуда платим: конверт иконкой и словом (не только цветом).
enum PayFrom { need, want, goal }

(IconData, String, Color) payFromLook(PayFrom p) => switch (p) {
      PayFrom.need => (Icons.receipt_long_rounded, 'НУЖНО', AppColors.needs),
      PayFrom.want => (Icons.favorite_rounded, 'ХОЧУ', AppColors.wants),
      PayFrom.goal => (Icons.savings_rounded, 'ЦЕЛЬ', AppColors.savings),
    };

PayFrom payFromOf(CatalogEntry e) => e.isGoal
    ? PayFrom.goal
    : e.section == CatalogSection.food
        ? PayFrom.need
        : PayFrom.want;

/// Метка конверта: иконка + слово.
class PayFromTag extends StatelessWidget {
  const PayFromTag(this.from, {super.key});

  final PayFrom from;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, String word, Color color) = payFromLook(from);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 20, color: color),
        const SizedBox(width: Gap.xs),
        Text(word,
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w800, color: color)),
      ],
    );
  }
}

/// «Счёт недели: сейчас → потом» — до любой покупки (ключевое правило B4).
class BillPreview extends StatelessWidget {
  const BillPreview({
    super.key,
    required this.now,
    required this.after,
    required this.when,
  });

  final int now;
  final int after;

  /// «со следующей недели» / «с этой недели».
  final String when;

  @override
  Widget build(BuildContext context) {
    final int d = after - now;
    final String change = d == 0
        ? 'не меняется'
        : d > 0
            ? '+$d $when'
            : '−${-d} $when';
    return Semantics(
      label: 'Счёт недели: сейчас $now, станет $after, $change',
      excludeSemantics: true,
      child: Container(
        key: const ValueKey<String>('bill:preview'),
        padding: const EdgeInsets.all(Gap.sm),
        decoration: BoxDecoration(
          color: AppColors.needsBg,
          borderRadius: BorderRadius.circular(Radii.chip),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Icon(Icons.receipt_long_rounded,
                color: AppColors.needs, size: 22),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Text(
                d == 0
                    ? 'Счёт недели: $now — не меняется'
                    : 'Счёт недели: $now → $after ($change)',
                style: kitText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────── диалоги ───────────────────────────────

/// Подтверждение действия: заголовок, строки, превью счёта. true — «да».
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required List<String> lines,
  Widget? preview,
  required String yes,
  String no = 'Не сейчас',
}) async {
  final bool? r = await showDialog<bool>(
    context: context,
    builder: (BuildContext c) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (final String l in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.sm),
                child: Text(l, style: kitText),
              ),
            if (preview != null) preview,
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const ValueKey<String>('confirm:no'),
          style: TextButton.styleFrom(minimumSize: kitButton),
          onPressed: () => Navigator.of(c).pop(false),
          child: Text(no),
        ),
        FilledButton(
          key: const ValueKey<String>('confirm:yes'),
          style: FilledButton.styleFrom(minimumSize: kitButton),
          onPressed: () => Navigator.of(c).pop(true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return r == true;
}

/// Подтверждение покупки из каталога: цена, конверт, что даёт, счёт недели.
Future<bool> confirmBuy(
    BuildContext context, ResourceSnapshot s, CatalogEntry e) {
  final PayFrom from = payFromOf(e);
  final String pay = switch (from) {
    PayFrom.goal => 'Платим из копилки: там ${s.goal}.',
    PayFrom.want => 'Платим из ХОЧУ (${s.want}), потом из заработка '
        '(${s.free}).',
    PayFrom.need => 'Это счёт недели.',
  };
  return confirmAction(
    context,
    title: 'Купить: ${e.title}?',
    lines: <String>[
      'Цена: ${e.price}. $pay',
      if (effectText(e) case final String fx) fx,
      if (e.section == CatalogSection.pet)
        'Корм ${e.weeklyCost} в неделю — ест со следующей недели.',
      if (e.section == CatalogSection.home)
        'Плата за жильё ${e.weeklyCost} в неделю — со следующей недели.',
    ],
    preview: BillPreview(
      now: s.weeklyBill,
      after: weeklyBillAfter(s, e),
      when: 'со следующей недели',
    ),
    yes: 'Купить',
  );
}

/// Что даёт позиция — словами, с иконками ⚡ / 😊. null — ничего.
String? effectText(CatalogEntry e) {
  String en(double v) => v == v.roundToDouble()
      ? v.toInt().toString()
      : v.toString().replaceAll('.', ',');
  return switch (e.section) {
    CatalogSection.pet => '😊 +${e.happiness} в неделю'
        '${e.perk == null ? '' : '. ${e.perk}'}',
    CatalogSection.transport => e.perk,
    CatalogSection.home =>
      '😊 +${e.happiness} и ⚡ +${en(e.energy)} каждую неделю',
    CatalogSection.clothes =>
      '😊 +${e.happiness} на неделю, потом радость угасает',
    CatalogSection.decor => '😊 +${e.happiness} один раз',
    CatalogSection.snack => '⚡ +${en(e.energy)} сразу',
    CatalogSection.food => e.energy == 0
        ? '😊 +${e.happiness} за неделю'
        : '😊 +${e.happiness} за неделю, ⚡ +${en(e.energy)} на следующую',
  };
}

void showHelp(BuildContext context, String title, String text) {
  showDialog<void>(
    context: context,
    builder: (BuildContext c) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(text, style: kitText)),
      actions: <Widget>[
        TextButton(
          style: TextButton.styleFrom(minimumSize: kitButton),
          onPressed: () => Navigator.of(c).pop(),
          child: const Text('Понятно'),
        ),
      ],
    ),
  );
}

// ─────────────────────────────── каркас ───────────────────────────────

/// Экран потока B: «назад» слева, заголовок, «?» справа, HUD под ним.
class WorldPage extends StatelessWidget {
  const WorldPage({
    super.key,
    required this.id,
    required this.title,
    required this.snapshot,
    required this.helpTitle,
    required this.help,
    required this.body,
    this.header,
    this.result,
  });

  /// Префикс ключей: `shop`, `pets`, `piggy`.
  final String id;
  final String title;
  final ResourceSnapshot snapshot;
  final String helpTitle;
  final String help;
  final Widget body;

  /// Что поставить между HUD и телом (вкладки). В альбомной — в шапку
  /// рядом с заголовком: высота там дороже ширины.
  final Widget? header;

  /// Итог последнего действия — над списком, чтобы не уехал с прокруткой.
  final WorldResult? result;

  void _back(BuildContext context) {
    final NavigatorState nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacementNamed(WorldRoutes.room);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool land = WorldLayout.isLandscape(context);
    final Widget? resultCard = result == null ? null : ResultCard(result!);
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        // Альбомная — основная: низкая шапка, высота нужна списку.
        toolbarHeight: land ? 48 : null,
        leading: IconButton(
          key: ValueKey<String>('$id:back'),
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Назад',
          onPressed: () => _back(context),
        ),
        title: land && header != null
            ? Row(
                children: <Widget>[
                  Text(title),
                  const SizedBox(width: Gap.md),
                  Expanded(child: header!),
                ],
              )
            : Text(title),
        actions: <Widget>[
          IconButton(
            key: ValueKey<String>('$id:help'),
            tooltip: 'Что здесь?',
            onPressed: () => showHelp(context, helpTitle, help),
            icon: const Text('?',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            WorldHud(snapshot: snapshot),
            if (header != null && !land) header!,
            if (land)
              // Итог — справа от списка, а не над ним: в альбомной высота
              // дороже ширины.
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: body),
                    if (resultCard != null)
                      SizedBox(
                        width: 240,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(Gap.sm),
                          child: resultCard,
                        ),
                      ),
                  ],
                ),
              )
            else ...<Widget>[
              if (resultCard != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.sm, Gap.sm, Gap.sm, 0),
                  child: resultCard,
                ),
              Expanded(child: body),
            ],
          ],
        ),
      ),
    );
  }
}

/// Итог последнего действия: получилось или почему нет и что делать.
class ResultCard extends StatelessWidget {
  const ResultCard(this.result, {super.key});

  final WorldResult result;

  @override
  Widget build(BuildContext context) {
    final bool ok = result.ok;
    return Panel(
      key: const ValueKey<String>('result:card'),
      color: ok ? AppColors.needsBg : AppColors.wantsBg,
      padding: const EdgeInsets.all(Gap.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(ok ? Icons.check_circle_rounded : Icons.info_rounded,
              color: ok ? AppColors.needs : AppColors.wants, size: 24),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(ok ? 'Готово' : 'Не вышло',
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink)),
                Text(result.reason,
                    key: const ValueKey<String>('result:reason'),
                    style: kitText),
                if (result.nextStep != null)
                  Text('Что можно: ${result.nextStep}',
                      key: const ValueKey<String>('result:next'),
                      style: kitSoft),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Строка «иконка + текст» для отметок (уже есть, копим, выбрано).
class MarkLine extends StatelessWidget {
  const MarkLine(this.icon, this.text, {super.key, this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 20, color: color ?? AppColors.primary),
          const SizedBox(width: Gap.xs),
          Flexible(
            child: Text(text,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: color ?? AppColors.primary)),
          ),
        ],
      );
}

// ─────────────────────────────── раскладка ───────────────────────────────

/// Сколько колонок карточек влезает в [width]: в портрете 360 dp — одна,
/// в альбомной 640 dp — три (две, если справа карточка итога).
int kitColumns(double width, {double minCard = 176, int max = 3}) =>
    ((width + Gap.sm) / (minCard + Gap.sm)).floor().clamp(1, max);

/// Карточки сеткой: в альбомной 2–3 колонки, чтобы экран высотой 360 dp
/// показывал сразу несколько позиций; в портрете — столбик, как раньше.
///
/// Карточки одного ряда тянутся до общей высоты (кнопки — по низу).
/// Внутри карточек не должно быть LayoutBuilder: ряд меряет их высоту.
class CardGrid extends StatelessWidget {
  const CardGrid({
    super.key,
    required this.children,
    this.minCard = 176,
    this.maxColumns = 3,
  });

  final List<Widget> children;
  final double minCard;
  final int maxColumns;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          final int cols =
              kitColumns(box.maxWidth, minCard: minCard, max: maxColumns);
          if (cols == 1) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (int i = 0; i < children.length; i += cols)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (int c = 0; c < cols; c++) ...<Widget>[
                        if (c > 0) const SizedBox(width: Gap.sm),
                        Expanded(
                          child: i + c < children.length
                              ? children[i + c]
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      );
}

/// Вкладка: в альбомной — низкая, значок рядом со словом (48 dp вместо 72).
Tab kitTab(BuildContext context,
    {required Key key, required IconData icon, required String text}) {
  if (!WorldLayout.isLandscape(context)) {
    return Tab(key: key, icon: Icon(icon), text: text);
  }
  return Tab(
    key: key,
    height: 48,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 22),
        const SizedBox(width: Gap.sm),
        Flexible(child: Text(text, overflow: TextOverflow.ellipsis)),
      ],
    ),
  );
}

/// Цена с монеткой и подписью.
class PriceLine extends StatelessWidget {
  const PriceLine(this.price, {super.key, this.suffix});

  final int price;
  final String? suffix;

  @override
  Widget build(BuildContext context) => Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Gap.xs,
        children: <Widget>[
          Coins(price, size: 20),
          if (suffix != null) Text(suffix!, style: kitSoft),
        ],
      );
}
