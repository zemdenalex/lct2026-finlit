import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../domain/world/contract.dart';
import '../world_catalog.dart';
import '../world_state.dart';
import 'shop_kit.dart';

/// Уровень еды, выбранный в этом мире.
///
/// 🟡 Обход дыры в контракте: [ResourceSnapshot] не отдаёт текущую еду, а
/// превью счёта при смене еды без неё не посчитать. Помним выбор экрана,
/// привязанный к объекту мира: сброс мира — снова простая еда.
final Expando<String> _foodOf = Expando<String>('food');

String chosenFood(World w) => _foodOf[w] ?? defaultFoodId;

/// S4 — магазин: еда недели (НУЖНО), «Хочу» (перекус, вещи для комнаты),
/// одежда (`docs/game/shop-purchases.md`).
///
/// 🔴 До каждой покупки ребёнок видит цену, конверт, что даёт и счёт недели
/// «сейчас → потом». Отказ мира — карточка с причиной и следующим шагом.
class WorldShopScreen extends StatefulWidget {
  const WorldShopScreen({super.key});

  @override
  State<WorldShopScreen> createState() => _WorldShopScreenState();
}

class _WorldShopScreenState extends State<WorldShopScreen> {
  WorldResult? _last;

  WorldState get _state => context.read<WorldState>();

  Future<void> _chooseFood(CatalogEntry food) async {
    final WorldState st = _state;
    final ResourceSnapshot s = st.snapshot;
    final CatalogEntry? cur = catalogEntry(chosenFood(st.world));
    final int now = s.weeklyBill;
    final int after = now - (cur?.price ?? 0) + food.price;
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
    if (r.ok) _foodOf[st.world] = food.id;
    setState(() => _last = r);
  }

  Future<void> _buy(CatalogEntry e) async {
    final WorldState st = _state;
    if (!await confirmBuy(context, st.snapshot, e) || !mounted) return;
    final WorldResult r = st.act((World w) => w.buy(e.id));
    setState(() => _last = r);
  }

  Widget _list(List<Widget> children) => ListView(
        padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.lg),
        children: children,
      );

  Widget _foodTab(WorldState st) {
    final ResourceSnapshot s = st.snapshot;
    final String cur = chosenFood(st.world);
    return _list(<Widget>[
      const Row(children: <Widget>[
        PayFromTag(PayFrom.need),
        SizedBox(width: Gap.sm),
        Flexible(child: Text('обязательная трата', style: kitSoft)),
      ]),
      const SizedBox(height: Gap.xs),
      Text('Еда — часть счёта недели. Сейчас счёт недели: ${s.weeklyBill}.',
          style: kitText),
      const SizedBox(height: Gap.sm),
      for (final CatalogEntry f in catalogSection(CatalogSection.food))
        _Card(
          key: ValueKey<String>('card:${f.id}'),
          entry: f,
          priceSuffix: 'в неделю',
          mark: f.id == cur
              ? const MarkLine(Icons.check_circle_rounded, 'Выбрано')
              : null,
          action: f.id == cur
              ? null
              : OutlinedButton(
                  key: ValueKey<String>('food:${f.id}'),
                  style: OutlinedButton.styleFrom(minimumSize: kitButton),
                  onPressed: () => _chooseFood(f),
                  child: const Text('Выбрать'),
                ),
        ),
    ]);
  }

  Widget _itemsTab(
          ResourceSnapshot s, List<CatalogEntry> items, String intro) =>
      _list(<Widget>[
        Row(children: <Widget>[
          const PayFromTag(PayFrom.want),
          const SizedBox(width: Gap.sm),
          Flexible(child: Text(intro, style: kitSoft)),
        ]),
        const SizedBox(height: Gap.xs),
        Text('В ХОЧУ ${s.want}, в заработке ${s.free}.', style: kitText),
        const SizedBox(height: Gap.sm),
        for (final CatalogEntry e in items)
          _Card(
            key: ValueKey<String>('card:${e.id}'),
            entry: e,
            mark: s.owned.contains(e.id)
                ? const MarkLine(Icons.home_rounded, 'Уже есть у Финни')
                : null,
            action: s.owned.contains(e.id)
                ? null
                : FilledButton(
                    key: ValueKey<String>('buy:${e.id}'),
                    style: FilledButton.styleFrom(minimumSize: kitButton),
                    onPressed: () => _buy(e),
                    child: const Text('Купить'),
                  ),
          ),
      ]);

  @override
  Widget build(BuildContext context) {
    final WorldState st = context.watch<WorldState>();
    final ResourceSnapshot s = st.snapshot;
    return DefaultTabController(
      length: 3,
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
        header: const Material(
          color: AppColors.surface,
          child: TabBar(
            labelStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            tabs: <Widget>[
              Tab(
                  key: ValueKey<String>('tab:food'),
                  icon: Icon(Icons.restaurant_rounded),
                  text: 'Еда'),
              Tab(
                  key: ValueKey<String>('tab:want'),
                  icon: Icon(Icons.favorite_rounded),
                  text: 'Хочу'),
              Tab(
                  key: ValueKey<String>('tab:clothes'),
                  icon: Icon(Icons.checkroom_rounded),
                  text: 'Одежда'),
            ],
          ),
        ),
        body: TabBarView(
          children: <Widget>[
            _foodTab(st),
            _itemsTab(
              s,
              <CatalogEntry>[
                ...catalogSection(CatalogSection.snack),
                ...catalogSection(CatalogSection.decor),
              ],
              'необязательно: перекус и вещи для комнаты',
            ),
            _itemsTab(s, catalogSection(CatalogSection.clothes),
                'необязательно: радость от обновки угасает за 3 недели'),
          ],
        ),
      ),
    );
  }
}

/// Карточка позиции: название, цена, что даёт, отметка или кнопка.
class _Card extends StatelessWidget {
  const _Card({
    super.key,
    required this.entry,
    this.priceSuffix,
    this.mark,
    this.action,
  });

  final CatalogEntry entry;
  final String? priceSuffix;
  final Widget? mark;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Gap.sm),
        child: Panel(
          padding: const EdgeInsets.all(Gap.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: Gap.sm,
                runSpacing: Gap.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text(entry.title, style: kitTitle),
                  PriceLine(entry.price, suffix: priceSuffix),
                ],
              ),
              if (effectText(entry) case final String fx)
                Padding(
                  padding: const EdgeInsets.only(top: Gap.xs),
                  child: Text(fx, style: kitText),
                ),
              const SizedBox(height: Gap.xs),
              Wrap(
                spacing: Gap.sm,
                runSpacing: Gap.xs,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  if (mark != null) mark!,
                  if (action != null) action!,
                ],
              ),
            ],
          ),
        ),
      );
}
