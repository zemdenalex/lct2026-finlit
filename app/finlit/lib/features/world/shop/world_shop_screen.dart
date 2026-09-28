import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/art/asset_registry.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../domain/world/contract.dart';
import '../world_layout.dart';
import '../world_state.dart';
import '../pic_text.dart';
import 'shop_kit.dart';
import '../../../core/world_theme.dart';

/// S4 — магазин: еда недели (НУЖНО), «Хочу» (перекус, вещи для комнаты),
/// одежда (`docs/game/shop-purchases.md`).
///
/// 🔴 До каждой покупки ребёнок видит цену, конверт, что даёт и счёт недели
/// «сейчас → потом». Отказ мира — карточка с причиной и следующим шагом.
class WorldShopScreen extends StatefulWidget {
  const WorldShopScreen({super.key, this.initialTab = 0});

  /// Открытая вкладка: 0 — еда, 1 — «Хочу», 2 — одежда.
  final int initialTab;

  @override
  State<WorldShopScreen> createState() => _WorldShopScreenState();
}

class _WorldShopScreenState extends State<WorldShopScreen> {
  AssetRegistry? _reg;
  WorldResult? _last;

  WorldState get _state => context.read<WorldState>();

  @override
  void initState() {
    super.initState();
    AssetRegistry.load().then((AssetRegistry r) {
      if (mounted) setState(() => _reg = r);
    }, onError: (Object _) {});
  }

  Future<void> _chooseFood(WorldCatalogItem food) async {
    final WorldState st = _state;
    final ResourceSnapshot s = st.snapshot;
    final WorldCatalogItem? cur = chosenFood(st.world);
    final int now = s.weeklyBill;
    final int after = now - (cur?.weeklyCost ?? 0) + food.weeklyCost;
    final bool yes = await confirmAction(
      context,
      title: '${food.title} на неделю?',
      lines: <String>[
        'Цена: ${food.price} в неделю — из конверта НУЖНО, в конце недели.',
        if (effectText(food) case final String fx) fx,
      ],
      preview: BillPreview(now: now, after: after, when: 'с этой недели'),
      yes: 'Выбрать',
    );
    if (!yes || !mounted) return;
    final WorldResult r = st.act((World w) => w.chooseFood(food.id));
    if (r.ok) rememberFood(st.world, food.id);
    setState(() => _last = r);
  }

  Future<void> _buy(WorldCatalogItem e) async {
    final WorldState st = _state;
    if (!await confirmBuy(context, st.world, e) || !mounted) return;
    final WorldResult r = st.act((World w) => w.buy(e.id));
    setState(() => _last = r);
  }

