import 'package:flutter/material.dart';

import '../../../../core/feel.dart';
import '../../../../core/theme.dart';
import '../../pic_text.dart';
import '../../world_layout.dart';
import '../mini_games.dart';
import '../../../../core/world_theme.dart';

/// Продавец-консультант: цены по полкам, затем товар под покупателя
/// (`docs/game/job-consultant.md`).
///
/// 🟡 Наборы — копия `content/jobs.json → jobs.consultant.sets`, пока контент
/// работ не приходит в приложение через домен. Порядок полок — по `price`.
const List<String> consultantTierLabels = <String>[
  'Дешевле',
  'Средняя цена',
  'Дороже',
];

@immutable
class ConsultantItem {
  const ConsultantItem(this.id, this.name, this.traits, this.price, this.why);

  final String id;
  final String name;
  final List<String> traits;
  final int price;
  final String why;
}

@immutable
class ConsultantCustomer {
  const ConsultantCustomer({
    required this.line,
    required this.budget,
    required this.bestFit,
    required this.feedbackFit,
    required this.feedbackCheaper,
    required this.feedbackPricier,
  });

  final String line;
  final int budget;
  final String bestFit;
  final String feedbackFit;
  final String feedbackCheaper;
  final String feedbackPricier;
}

@immutable
class ConsultantSet {
  const ConsultantSet(this.id, this.category, this.items, this.customer);

  final String id;
  final String category;
  final List<ConsultantItem> items;
  final ConsultantCustomer customer;

  /// Полка товара: место по цене (0 — дешевле всех).
  int tierOf(ConsultantItem item) =>
      items.where((ConsultantItem o) => o.price < item.price).length;

  ConsultantItem get best =>
      items.firstWhere((ConsultantItem i) => i.id == customer.bestFit);
}

const List<ConsultantSet> consultantSets = <ConsultantSet>[
  ConsultantSet(
    'backpacks',
    'Рюкзаки',
    <ConsultantItem>[
      ConsultantItem(
          'bp_1',
          'Рюкзак «Лёгкий»',
          <String>['Тонкая ткань', '1 отделение'],
          15,
          'Одно отделение и тонкая ткань — материала и работы меньше всего.'),
      ConsultantItem(
          'bp_2',
          'Рюкзак «Школьный»',
          <String>['Плотная ткань', '2 отделения', 'Светоотражатели'],
          28,
          'Ткань плотнее, отделений больше, есть светоотражатели — поэтому '
              'дороже.'),
      ConsultantItem(
          'bp_3',
          'Рюкзак «Поход»',
          <String>['Непромокаемый', '3 отделения', 'Жёсткая спинка'],
          45,
          'Непромокаемая ткань и жёсткая спинка стоят дороже всего.'),
    ],
    ConsultantCustomer(
      line: 'Мне в школу: чтобы учебники отдельно от пенала и было видно на '
          'дороге вечером. Есть 30 монет.',
      budget: 30,
      bestFit: 'bp_2',
      feedbackFit: 'Точно! Два отделения и светоотражатели — ровно то, что '
          'просили, и в 30 монет влезает.',
      feedbackCheaper: 'Этот дешевле, но в нём одно отделение — учебники и '
          'пенал будут вместе.',
      feedbackPricier: 'Походный классный, но он дороже 30 монет, а '
          'непромокаемость в школу не просили.',
    ),
  ),
  ConsultantSet(
    'headphones',
    'Наушники',
    <ConsultantItem>[
      ConsultantItem(
          'hp_1',
          'Наушники 1',
          <String>['Проводные', 'Регулировка громкости'],
          12,
          'Проводные — самые простые, батарейки внутри нет.'),
      ConsultantItem(
          'hp_2',
          'Наушники 2',
          <String>['Беспроводные', 'Работают 10 часов'],
          24,
          'Без провода: внутри батарея и блютус, поэтому вдвое дороже.'),
      ConsultantItem(
          'hp_3',
          'Наушники 3',
          <String>['25 часов', 'Защита от дождя', 'Снижение шума'],
          38,
          'Долгая батарея, защита от дождя и шумоподавление — много функций.'),
    ],
    ConsultantCustomer(
      line: 'Хочу слушать музыку по дороге в школу, чтобы провод не путался. '
          'Есть 30 монет.',
      budget: 30,
      bestFit: 'hp_2',
      feedbackFit: 'Да! Без провода, до школы и обратно батареи хватит с '
          'запасом, и в бюджет влезает.',
      feedbackCheaper: 'Эти дешевле, но с проводом — а покупатель как раз не '
          'хотел провод.',
      feedbackPricier: 'Эти лучше по функциям, но стоят 38 — больше, чем есть '
          'у покупателя.',
    ),
  ),
  ConsultantSet(
    'art_sets',
    'Наборы для рисования',
    <ConsultantItem>[
      ConsultantItem(
          'art_1',
          'Карандаши',
          <String>['12 карандашей', 'В пакете'],
          8,
          'Мало предметов и простая упаковка.'),
      ConsultantItem(
          'art_2',
          'Набор «Художник»',
          <String>['24 карандаша', '12 фломастеров', 'Картонная коробка'],
          20,
          'Предметов втрое больше, и есть фломастеры.'),
      ConsultantItem(
          'art_3',
          'Кейс «Мастер»',
          <String>['72 предмета', 'Деревянный кейс'],
          50,
          'Очень много предметов и дорогая деревянная упаковка.'),
    ],
    ConsultantCustomer(
      line: 'Ищу подарок младшему брату: чтобы были и карандаши, и '
          'фломастеры. Есть 25 монет.',
      budget: 25,
      bestFit: 'art_2',
      feedbackFit: 'Отлично: и карандаши, и фломастеры, и ещё 5 монет '
          'останется.',
      feedbackCheaper: 'Тут только карандаши — фломастеров брату не будет.',
      feedbackPricier: 'Кейс роскошный, но 50 монет — вдвое больше бюджета. '
          'Малышу 72 предмета ни к чему.',
    ),
  ),
  ConsultantSet(
    'bottles',
    'Бутылки для воды',
    <ConsultantItem>[
      ConsultantItem(
          'bt_1',
          'Бутылка «Простая»',
          <String>['Пластик', 'Обычная крышка'],
          6,
          'Простой пластик и обычная крышка.'),
      ConsultantItem(
          'bt_2',
          'Непроливайка',
          <String>['Прочный пластик', 'Клапан — не протекает'],
          14,
          'Клапан не даёт воде пролиться — за это и доплата.'),
      ConsultantItem(
          'bt_3',
          'Термобутылка',
          <String>['Металл', 'Держит тепло 12 часов'],
          30,
          'Металл и двойные стенки держат температуру — это самое дорогое.'),
    ],
    ConsultantCustomer(
      line: 'Нужна бутылка на тренировку, чтобы не пролилась в сумке. Есть '
          '20 монет.',
      budget: 20,
      bestFit: 'bt_2',
      feedbackFit: 'В точку: не протечёт в сумке и стоит 14 из 20.',
      feedbackCheaper: 'Эта дешёвая, но с обычной крышкой может пролиться в '
          'сумке.',
      feedbackPricier: 'Термобутылка держит тепло, а на тренировку это не '
          'нужно — и она дороже бюджета.',
    ),
  ),
];

