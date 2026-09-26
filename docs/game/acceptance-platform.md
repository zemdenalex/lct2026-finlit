---
id: "acceptance-platform"
title: "Приёмка: программно-аппаратные требования §3"
status: "🟡"
depends_on: []
related: ["acceptance-tz", "code-map-keep-replace", "ui-sound-style", "state-model", "open-questions"]
tz: []
content: []
code: ["keep: docs/matrica-trebovaniy.md (статусы ведутся там)"]
---

# Приёмка: §3

## Что это

Как проверить каждое требование §3 ТЗ и в каком узле оно живёт. Статусы — в
`docs/matrica-trebovaniy.md`. Сборка, RuStore, лицензии — вне спеки игры
(`docs/sborka-i-dostavka.md`, `docs/karta-rustore.md`, `docs/licenzii.md`).

## Правила

| Пункт | Как проверить | Узел |
|---|---|---|
| 3.1.1 | `minSdk = 26` в `android/app/build.gradle.kts` (решение 15.09; в `origin/main` уже стоит 26, строка матрицы устарела) | [code-map-keep-replace](code-map-keep-replace.md) |
| 3.1.2 | Портрет, 360 dp: нет горизонтальной прокрутки и обрезанного текста (виджет-тесты 360 × 640) | [screens-other](screens-other.md) |
| 3.1.3 | Прогон на эмуляторе и на телефоне с ОЗУ ≥ 3 ГБ, модель в отчёте | [code-map-keep-replace](code-map-keep-replace.md) |
| 3.1.4 | `AndroidManifest.xml`: нет камеры, микрофона, геолокации, контактов, Bluetooth | [code-map-keep-replace](code-map-keep-replace.md) |
| 3.1.5 | Режим полёта: полный сценарий проходит; ни одного сетевого вызова | [state-model](state-model.md) |
| 3.2.1 | Flutter, одна кодовая база | [code-map-keep-replace](code-map-keep-replace.md) |
| 3.2.2 | Локальный JSON-файл (`data/storage.dart`) | [state-model](state-model.md) |
| 3.2.3 | Весь учебный контент в `assets/content/**.json`; строк контента в виджетах нет | [content-contract](content-contract.md) |
| 3.2.4 | Сервера нет — не применяется | [scope-29-09](scope-29-09.md) |
| 3.2.5 | ИИ и ML нет — не применяется | [scope-29-09](scope-29-09.md) |
| 3.3.1 | Подписанный release-APK (вне спеки игры: `docs/sborka-i-dostavka.md`) | [code-map-keep-replace](code-map-keep-replace.md) |
| 3.3.2 | Уникальный package name, версия в документации (вне спеки) | [code-map-keep-replace](code-map-keep-replace.md) |
| 3.3.3 | Готовность к RuStore без смены платформы (вне спеки) | [code-map-keep-replace](code-map-keep-replace.md) |
| 3.3.4 | Черновик карточки RuStore (вне спеки: `docs/karta-rustore.md`) | [code-map-keep-replace](code-map-keep-replace.md) |
| 3.3.5 | Для этой спеки: у каждого нового спрайта и звука — строка в `docs/licenzii.md` | [ui-sound-style](ui-sound-style.md) |
| 3.4.1 | `domain/` без Flutter (`layering_test`); контент в JSON; хранение в `data/`; UI в `features/` | [state-model](state-model.md) |
| 3.4.2 | CI зелёный: `dart format`, `flutter analyze`, `flutter test` | [code-map-keep-replace](code-map-keep-replace.md) |
| 3.4.3 | В git нет ключей и `key.properties` (`git check-ignore`) | [code-map-keep-replace](code-map-keep-replace.md) |
| 3.4.4 | Разрешений нет, кроме добавленных Flutter по умолчанию; каждое обосновано в `docs/zayavlenie-o-dannyh.md` | [code-map-keep-replace](code-map-keep-replace.md) |
| 3.4.5 | Холодный старт ≤ 5 с на телефоне (`tool/measure_startup.sh`); город ≥ 30 fps на 360 dp; отклик на тап ≤ 1 с | [screen-city-iso](screen-city-iso.md) |
| 3.4.6 | Приложение А без падений и тупиков: из каждого экрана «назад» и «что дальше» | [screens-other](screens-other.md) |
| 3.4.7 | Автотесты: формулы, state machine, лимит смен, ползунок, неоплаченные счета, отсутствие минуса, перезапуск | [state-model](state-model.md) |
| 3.5.1 | Без аккаунта; в профиле только ник и игровые данные | [onboarding](onboarding.md) |
| 3.5.2 | Нигде не спрашиваются реальные деньги, карты и доход семьи | [money-envelopes-wallet](money-envelopes-wallet.md) |
| 3.5.3 | Нет рекламы, покупок, случайной платной награды: автомат только «понарошку»; внешние ссылки только у взрослого | [slot-machine-sim](slot-machine-sim.md) |
| 3.5.4 | Ревью текстов: без стыда и страха; тест инварианта «никто не остаётся без еды, цена нехватки — 😊 и накопления» | [bills-shortfall](bills-shortfall.md) |
| 3.5.5 | Сброс и удаление профиля — в разделе взрослого | [adult-section](adult-section.md) |
| 3.6.1 | Фразы 1–2 предложения; термин открывается в справочнике тапом | [ui-sound-style](ui-sound-style.md) |
| 3.6.2 | На каждом экране карточка или подпись «что дальше» | [screens-other](screens-other.md) |
| 3.6.3 | Все цели касания ≥ 48 dp, включая здания города (`a11y_test`) | [ui-sound-style](ui-sound-style.md) |
| 3.6.4 | Текст ≥ 16 sp; при системном масштабе 1,3 ничего не обрезается | [ui-sound-style](ui-sound-style.md) |
| 3.6.5 | Ошибка, успех, категория, настроение — иконка + текст, а не только цвет | [ui-sound-style](ui-sound-style.md) |
| 3.6.6 | «Назад» всегда слева сверху; единый контраст темы | [ui-sound-style](ui-sound-style.md) |
| 3.6.7 | Звук и анимации выключаются; ничего важного только звуком | [ui-sound-style](ui-sound-style.md) |
| 3.6.8 | Сброс, снятие с цели, закрытие недели, покупка цели — с подтверждением | [screens-other](screens-other.md) |

Спека писала `3.3.1–3.3.5` одной строкой; здесь развёрнуто по пунктам.

## Не делать

- Не ставить статус здесь — только в `matrica-trebovaniy.md`, со ссылкой.

## Ссылки

- [acceptance-tz](acceptance-tz.md) · [code-map-keep-replace](code-map-keep-replace.md) · [ui-sound-style](ui-sound-style.md) · [state-model](state-model.md) · [open-questions](open-questions.md)
