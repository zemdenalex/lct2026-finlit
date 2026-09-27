# Дети и деньги — опрос

Опрос для детей 7–11 лет, родителей и учителей (ЛЦТ 2026, задача №6) и публичная страница итогов.

- `/` — опрос, `/itogi` — итоги для жюри, `/itogi/otvety.csv` — сырые ответы, `/api/responses` — JSON.
- Анкета целиком в `static/survey.json`; сервер проверяет каждый ответ по ней.
- Хранилище — `responses.jsonl` в томе `opros-data`. IP-адреса не хранятся.
- Яндекс Метрика включается переменной `METRIKA_ID` (Webvisor выключен).
- Ссылка с меткой источника: `/?s=school1` — видно, какой чат сколько дал.

## Локально

```bash
go run .                     # http://127.0.0.1:8090
```

## Выкат (VPS archifex.space)

```bash
# один раз: DNS A-запись opros.archifex.space → 62.76.228.106
rsync -a --exclude data ./ root@archifex.space:/opt/lct-opros/
ssh root@archifex.space 'cd /opt/lct-opros && echo METRIKA_ID=<номер> > .env && docker compose up -d --build'
ssh root@archifex.space 'cp /opt/lct-opros/deploy/nginx-opros.conf /etc/nginx/sites-available/opros &&   ln -sf /etc/nginx/sites-available/opros /etc/nginx/sites-enabled/opros && nginx -t && systemctl reload nginx &&   certbot --nginx -d opros.archifex.space && cp /opt/lct-opros/deploy/backup-cron /etc/cron.d/lct-opros'
```

## Резервная копия ответов

```bash
ssh root@archifex.space 'docker compose -f /opt/lct-opros/docker-compose.yml exec -T opros cat /data/responses.jsonl' > backup.jsonl
```

## Закрытие, изменения, второе имя

- Опрос закрывается сам в `CLOSE_AT` (по умолчанию `2026-09-29T20:00:00Z` = 23:00 МСК, стоп-код оргкомитета):
  запись и удаление отвечают 410, `/api/status` → `{"open":false}`. После дедлайна не передеплоивать.
- Блок «5. Внесённые изменения» на `/itogi` читает `private/changes.json`:
  `[{"what": "...", "why": "какой ответ к этому привёл", "date": "27.09"}]`.
- Опрос открывается по `/lct-finni`; `/` и `/lct-finni/` перенаправляют туда с сохранением `?s=`.
- Итоги приватные (24.09): `/itogi?k=<ITOGI_KEY>` — вся страница команды, ключ в `/opt/lct-opros/.env`. Без ключа `/itogi`, `/api/responses`, CSV → 404.
  Школе — ссылка `/itogi?t=<метка>.<подпись>` (HMAC от ключа), видит только ответы со своей `?s=<метка>`; делается в блоке «Ссылки для школ» на странице команды. Смена ключа гасит все ссылки школ.
- Переименование варианта ответа — через `"was": {"старый": "новый"}` у вопроса в `survey.json`: старые ответы засчитываются под новым текстом.
- Админка ссылок: `/admin?k=<ITOGI_KEY>` — все ссылки (название, метка, начали/дошли, последний ответ), создание, переименование, архив. Хранится в `/data/links.json`.
  Короткие ссылки: `/s/<метка>` → опрос с меткой; `/r/<код>` → итоги метки (код случайный, по метке не угадать). Метки с ответами, но без названия, тоже видны — им можно дать название.
- `private/` — только для команды: `itogi.html` (блоки `<!--TEAM-->` вырезаются сервером для ссылок школ и партнёров), `itogi-team.js` и `admin.js` (встраиваются в страницу только с ключом), `changes.json` (`/api/changes?k=`). Файловый сервер их не раздаёт.
- Неверные ключи и коды: 30 промахов в минуту с одного IP, дальше 429.