const String consultantHelp = 'В магазине перепутались ценники. Сначала '
    'разложи товары по полкам: «Дешевле», «Средняя цена», «Дороже» — и '
    'проверь сканером. Потом покупатель скажет, что ему нужно и сколько у '
    'него денег: выбери подходящий товар. Дороже — не значит лучше. '
    'Ошибка не уменьшает оплату.';

/// Набор смены [round] — по кругу.
ConsultantSet consultantSetFor(int round) =>
    consultantSets[round % consultantSets.length];

/// Порядок показа товаров: не по цене, иначе полки угадываются сами.
const List<List<int>> _orders = <List<int>>[
  <int>[1, 2, 0],
  <int>[2, 0, 1],
  <int>[0, 2, 1],
  <int>[2, 1, 0],
];

Widget buildConsultantGame(BuildContext context, MiniGameArgs args) =>
    ConsultantGame(round: args.round, onDone: args.onDone);

class ConsultantGame extends StatefulWidget {
  const ConsultantGame({super.key, this.round = 0, required this.onDone});

  final int round;
  final MiniGameDone onDone;

  @override
  State<ConsultantGame> createState() => _ConsultantGameState();
}

class _ConsultantGameState extends State<ConsultantGame> {
  late final ConsultantSet _set = consultantSetFor(widget.round);
  late final List<ConsultantItem> _shown = <ConsultantItem>[
    for (final int i in _orders[widget.round % _orders.length]) _set.items[i],
  ];

  final Map<String, int> _shelf = <String, int>{};

  /// Товары, которые сканер нашёл не на своей полке.
  final Set<String> _wrong = <String>{};
  bool _scanned = false;
  bool _sorted = false;
  String? _picked;
  int _mistakes = 0;

  bool get _pickedRight => _picked == _set.customer.bestFit;

  void _put(ConsultantItem item, int tier) => setState(() {
        _shelf[item.id] = tier;
        _wrong.remove(item.id);
      });

