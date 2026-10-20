# Питомец Финни

Игровое мобильное приложение о базовых финансовых навыках для детей 7–11 лет.
Хакатон **«Лидеры цифровой трансформации» 2026**, задача города **№6 от Департамента
финансов Москвы**.

Ребёнок помогает Финни жить самостоятельно в маленьком городе: каждую неделю раскладывает
стипендию по трём конвертам — **НУЖНО**, **ХОЧУ** и **ЦЕЛЬ**, — решает, работать ли сменами
или отдыхать, копит на питомца, транспорт или жильё. Приложение работает без сети, без
регистрации и без сбора персональных данных; всё хранится на устройстве.

| Комната Финни | Город | Копилка |
|---|---|---|
| ![Комната Финни](app/finlit/assets/store/world/02-room-port.png) | ![Город](app/finlit/assets/store/world/03-city-port.png) | ![Копилка](app/finlit/assets/store/world/05-piggy-port.png) |

Версия ⟦ЗАМЕР:version⟧: что изменилось после 0.1.3 — [01-readme.md](docs/sdacha/01-readme.md), раздел «Что нового».

## Документация для экспертов

Документация по §5 ТЗ — **[`docs/sdacha/`](docs/sdacha/)**, двенадцать файлов, по одному на
пункт §5. Начать с [01-readme.md](docs/sdacha/01-readme.md): назначение, состав репозитория,
быстрый запуск.

| № | Пункт §5 | Файл |
|---|---|---|
| 1 | README: назначение, состав, быстрый запуск | [01-readme.md](docs/sdacha/01-readme.md) |
| 2 | Окружение, версии, сборка релизного APK | [02-okruzhenie-i-sborka.md](docs/sdacha/02-okruzhenie-i-sborka.md) |
| 3 | Функциональная и компонентная архитектура | [03-arhitektura.md](docs/sdacha/03-arhitektura.md) |
| 4 | Структура данных профиля, экономики, заданий, прогресса | [04-struktura-dannyh.md](docs/sdacha/04-struktura-dannyh.md) |
| 5 | Матрица соответствия требованиям — со статусами, в том числе 🔴 и 🟡 | [05-matrica-trebovaniy.md](docs/sdacha/05-matrica-trebovaniy.md) |
| 6 | Формулы баланса, наград, состояния и роста | [06-formuly.md](docs/sdacha/06-formuly.md) |
| 7 | Карта образовательного контента | [07-obrazovatelnyy-kontent.md](docs/sdacha/07-obrazovatelnyy-kontent.md) |
| 8 | Обоснование UX/UI и доступность | [08-ux-ui.md](docs/sdacha/08-ux-ui.md) |
| 9 | Разрешения Android, данные, удаление профиля | [09-razresheniya-i-dannye.md](docs/sdacha/09-razresheniya-i-dannye.md) |
| 10 | Тест-кейсы и отчёт о проверке на устройстве | [10-testy-i-proverka.md](docs/sdacha/10-testy-i-proverka.md) |
| 11 | Известные ограничения и план развития | [11-ogranicheniya-i-plan.md](docs/sdacha/11-ogranicheniya-i-plan.md) |
| 12 | Сторонние библиотеки, шрифты, изображения, звуки | [12-storonnie-komponenty.md](docs/sdacha/12-storonnie-komponenty.md) |

Те же двенадцать файлов одним документом —
**[DOCX](docs/Питомец-Финни-сопроводительная-документация.docx)**. Он собирается из
`docs/sdacha/` скриптом и пересобирается перед сдачей (нужен `pandoc`):

```bash
python3 tools/fill_release_facts.py --gate <release-gate.txt> --sums <finni.apk.sha256>  # замеры выложенной сборки
python3 tool/build_docs.py --keep-md  # собрать DOCX (не соберётся, пока в тексте остались незаполненные маркеры замеров; их заполняет tools/fill_release_facts.py)
python3 tool/build_docs_pdf.py       # PDF из того же markdown (pandoc + Edge, без LibreOffice)
python3 tool/build_docs.py --check    # только проверки
```

⚠ Остальные файлы в `docs/` — рабочие материалы команды; часть из них описывает прежний
интерфейс приложения и к сдаче не относится.

## Быстрый запуск

🔴 **В пути к репозиторию не должно быть кириллицы**: на таком пути Flutter роняет analysis
server с `FormatException`, и про путь в сообщении не сказано ни слова.

```bash
cd app/finlit
flutter pub get
flutter analyze        # ожидается «No issues found!»
flutter test           # все тесты зелёные
flutter run            # на телефоне или эмуляторе
```

Нужны Flutter 3.41.7 (на нём собирает CI) и Android SDK. Сборка подписанного релизного APK
и проверка подписи — [02-okruzhenie-i-sborka.md](docs/sdacha/02-okruzhenie-i-sborka.md).
Без `android/key.properties` релиз молча подписывается отладочным ключом — такой APK отдавать
нельзя.

## Команда

| Кто | Что |
|---|---|
| Денис Земцов | frontend · UX/UI · экраны |
| Симаранов Александр | backend · метрики · агенты |
| Алина Тотоева | дизайн · рынок · экраны |
| Лотина Анастасия | методика · питч |

Как команда работает — ветки, коммиты, ревью, CI — в [kak-rabotaem.md](docs/kak-rabotaem.md).