  Widget _list(List<Widget> children) => ListView(
        padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.lg),
        children: children,
      );

  /// Строка над карточками: конверт, пояснение и сколько сейчас.
  Widget _intro(PayFrom from, String what, String now) => Padding(
        padding: const EdgeInsets.only(bottom: Gap.sm),
        child: Wrap(
          spacing: Gap.sm,
          runSpacing: Gap.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            PayFromTag(from),
            Text(what, style: kitSoft),
            Text(now, style: kitText),
          ],
        ),
      );

  /// Отказ этапа недели — один раз над карточками.
  Widget? _phaseNote(BlockReason? b) => isPhaseBlock(b)
      ? Padding(
          key: const ValueKey<String>('shop:phase'),
          padding: const EdgeInsets.only(bottom: Gap.sm),
          child: BlockNote(b!),
        )
      : null;

  Widget _foodTab(World w) {
    final ResourceSnapshot s = w.snapshot;
    final String? cur = chosenFood(w)?.id;
    final List<WorldCatalogItem> foods =
        catalogOf(w, WorldCatalogCategory.food);
    final Widget? phase = foods.isEmpty
        ? null
        : _phaseNote(w.canDo(WorldAction.chooseFood, id: foods.first.id));
    return _list(<Widget>[
      _intro(PayFrom.need, 'обязательная трата',
          'Еда — часть счёта недели. Сейчас счёт недели: ${s.weeklyBill}.'),
      if (phase != null) phase,
      CardGrid(children: <Widget>[
        for (final WorldCatalogItem f in foods)
          _foodCard(w, f, selected: f.id == cur),
      ]),
    ]);
  }

  Widget _foodCard(World w, WorldCatalogItem f, {required bool selected}) {
    final BlockReason? block =
        selected ? null : w.canDo(WorldAction.chooseFood, id: f.id);
    return _Card(
      key: ValueKey<String>('card:${f.id}'),
      entry: f,
      picture: _reg?.item(f.id),
      priceSuffix: 'в неделю',
      block: isPhaseBlock(block) ? null : block,
      mark: selected
          ? const MarkLine(Icons.check_circle_rounded, 'Выбрано')
          : null,
      action: selected
          ? null
          : OutlinedButton(
              key: ValueKey<String>('food:${f.id}'),
              style: OutlinedButton.styleFrom(minimumSize: kitButton),
              onPressed: block == null ? () => _chooseFood(f) : null,
              child: const Text('Выбрать'),
            ),
    );
  }

  Widget _itemsTab(World w, List<WorldCatalogItem> items, String intro) {
    final ResourceSnapshot s = w.snapshot;
    final Widget? phase = items.isEmpty
        ? null
        : _phaseNote(w.canDo(WorldAction.buy, id: items.first.id));
    return _list(<Widget>[
      _intro(PayFrom.want, intro, 'В ХОЧУ ${s.want}, в заработке ${s.free}.'),
      if (phase != null) phase,
      CardGrid(children: <Widget>[
        for (final WorldCatalogItem e in items) _itemCard(w, e),
      ]),
    ]);
  }

  Widget _itemCard(World w, WorldCatalogItem e) {
    final bool owned = w.snapshot.owned.contains(e.id);
    final BlockReason? block =
        owned ? null : w.canDo(WorldAction.buy, id: e.id);
    return _Card(
      key: ValueKey<String>('card:${e.id}'),
      entry: e,
      picture: _reg?.item(e.id),
      block: isPhaseBlock(block) ? null : block,
      locked: requirementMet(w, e) ? null : e.requiresText,
      mark:
          owned ? const MarkLine(Icons.home_rounded, 'Уже есть у Финни') : null,
      action: owned
          ? null
          // Тихая кнопка: у каждой карточки своя «Купить», а золото на экране
          // одно — главное действие (docs/design-system.md, принцип 6).
          : OutlinedButton(
              key: ValueKey<String>('buy:${e.id}'),
              style: OutlinedButton.styleFrom(minimumSize: kitButton),
              onPressed: block == null ? () => _buy(e) : null,
              child: const Text('Купить'),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final WorldState st = context.watch<WorldState>();
    // Каталог и запреты читаются заново при каждой перерисовке: мир живой.
    final World w = st.world;
    final ResourceSnapshot s = st.snapshot;
    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialTab,
      child: WorldPage(
        id: 'shop',
        title: 'Магазин',
        snapshot: s,
        helpTitle: 'Магазин',
        result: _last,
        help: 'Еда — обязательная трата: её оплачивает конверт НУЖНО в конце '
            'недели. Чем вкуснее еда, тем больше 😊 и ⚡ на следующую неделю, '
            'но и счёт больше.\n\n'
            '«Хочу» и одежда — необязательные покупки: платим из ХОЧУ, потом '
            'из заработка. Перед покупкой видно цену, что она даёт и каким '
            'будет счёт недели.\n\n'
            'Не хватает монет — ничего не спишется, Финни подскажет, что '
            'можно сделать.',
        header: Material(
          color: WorldLayout.isLandscape(context)
              ? Colors.transparent
              : WorldColors.panel,
          child: TabBar(
            labelPadding: WorldLayout.isLandscape(context)
                ? const EdgeInsets.symmetric(horizontal: Gap.xs)
                : null,
            labelStyle:
                const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            tabs: <Widget>[
              kitTab(context,
                  key: const ValueKey<String>('tab:food'),
                  icon: Icons.restaurant_rounded,
                  text: 'Еда'),
              kitTab(context,
                  key: const ValueKey<String>('tab:want'),
                  icon: Icons.favorite_rounded,
                  text: 'Хочу'),
              kitTab(context,
                  key: const ValueKey<String>('tab:clothes'),
                  icon: Icons.checkroom_rounded,
                  text: 'Одежда'),
            ],
          ),
        ),
        body: TabBarView(
          children: <Widget>[
            _foodTab(w),
            _itemsTab(
              w,
              <WorldCatalogItem>[
                ...catalogOf(w, WorldCatalogCategory.snack),
                ...catalogOf(w, WorldCatalogCategory.decor),
              ],
              'необязательно: перекус и вещи для комнаты',
            ),
            _itemsTab(w, catalogOf(w, WorldCatalogCategory.clothes),
                'необязательно: радость от обновки со временем угасает'),
          ],
        ),
      ),
    );
  }
}