  void _scan() {
    setState(() {
      _scanned = true;
      _wrong
        ..clear()
        ..addAll(<String>[
          for (final ConsultantItem i in _set.items)
            if (_shelf[i.id] != _set.tierOf(i)) i.id,
        ]);
      _mistakes += _wrong.length;
      if (_wrong.isEmpty) _sorted = true;
    });
    if (_wrong.isEmpty) context.cue(Cue.done);
  }

  void _pick(ConsultantItem item) {
    if (_pickedRight) return;
    setState(() {
      _picked = item.id;
      if (!_pickedRight) _mistakes++;
    });
    if (_pickedRight) context.cue(Cue.done);
  }

  double get _score => (1 - 0.25 * _mistakes).clamp(0.0, 1.0);

  String get _pickFeedback {
    final ConsultantCustomer c = _set.customer;
    if (_pickedRight) return c.feedbackFit;
    final ConsultantItem p =
        _set.items.firstWhere((ConsultantItem i) => i.id == _picked);
    return p.price < _set.best.price ? c.feedbackCheaper : c.feedbackPricier;
  }

  @override
  Widget build(BuildContext context) =>
      _sorted ? _buildPick(context) : _buildSort(context);

  Widget _buildSort(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final bool land = WorldLayout.isLandscape(context);
    final bool allPlaced = _shelf.length == _set.items.length;
    // Товар строкой (полки справа) — в альбомной при обычном шрифте; при
    // крупном полкам нужна вся ширина, и они встают под сведения.
    final bool row = land && MediaQuery.textScalerOf(context).scale(1) < 1.15;
    final Widget intro = Text(
        '${_set.category}: ценники перепутались. Разложи по полкам — '
        'от дешёвого к дорогому.',
        style: gameText(context));
    Widget shelves(ConsultantItem item) => Wrap(
          spacing: Gap.xs,
          runSpacing: Gap.xs,
          children: <Widget>[
            for (int t = 0; t < consultantTierLabels.length; t++)
              ChoiceChip(
                key: ValueKey<String>('consultant:shelf:${item.id}:$t'),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                labelStyle: const TextStyle(fontSize: 16),
                label: Text(consultantTierLabels[t]),
                selected: _shelf[item.id] == t,
                onSelected: (_) => _put(item, t),
              ),
          ],
        );
    Widget why(ConsultantItem item) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Icon(Icons.info_rounded, color: WorldColors.wants),
            const SizedBox(width: Gap.xs),
            Expanded(
              child: Text(
                key: ValueKey<String>('consultant:why:${item.id}'),
                'Не та полка: здесь «${consultantTierLabels[_set.tierOf(item)]}». '
                '${item.why}',
                style: gameText(context),
              ),
            ),
          ],
        );
    final List<Widget> cards = <Widget>[
      for (final ConsultantItem item in _shown)
        Padding(
          padding: EdgeInsets.only(bottom: land ? Gap.xs : Gap.sm),
          child: _Card(
            color: _wrong.contains(item.id) ? WorldColors.wantsBg : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (row)
                  // Альбомная: товар строкой — сведения слева, полки справа.
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _ItemHead(
                            item: item, showPrice: _scanned, compact: true),
                      ),
                      const SizedBox(width: Gap.sm),
                      shelves(item),
                    ],
                  )
                else ...<Widget>[
                  _ItemHead(item: item, showPrice: _scanned, compact: land),
                  const SizedBox(height: Gap.xs),
                  shelves(item),
                ],
                if (_wrong.contains(item.id)) ...<Widget>[
                  const SizedBox(height: Gap.xs),
                  why(item),
                ],
              ],
            ),
          ),
        ),
    ];
    final Widget scan = FilledButton.icon(
      key: const ValueKey<String>('consultant:scan'),
      style: FilledButton.styleFrom(
          minimumSize: Size.fromHeight(gameButtonHeight(context))),
      onPressed: allPlaced ? _scan : null,
      icon: const Icon(Icons.qr_code_scanner_rounded),
      label: Text(allPlaced
          ? 'Проверить сканером'
          : 'Разложи все товары, потом сканер'),
    );
    if (land) {
      // Товары прокручиваются, сканер всегда внизу на виду.
      return LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          final Widget list = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              intro,
              const SizedBox(height: Gap.xs),
              ...cards,
            ],
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (box.hasBoundedHeight)
                Expanded(child: SingleChildScrollView(child: list))
              else
                list,
              const SizedBox(height: Gap.xs),
              scan,
            ],
          );
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
            '${_set.category}: ценники перепутались. Разложи по полкам — '
            'от дешёвого к дорогому.',
            style: text.bodyLarge),
        const SizedBox(height: Gap.sm),
        ...cards,
        const SizedBox(height: Gap.sm),
        scan,
      ],
    );
  }

  Widget _buildPick(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final bool land = WorldLayout.isLandscape(context);
    final Widget sorted = _Card(
      color: WorldColors.needsBg,
      child: Row(
        children: <Widget>[
          const Icon(Icons.check_circle_rounded, color: WorldColors.needs),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Text('Все ценники на месте!', style: gameText(context)),
          ),
        ],
      ),
    );
    final Widget customer = _Card(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('🧑', style: TextStyle(fontSize: land ? 28 : 32)),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Text(
              key: const ValueKey<String>('consultant:customer'),
              '«${_set.customer.line}»',
              style: text.titleMedium,
            ),
          ),
        ],
      ),
    );
    final List<Widget> goods = <Widget>[
      Text('Что посоветуешь? Нажми на товар.', style: gameText(context)),
      const SizedBox(height: Gap.xs),
      for (final ConsultantItem item in _shown)
        Padding(
          padding: EdgeInsets.only(bottom: land ? Gap.xs : Gap.sm),
          child: _Card(
            key: ValueKey<String>('consultant:pick:${item.id}'),
            color: item.id == _picked
                ? (_pickedRight ? WorldColors.needsBg : WorldColors.wantsBg)
                : null,
            onTap: _pickedRight ? null : () => _pick(item),
            semantic: '${item.name}, ${item.price} монет. Выбрать',
            child: _ItemHead(item: item, showPrice: true, compact: land),
          ),
        ),
    ];
    final List<Widget> outcome = <Widget>[
      if (_picked != null)
        _Card(
          key: const ValueKey<String>('consultant:feedback'),
          color: _pickedRight ? WorldColors.needsBg : WorldColors.wantsBg,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(
                  _pickedRight
                      ? Icons.check_circle_rounded
                      : Icons.info_rounded,
                  color: _pickedRight ? WorldColors.needs : WorldColors.wants),
              const SizedBox(width: Gap.sm),
              Expanded(
                child: Text(
                  _pickedRight
                      ? _pickFeedback
                      : '$_pickFeedback Выбери другой.',
                  style: gameText(context),
                ),
              ),
            ],
          ),
        ),
      if (_pickedRight) ...<Widget>[
        SizedBox(height: land ? Gap.sm : Gap.md),
        FilledButton.icon(
          key: const ValueKey<String>('consultant:done'),
          style: FilledButton.styleFrom(
              minimumSize: Size.fromHeight(gameButtonHeight(context))),
          onPressed: () => widget.onDone(_score),
          icon: const Icon(Icons.flag_rounded),
          label: const Text('Закончить смену'),
        ),
      ],
    ];
    if (land) {
      // Альбомная: покупатель и ответ слева, товары справа.
      return GameSplit(panes: <GamePane>[
        GamePane(Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            sorted,
            const SizedBox(height: Gap.sm),
            customer,
            if (outcome.isNotEmpty) const SizedBox(height: Gap.sm),
            ...outcome,
          ],
        )),
        GamePane(Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: goods,
        )),
      ]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        sorted,
        const SizedBox(height: Gap.sm),
        customer,
        const SizedBox(height: Gap.sm),
        ...goods,
        ...outcome,
      ],
    );
  }
}

