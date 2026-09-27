import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/art/asset_registry.dart';
import '../../../core/art/sprite_anim.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../domain/world/contract.dart';
import '../world_catalog.dart';
import '../world_layout.dart';
import '../world_state.dart';
import 'shop_kit.dart';

/// S5 — зоомагазин: питомцы как цели накопления (`docs/game/pets.md`).
///
/// На карточке: спрайт, цена, корм в неделю, что даёт. Выбор — на кого
/// копить и когда покупать. 🔴 Перед покупкой — счёт недели «сейчас → со
/// следующей недели» с кормом.
class PetShopScreen extends StatefulWidget {
  const PetShopScreen({super.key});

  @override
  State<PetShopScreen> createState() => _PetShopScreenState();
}

class _PetShopScreenState extends State<PetShopScreen> {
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

  void _choose(CatalogEntry e) {
    final WorldResult r = _state.act((World w) => w.chooseGoal(e.id));
    setState(() => _last = r);
  }

  Future<void> _buy(CatalogEntry e) async {
    final WorldState st = _state;
    if (!await confirmBuy(context, st.snapshot, e) || !mounted) return;
    final WorldResult r = st.act((World w) => w.buy(e.id));
    setState(() => _last = r);
  }

  @override
  Widget build(BuildContext context) {
    final WorldState st = context.watch<WorldState>();
    final ResourceSnapshot s = st.snapshot;
    return WorldPage(
      id: 'pets',
      title: 'Зоомагазин',
      snapshot: s,
      helpTitle: 'Зоомагазин',
      result: _last,
      help: 'Питомец — цель: на него копят в копилке (конверт ЦЕЛЬ) и '
          'покупают целиком, когда накоплено хватает.\n\n'
          '«Копить» — сделать питомца целью. «Купить» — забрать домой.\n\n'
          'Питомец радует Финни каждую неделю, но и ест: корм добавится к '
          'счёту недели со следующей недели. Питомцы не болеют и не уходят.',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.lg),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.sm),
            child: Wrap(
              spacing: Gap.sm,
              runSpacing: Gap.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                const PayFromTag(PayFrom.goal),
                const Text('копим в копилке', style: kitSoft),
                Text(
                    'В копилке ${s.goal}. Счёт недели сейчас: ${s.weeklyBill}.',
                    style: kitText),
              ],
            ),
          ),
          // Две колонки: у питомца две кнопки, им нужна ширина рядом.
          CardGrid(minCard: 240, maxColumns: 2, children: <Widget>[
            for (final CatalogEntry p in catalogSection(CatalogSection.pet))
              _PetCard(
                key: ValueKey<String>('card:${p.id}'),
                pet: p,
                snapshot: s,
                sprite: _reg?.pet(p.id),
                onChoose: () => _choose(p),
                onBuy: () => _buy(p),
              ),
          ]),
        ],
      ),
    );
  }
}

class _PetCard extends StatelessWidget {
  const _PetCard({
    super.key,
    required this.pet,
    required this.snapshot,
    required this.sprite,
    required this.onChoose,
    required this.onBuy,
  });

  final CatalogEntry pet;
  final ResourceSnapshot snapshot;
  final SpriteRef? sprite;
  final VoidCallback onChoose;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) {
    final ResourceSnapshot s = snapshot;
    final bool owned = s.owned.contains(pet.id);
    final bool active = s.activeGoalId == pet.id;
    final int left = (pet.price - s.goal).clamp(0, pet.price);
    final SpriteRef? ref = sprite;
    final bool land = WorldLayout.isLandscape(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.sm),
      child: Panel(
        padding: const EdgeInsets.all(Gap.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    SizedBox(
                      width: land ? 56 : 72,
                      height: land ? 48 : 64,
                      child: Center(
                        child: ref == null
                            ? const Icon(Icons.pets_rounded,
                                size: 40, color: AppColors.inkSoft)
                            : SpriteAnim(
                                sprite: ref,
                                tag: 'sleep',
                                height: land ? 48 : 64,
                                semanticLabel: pet.title,
                              ),
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(pet.title, style: kitTitle),
                          PriceLine(pet.price),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.xs),
                Text('🍽 Корм ${pet.weeklyCost} в неделю',
                    style: kitBody(context)),
                if (effectText(pet) case final String fx)
                  Text(fx, style: kitBody(context)),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: Gap.xs),
              child: owned
                  ? const MarkLine(Icons.home_rounded, 'Уже дома у Финни')
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        if (active)
                          const MarkLine(Icons.star_rounded, 'Копим на него',
                              color: AppColors.savings),
                        Text(
                          left == 0
                              ? 'Накоплено хватает — можно купить'
                              : 'Не хватает $left',
                          style: kitSoft,
                        ),
                        const SizedBox(height: Gap.xs),
                        Wrap(
                          spacing: Gap.sm,
                          runSpacing: Gap.xs,
                          children: <Widget>[
                            if (!active)
                              OutlinedButton.icon(
                                key: ValueKey<String>('goal:${pet.id}'),
                                style: OutlinedButton.styleFrom(
                                    minimumSize: kitButton),
                                onPressed: onChoose,
                                icon: const Icon(Icons.star_outline_rounded),
                                label: const Text('Копить'),
                              ),
                            FilledButton.icon(
                              key: ValueKey<String>('buy:${pet.id}'),
                              style: FilledButton.styleFrom(
                                  minimumSize: kitButton),
                              onPressed: onBuy,
                              icon: const Icon(Icons.shopping_bag_rounded),
                              label: const Text('Купить'),
                            ),
                          ],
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