/// Карточка позиции: картинка, название, цена, что даёт, отметка или кнопка.
class _Card extends StatelessWidget {
  const _Card({
    super.key,
    required this.entry,
    this.picture,
    this.priceSuffix,
    this.block,
    this.locked,
    this.mark,
    this.action,
  });

  final WorldCatalogItem entry;

  /// Картинка из реестра; нет арта — карточка без неё, как раньше.
  final String? picture;
  final String? priceSuffix;

  /// Почему кнопка погашена — текст мира ([World.canDo]).
  final BlockReason? block;

  /// Чего не хватает, чтобы открылось ([WorldCatalogItem.requiresText]).
  final String? locked;
  final Widget? mark;
  final Widget? action;

  /// Название и цена. В портрете картинка слева от них; в альбомной — в
  /// ряду кнопки ([_picture]): узкая колонка сетки не переносит название,
  /// и карточка не растёт в высоту, которой на экране 360 dp мало.
  Widget _head(BuildContext context) {
    final Widget text = Wrap(
      spacing: Gap.sm,
      runSpacing: Gap.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        Text(entry.title, style: kitTitle),
        PriceLine(entry.price, suffix: priceSuffix),
      ],
    );
    if (picture == null || WorldLayout.isLandscape(context)) return text;
    return Row(
      children: <Widget>[
        _picture(context)!,
        const SizedBox(width: Gap.sm),
        Expanded(child: text),
      ],
    );
  }

  Widget? _picture(BuildContext context) {
    final String? p = picture;
    if (p == null) return null;
    final Size box = itemPictureBox(context);
    return ItemPicture(p,
        key: ValueKey<String>('picture:${entry.id}'),
        width: box.width,
        height: box.height);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Gap.sm),
        child: Panel(
          padding: const EdgeInsets.all(Gap.sm),
          // В сетке карточки ряда одной высоты: описание сверху, кнопка —
          // по низу карточки.
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _head(context),
                  if (effectText(entry) case final String fx)
                    Padding(
                      padding: const EdgeInsets.only(top: Gap.xs),
                      child: PicText(fx, style: kitBody(context)),
                    ),
                  if (locked != null)
                    Padding(
                      padding: const EdgeInsets.only(top: Gap.xs),
                      child: MarkLine(Icons.lock_rounded, locked!,
                          color: WorldColors.textSoft),
                    ),
                  if (block != null)
                    Padding(
                      key: ValueKey<String>('block:${entry.id}'),
                      padding: const EdgeInsets.only(top: Gap.xs),
                      child: BlockNote(block!),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: Gap.xs),
                child: Wrap(
                  spacing: Gap.sm,
                  runSpacing: Gap.xs,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    if (mark != null) mark!,
                    if (action != null) action!,
                    if (WorldLayout.isLandscape(context))
                      if (_picture(context) case final Widget pic) pic,
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
