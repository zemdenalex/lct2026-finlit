---
id: "acceptance-tz"
title: "Приёмка: функциональные требования §2.5, минимум контента §2.6, сквозной сценарий (Приложение А)"
status: "🟢"
depends_on: []
related: ["acceptance-platform", "scope-29-09", "demo-mode", "open-questions"]
tz: []
content: []
code: ["keep: docs/matrica-trebovaniy.md (статусы ведутся там)"]
---

# Приёмка: §2.5, §2.6, Приложение А

## Что это

Таблица «пункт ТЗ → как проверить в приложении → узел». Статусы реализации **не здесь** — они
ведутся в `docs/matrica-trebovaniy.md` (там же правило: 🟢 только со ссылкой на экран, модуль или
тест). Требования в `§3` — [acceptance-platform](acceptance-platform.md).

## Правила

### §2.5 Функциональные требования

| Пункт | Как проверить | Узел |
|---|---|---|
| 2.5.1.1 | Первый запуск: шаг 2 онбординга называет три решения — нужное, хочу, отложить | [onboarding](onboarding.md) |
| 2.5.1.2 | Профиль без регистрации: ник и облик. Полей «имя», «телефон», «e-mail» нет | [onboarding](onboarding.md) |
| 2.5.1.3 | На любом экране «?» открывает подсказку этого экрана | [screens-other](screens-other.md) |
| 2.5.2.1 | S0 шаг 4: 9 обликов, превью меняется сразу | [finni-hero-look](finni-hero-look.md) |
| 2.5.2.2 | S0 шаг 4: поле имени Финни, после сохранения имя видно на главном | [finni-hero-look](finni-hero-look.md) |
| 2.5.3.1 | Главный без прокрутки на 360 dp: Финни, 💰 доступно, накоплено, цель, ⚡ и 😊, карточка «Сейчас» | [screen-home-room](screen-home-room.md) |
| 2.5.3.2 | С главного одним тапом: План · Задания (события + доска) · Покупки · Копилка · Прогресс · Взрослым | [screen-home-room](screen-home-room.md) |
| 2.5.4.1 | Только игровые монеты; реальных цен и рублей нет | [money-envelopes-wallet](money-envelopes-wallet.md) |
| 2.5.4.2 | Начало недели → +карманные; смена → +оплата | [week-loop](week-loop.md) |
| 2.5.4.3 | У каждой суммы в истории S12 источник и число; `ledger_is_the_only_source_test` зелёный | [state-model](state-model.md) |
| 2.5.5.1 | S3: три конверта, неделя без подтверждённого плана не начинается | [money-envelopes-wallet](money-envelopes-wallet.md) |
| 2.5.5.2 | S3: больше доступного нельзя, остаток числом | [screens-other](screens-other.md) |
| 2.5.5.3 | План меняется до «Подтвердить»; S11 — план / факт по конвертам | [screens-other](screens-other.md) |
| 2.5.5.4 | НУЖНО / ХОЧУ / ЦЕЛЬ; смысл в онбординге и справочнике | [money-envelopes-wallet](money-envelopes-wallet.md) |
| 2.5.6.1 | S4: еда (обязательное) и «Хочу» / одежда (необязательное) с ценами | [shop-purchases](shop-purchases.md) |
| 2.5.6.2 | Карточка товара: цена, конверт, влияние на ⚡ / 😊 — до покупки | [shop-purchases](shop-purchases.md) |
| 2.5.6.3 | Покупка → диалог → баланс меньше → строка в истории недели | [shop-purchases](shop-purchases.md) |
| 2.5.6.4 | Купить дороже, чем есть: списания нет, «Не хватает N» и варианты. Минуса нет ни в одном конверте | [bills-shortfall](bills-shortfall.md) |
| 2.5.7.1 | S9: ≥ 3 цели с ценой (питомцы, транспорт, дом) | [goals-savings](goals-savings.md) |
| 2.5.7.2 | S9 и главный: цена, накоплено, осталось | [goals-savings](goals-savings.md) |
| 2.5.7.3 | План кладёт в ЦЕЛЬ; ползунок после смены кладёт в ЦЕЛЬ | [goals-savings](goals-savings.md) |
| 2.5.7.4 | Срок = остаток / средний взнос за 3 недели; до первого взноса — объяснение | [goals-savings](goals-savings.md) |
| 2.5.7.5 | «Снять» → превью «было / станет» и новый срок → отдельное подтверждение | [goals-savings](goals-savings.md) |
| 2.5.8.1 | Платежи — консультант и кассир; планирование и сбережения — события | [events](events.md) |
| 2.5.8.2 | Событие меняет деньги, ⚡ или 😊 и влияет на следующие недели | [events](events.md) |
| 2.5.8.3 | После любого выбора в событии и любой проверки в мини-игре — объяснение | [jobs-board](jobs-board.md) |
| 2.5.8.4 | Числа в пределах `scale`; фразы 1–2 предложения (`russian_agreement_test`, ревью текстов) | [content-contract](content-contract.md) |
| 2.5.8.5 | Демо: «Показать все события» и «Открыть все профессии» | [demo-mode](demo-mode.md) |
| 2.5.9.1 | После действия анимация и число изменения 💰, накоплено, ⚡ / 😊 | [actions-living](actions-living.md) |
| 2.5.9.2 | `ActionResult`: что изменилось, почему, следующий шаг | [actions-living](actions-living.md) |
| 2.5.9.3 | Неоплаченный счёт или неверный ответ: объяснение и способ исправить | [bills-shortfall](bills-shortfall.md) |
| 2.5.9.4 | Диалог нехватки: смена, переложить, отказаться от покупки | [bills-shortfall](bills-shortfall.md) |
| 2.5.10.1 | 3 стадии Финни с разным обликом и окружением | [growth-stages](growth-stages.md) |
| 2.5.10.2 | Стадия от очков за несколько недель; за одну неделю до 3-й не дойти | [growth-stages](growth-stages.md) |
| 2.5.10.3 | Тап по Финни и S11: причина настроения одной фразой | [finni-hero-look](finni-hero-look.md) |
| 2.5.11.1 | S12: выполненные смены и события, прогресс цели, итог прошлой недели | [screens-other](screens-other.md) |
| 2.5.11.2 | S13: термины с объяснением | [screens-other](screens-other.md) |
| 2.5.12.1 | Раздел взрослого — только через барьер | [adult-section](adult-section.md) |
| 2.5.12.2 | Цели, темы, прогресс — без негативных слов (тест на словарь) | [adult-section](adult-section.md) |
| 2.5.12.3 | Правило бонуса на экране и в `docs/igrovaya-ekonomika.md` | [adult-section](adult-section.md) |
| 2.5.13.1 | Покупка, закрыть, открыть: баланс, цель, история, стадия те же | [state-model](state-model.md) |
| 2.5.13.2 | Демо: 5 недель подряд за несколько минут, затем сброс | [demo-mode](demo-mode.md) |
| 2.5.14.1 | Новое событие или уровень — JSON-файлом; `content_valid_test`; код не меняется | [content-contract](content-contract.md) |
| §2 (негатив) | Поиском: нет смерти, болезни, травмы; питомцы не уходят при неоплате | [bills-shortfall](bills-shortfall.md) |

