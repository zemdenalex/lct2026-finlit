import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../core/icons.dart';
import '../../core/theme.dart';
import '../../domain/content.dart';

/// Словарик (§2.5.11.2) — «короткий справочный раздел с объяснением
/// основных терминов».
///
/// 🔴 Термины, ещё не встреченные в игре, показаны приглушённо, но текст
/// открывается по тапу так же, как у остальных. Прятать знание от ребёнка
/// незачем: подпись «откроется, когда встретится в игре» объясняет, почему
/// карточка выглядит иначе, и не превращает справочник в награду.
class GlossaryScreen extends StatelessWidget {
  const GlossaryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppState app = context.watch<AppState>();
    if (!app.ready) {
      return const Scaffold(body: Center(child: Text('Словарик')));
    }
    final Set<String> unlocked = app.game.profile.unlockedTerms;
    // Встреченные — сверху, в прежнем порядке; невстреченные — группой
    // ниже. Вперемешку «замки» разрывали список знакомых слов.
    final List<GlossaryTerm> terms = <GlossaryTerm>[
      ...app.content.glossary.where((GlossaryTerm t) => unlocked.contains(t.id)),
      ...app.content.glossary
          .where((GlossaryTerm t) => !unlocked.contains(t.id)),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Словарик')),
      body: SafeArea(
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.xl),
          itemCount: terms.length,
          separatorBuilder: (_, __) => const SizedBox(height: Gap.sm),
          itemBuilder: (BuildContext context, int i) => _TermCard(
            term: terms[i],
            met: unlocked.contains(terms[i].id),
          ),
        ),
      ),
    );
  }
}

class _TermCard extends StatefulWidget {
  const _TermCard({required this.term, required this.met});

  final GlossaryTerm term;

  /// Термин уже встречался в игре.
  final bool met;

  @override
  State<_TermCard> createState() => _TermCardState();
}

class _TermCardState extends State<_TermCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final GlossaryTerm term = widget.term;
    final bool met = widget.met;
    return Card(
      child: Theme(
        // Убираем разделители ExpansionTile: карточка уже в рамке, и две
        // линии подряд читаются как две карточки.
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(
              horizontal: Gap.md, vertical: Gap.sm),
          childrenPadding:
              const EdgeInsets.fromLTRB(Gap.md, 0, Gap.md, Gap.md),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          // 🔴 Своя стрелка вместо системной: у ExpansionTile по умолчанию
          // Material-иконка, а их в продукте нет ни одной (см. icons.dart).
          trailing: Pictogram(_open ? Pic.caretUp : Pic.caretDown,
              size: 26, color: AppColors.primary),
          onExpansionChanged: (bool v) => setState(() => _open = v),
          // Иконка, а не только цвет (§3.6.5).
          leading: Pictogram(
            met ? Pic.dictionary : Pic.lock,
            size: 28,
            color: met ? AppColors.primary : AppColors.inkSoft,
          ),
          title: Text(
            term.term,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: met ? AppColors.ink : AppColors.inkSoft,
            ),
          ),
          subtitle: met
              ? null
              : const Text(
                  'откроется, когда встретится в игре',
                  style: TextStyle(fontSize: 16, color: AppColors.inkSoft),
                ),
          children: <Widget>[
            Text(
              term.text,
              style: const TextStyle(
                  fontSize: 17, height: 1.35, color: AppColors.ink),
            ),
          ],
        ),
      ),
    );
  }
}
