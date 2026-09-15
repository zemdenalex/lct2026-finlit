import '../../domain/ledger/ledger_entry.dart';
import '../../domain/models/envelope.dart';

/// Вопрос, который взрослому предлагается задать ребёнку.
///
/// 🔴 Главное отличие нашего раздела для взрослого. ТЗ §2.5.12.2 требует
/// показать цели, пройденные темы и прогресс **без негативных оценок
/// ребёнка** — то есть раздел не может отвечать на вопрос «как он учится».
/// Зато Единая рамка компетенций для 7–11 лет прямо требует использования
/// приложения «при участии значимого взрослого»: значит, раздел должен
/// отвечать на вопрос «о чём с ним поговорить».
///
/// Поэтому вопрос состоит из двух частей: [about] — что на самом деле
/// произошло в игре на этой неделе, [ask] — что спросить. Без первой части
/// взрослый спрашивает вслепую, и разговор не случается.
class ParentQuestion {
  const ParentQuestion({required this.about, required this.ask});

  /// Что произошло. Факт из журнала, без оценки.
  final String about;

  /// Что спросить. Открытый вопрос — не «правильно ли он сделал».
  final String ask;
}

/// Подбор вопросов по журналу последней игровой недели.
///
/// Здесь нет ни одной формулы: только сопоставление видов записей
/// ([LedgerKind]) с формулировками. Что произошло — решил домен.
abstract final class ParentQuestions {
  /// Максимум вопросов на экране. Три — потолок: список из десяти вопросов
  /// взрослый не задаст ни одного.
  static const int maxQuestions = 3;

  static const ParentQuestion _withdraw = ParentQuestion(
    about: 'На этой неделе Финни взял монетки из копилки.',
    ask: 'Спроси: на что не хватило и не жалко ли было брать из копилки?',
  );

  static const ParentQuestion _declined = ParentQuestion(
    about: 'Была покупка, на которую монеток не хватило.',
    ask: 'Спроси, чего не хватило и что он решил сделать дальше.',
  );

  static const ParentQuestion _deferred = ParentQuestion(
    about: 'Неожиданную трату решили перенести на следующую неделю.',
    ask: 'Спроси, почему решил перенести покупку и что будет на той неделе.',
  );

  static const ParentQuestion _unexpectedPaid = ParentQuestion(
    about: 'Случилась неожиданная трата, и её оплатили.',
    ask: 'Спроси, из какого конверта взял монетки и почему именно оттуда.',
  );

  static const ParentQuestion _wantPurchase = ParentQuestion(
    about: 'Была покупка из конверта «Хочу».',
    ask: 'Спроси, чему он обрадовался больше всего и что купил бы в '
        'следующий раз.',
  );

  static const ParentQuestion _needPurchase = ParentQuestion(
    about: 'Были покупки из конверта «Нужное».',
    ask: 'Спроси, почему еда и вода идут раньше игрушек.',
  );

  static const ParentQuestion _task = ParentQuestion(
    about: 'За неделю выполнено задание, и за него пришли монетки.',
    ask: 'Спроси, какое задание было интересным и что он из него понял.',
  );

  static const ParentQuestion _deposit = ParentQuestion(
    about: 'В копилку на этой неделе ушли монетки.',
    ask: 'Спроси, на что копит и сколько ещё осталось отложить.',
  );

  static const ParentQuestion _plan = ParentQuestion(
    about: 'Монетки разложены по трём конвертам на неделю вперёд.',
    ask: 'Спроси, почему он разложил их именно так.',
  );

  /// Общие вопросы — когда на неделе не случилось ничего особенного
  /// или неделя ещё не началась.
  static const ParentQuestion goalQuestion = ParentQuestion(
    about: 'Пока на неделе не произошло ничего необычного.',
    ask: 'Спроси, на что Финни копит сейчас и сколько ещё нужно отложить.',
  );

  static const ParentQuestion _choiceQuestion = ParentQuestion(
    about: 'Каждую неделю в игре три решения: на нужное, на желаемое и '
        'отложить.',
    ask: 'Спроси, какое решение на этой неделе было самым трудным.',
  );

  /// Вопросы по записям одной игровой недели.
  ///
  /// Порядок важен: сверху то, что говорит о выборе между «сейчас» и
  /// «потом», — именно этот выбор ребёнок обсуждает со взрослым тяжелее
  /// всего и полезнее всего.
  static List<ParentQuestion> from(List<LedgerEntry> week) {
    final Set<LedgerKind> kinds =
        week.map((LedgerEntry e) => e.kind).toSet();

    bool bought(Envelope envelope) => week.any((LedgerEntry e) =>
        e.kind == LedgerKind.purchase && e.envelope == envelope);

    final List<ParentQuestion> out = <ParentQuestion>[];
    void add({required bool when, required ParentQuestion question}) {
      if (when && out.length < maxQuestions) out.add(question);
    }

    add(when: kinds.contains(LedgerKind.savingsWithdraw), question: _withdraw);
    add(when: kinds.contains(LedgerKind.purchaseDeclined), question: _declined);
    add(
      when: kinds.contains(LedgerKind.unexpectedDeferred),
      question: _deferred,
    );
    add(
      when: kinds.contains(LedgerKind.unexpectedCost),
      question: _unexpectedPaid,
    );
    add(when: bought(Envelope.wants), question: _wantPurchase);
    add(when: kinds.contains(LedgerKind.taskReward), question: _task);
    add(when: bought(Envelope.needs), question: _needPurchase);
    add(when: kinds.contains(LedgerKind.savingsDeposit), question: _deposit);
    add(when: kinds.contains(LedgerKind.planConfirmed), question: _plan);

    // Меньше двух вопросов — это пустой экран, ради которого взрослый
    // сюда больше не зайдёт. Добиваем общими, но честно подписанными.
    for (final ParentQuestion q in <ParentQuestion>[
      goalQuestion,
      _choiceQuestion,
    ]) {
      if (out.length >= 2) break;
      if (!out.contains(q)) out.add(q);
    }
    return out;
  }
}