### §2.6 Минимум контента (id в графе: `2.6.*`)

| Элемент | Проверка | Узел |
|---|---|---|
| `2.6.pet` Питомец ≥ 9 комбинаций | два профиля с разными обликами (3 цвета × 3 аксессуара) | [finni-hero-look](finni-hero-look.md) |
| `2.6.periods` Периоды ≥ 5 | демо: 5 недель подряд без ожидания | [demo-mode](demo-mode.md) |
| `2.6.tasks` Задания ≥ 6 по 3 темам | консультант + кассир (платежи), ≥ 4 события; у каждого верный и неверный вариант | [events](events.md) |
| `2.6.purchases` Покупки ≥ 8 двух типов | 3 уровня еды + корм (обязательные), ≥ 5 «Хочу» / одежда | [shop-purchases](shop-purchases.md) |
| `2.6.goals` Цели ≥ 3 | 5 питомцев, транспорт, дом: выбрать, пополнить, увидеть прогресс | [goals-savings](goals-savings.md) |
| `2.6.growth` Рост ≥ 3 стадии | «Дойти до 3-й стадии» в демо; объяснение на каждом переходе | [growth-stages](growth-stages.md) |

### Приложение А — сквозной сценарий (id: `A.1`–`A.12`)

| Шаг | Проверка | Узел |
|---|---|---|
| A.1 | Установка APK на телефон, онбординг: цель игры и три решения | [onboarding](onboarding.md) |
| A.2 | Профиль: только ник | [onboarding](onboarding.md) |
| A.3 | Облик Финни, настройка, имя | [onboarding](onboarding.md) |
| A.4 | Первые карманные; цель выбрана, на доске видны смены | [onboarding](onboarding.md) |
| A.5 | S3: раскладка по трём конвертам | [screens-other](screens-other.md) |
| A.6 | Смена консультанта → +оплата → объяснение → ползунок | [job-consultant](job-consultant.md) |
| A.7 | Еда и «Хочу»; попытка купить дороже, чем есть → «Не хватает» | [shop-purchases](shop-purchases.md) |
| A.8 | Выбор цели в S9, пополнение | [goals-savings](goals-savings.md) |
| A.9 | S11: баланс, план против факта, настроение с причиной | [screens-other](screens-other.md) |
| A.10 | «Спать» → новая неделя; после серии недель — новая стадия | [growth-stages](growth-stages.md) |
| A.11 | Закрыть и открыть: всё на месте | [state-model](state-model.md) |
| A.12 | Раздел взрослого → сброс тестового профиля | [adult-section](adult-section.md) |

## Не делать

- Не ставить статус здесь — только в `matrica-trebovaniy.md`, со ссылкой.

## Ссылки

- [acceptance-platform](acceptance-platform.md) · [scope-29-09](scope-29-09.md) · [demo-mode](demo-mode.md) · [open-questions](open-questions.md)