class _ItemHead extends StatelessWidget {
  const _ItemHead(
      {required this.item, required this.showPrice, this.compact = false});

  final ConsultantItem item;
  final bool showPrice;

  /// Альбомная: свойства одной строкой через «·».
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(child: Text(item.name, style: text.titleMedium)),
            const SizedBox(width: Gap.sm),
            PicText(showPrice ? '💰 ${item.price}' : '💰 ?',
                style: AppType.number(18, color: WorldColors.text)),
          ],
        ),
        if (compact)
          Text(item.traits.join(' · '), style: gameText(context))
        else
          for (final String t in item.traits)
            Text('• $t', style: text.bodyLarge),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    super.key,
    required this.child,
    this.color,
    this.onTap,
    this.semantic,
  });

  final Widget child;
  final Color? color;
  final VoidCallback? onTap;
  final String? semantic;

  @override
  Widget build(BuildContext context) {
    final BorderRadius radius = BorderRadius.circular(Radii.chip);
    Widget body = Padding(padding: const EdgeInsets.all(Gap.sm), child: child);
    if (onTap != null) {
      body = InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: TapSize.min),
          child: body,
        ),
      );
    }
    final Widget card = Material(
      color: color ?? WorldColors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
            color: onTap != null ? WorldColors.text : WorldColors.line,
            width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: body,
    );
    if (semantic == null) return card;
    return Semantics(button: onTap != null, label: semantic, child: card);
  }
}
