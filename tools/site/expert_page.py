"""Public page for the jury: every submission link in one place + the survey as experts need it.

The survey part lists every question by branch and section, tags each section with its topic
(the three TZ topics plus respondent / game / app), and shows only aggregated counts per option
from the filtered responses (the same set the /itogi page uses). Free-text answers are never shown.

Usage: python tools/site/expert_page.py <responses.json> <out-dir> [--links links.json]
  responses.json — the /api/responses payload (list); it stays outside the repository.
  links.json     — {"repo": url, "docs": url, "slides": url, "apk": url, "video": url}; missing = «появится до 18:00».
"""
import argparse
import collections
import html
import json
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SURVEY = REPO / "survey/static/survey.json"

BRANCH_TITLE = {
    "u7": "Дети младше 7 лет", "kid": "Дети 7–11 лет (целевая аудитория ТЗ)", "teen": "Подростки 12–14",
    "older": "15–18 лет", "adult": "Взрослые: выбор роли", "parent": "Родители", "teacher": "Учителя и педагоги",
    "grown": "Другие взрослые",
}
TOPIC = {
    "Покупки": "платежи и покупки", "Копилка": "сбережения", "Деньги": "бюджет", "Игры": "игровые предпочтения",
    "Про тебя": "о респонденте", "О вас": "о респонденте", "Ребёнок": "о ребёнке", "Знания": "обучение",
    "Опыт": "опыт и обучение", "Практика": "опыт и обучение", "Ваш опыт": "опыт и обучение",
    "Приложение": "требования к приложению", "Приложения": "требования к приложению",
}
LINKS = [("demo", "Прототип в браузере", "https://finni.archifex.space/demo/"),
         ("apk", "Android-сборка (подписанный release-APK)", None),
         ("repo", "Репозиторий для экспертов (README с локальным запуском)", None),
         ("docs", "Сопроводительная документация (DOCX)", None),
         ("slides", "Презентация (PDF)", None),
         ("video", "Видео до 3 минут", None)]

CSS = """
:root{--bg:#f6f4ef;--panel:#fff;--ink:#1b1d3a;--muted:#5d607f;--line:#dcd8cc;--accent:#520977;--tag:#efe6f7}
@media (prefers-color-scheme: dark){:root{--bg:#15162b;--panel:#1f2140;--ink:#f1f0f7;--muted:#b2b4d0;--line:#383b63;--accent:#d6b8f5;--tag:#2e2a52}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.5 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif}
main{max-width:920px;margin:0 auto;padding:24px 16px 64px;overflow-wrap:anywhere}h1{font-size:28px;margin:0 0 4px}h2{font-size:22px;margin:36px 0 10px;border-top:1px solid var(--line);padding-top:20px}
h3{font-size:18px;margin:22px 0 6px}.lead{color:var(--muted);margin:0 0 16px}
.links{display:grid;gap:8px}.links a,.links span{display:block;background:var(--panel);border:1px solid var(--line);border-radius:10px;padding:12px 14px;color:var(--ink);text-decoration:none}
.links a b{color:var(--accent)}.links span{color:var(--muted)}
.nums{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:8px;margin:10px 0}
.nums div{background:var(--panel);border:1px solid var(--line);border-radius:10px;padding:10px 12px}.nums b{display:block;font-size:24px}
.q{background:var(--panel);border:1px solid var(--line);border-radius:10px;padding:12px 14px;margin:8px 0}
.q p{margin:0 0 6px;font-weight:600}.tag{display:inline-block;background:var(--tag);color:var(--accent);border-radius:6px;padding:1px 8px;font-size:13px;font-weight:600;margin-left:6px}
table{border-collapse:collapse;width:100%;font-size:14px}td{padding:3px 6px;border-top:1px solid var(--line);vertical-align:top}td.n{text-align:right;white-space:nowrap;width:1%}
.bar{height:6px;background:var(--accent);border-radius:3px;opacity:.55}.muted{color:var(--muted);font-size:14px}
nav.toc{display:flex;flex-wrap:wrap;gap:6px;margin:8px 0}nav.toc a{font-size:14px;border:1px solid var(--line);border-radius:8px;padding:3px 8px;text-decoration:none;color:var(--ink)}
"""


def counts(rows, qid, q):
    vals = collections.Counter()
    answered = 0
    for r in rows:
        a = r.get("answers", {}).get(qid)
        if a in (None, "", []):
            continue
        answered += 1
        if q["type"] == "many" or isinstance(a, list):
            for v in (a if isinstance(a, list) else [a]):
                vals[v] += 1
        elif q["type"] == "sort":
            ok = sum(1 for k, v in a.items() if q.get("key", {}).get(k) == v)
            vals[f"{ok} из {len(q.get('key', {}))} верно"] += 1
        else:
            vals[a] += 1
    return answered, vals


def q_block(qid, q, rows, topic):
    out = f'<div class="q"><p>{html.escape(q["q"])}<span class="tag">{html.escape(topic)}</span></p>'
    kind = {"one": "один ответ", "many": "несколько ответов", "sort": "разложить по колонкам", "text": "свободный ответ"}[q["type"]]
    if q.get("puzzle"):
        kind += f' · задачка, верный ответ «{html.escape(str(q.get("correct")))}»'
    if q["type"] == "sort":
        kind += " · " + ", ".join(f'{html.escape(k)} → {html.escape(v)}' for k, v in q.get("key", {}).items())
    out += f'<div class="muted">{kind}</div>'
    if q["type"] == "text":
        return out + '<div class="muted">Свободные ответы не публикуются.</div></div>'
    answered, vals = counts(rows, qid, q)
    opts = [o["t"] for o in q.get("o", [])] if q["type"] != "sort" else sorted(vals, key=lambda s: -int(s.split()[0]))
    extra = [v for v in vals if v not in opts]
    rows_html = ""
    for o in opts + ([f"Другое ({sum(vals[v] for v in extra)})"] if extra and q["type"] != "sort" else []):
        n = vals.get(o, 0) if not o.startswith("Другое (") else sum(vals[v] for v in extra)
        w = int(100 * n / answered) if answered else 0
        rows_html += f'<tr><td>{html.escape(o.split(" (")[0] if o.startswith("Другое (") else o)}<div class="bar" style="width:{w}%"></div></td><td class="n">{n}</td></tr>'
    out += f'<table>{rows_html}</table><div class="muted">Ответили: {answered}</div></div>'
    return out


def build(responses, out_dir, links):
    sv = json.loads(SURVEY.read_text(encoding="utf-8"))
    Q = sv["questions"]
    by_branch = collections.defaultdict(list)
    for r in responses:
        by_branch[r.get("branch", "")].append(r)
    total, done = len(responses), sum(1 for r in responses if r.get("done"))
    kid = by_branch.get("kid", [])
    last = max((r["created"] for r in responses), default="")[:10]

    body = ['<main><h1>«Питомец Финни» — материалы для экспертов</h1>',
            '<p class="lead">Задача №6 ЛЦТ 2026, Департамент финансов города Москвы. Команда «МИСИС и Мистер Смит». '
            'Все ссылки сдачи и опрос детей и взрослых на одной странице.</p>',
            '<h2 id="links">Ссылки</h2><div class="links">']
    for key, title, default in LINKS:
        url = links.get(key) or default
        if url:  # a link that isn't ready yet is left out: a dead promise is worse than no row
            body.append(f'<a href="{html.escape(url)}"><b>{title}</b><br><small>{html.escape(url)}</small></a>')
    body.append('</div>')

    body.append('<h2 id="opros">Опрос: зачем и что спрашивали</h2>'
                '<p>До разработки мы опросили детей и взрослых, чтобы игра опиралась на реальные ответы, а не на наши догадки. '
                'Ветка вопросов выбирается по возрасту; дети 7–11 лет отвечают картинками, взрослые могут читать вопросы вслух. '
                'Ниже — все вопросы каждой ветки с темой и сводными ответами. Проходить опрос самим не нужно.</p>'
                f'<div class="nums"><div><b>{total}</b>начали</div><div><b>{done}</b>дошли до конца</div>'
                f'<div><b>{len(kid)}</b>детей 7–11 начали</div><div><b>{sum(1 for r in kid if r.get("done"))}</b>детей 7–11 дошли</div></div>'
                f'<p class="muted">Выгрузка {last}, после отсева тестовых и повторных записей. Персональные данные не собирались, '
                'IP-адреса не хранятся, свободные ответы здесь не публикуются. Выборка небольшая: это ориентир для решений, а не статистический вывод.</p>'
                '<h3>Что из опроса вошло в игру</h3><ul>'
                '<li>Никому из детей не нравится «заходить каждый день, иначе что-то пропадёт» → в игре нет серий, таймеров и наград за вход.</li>'
                '<li>Большинство верно решает задачку на срок накопления → срок до цели считается в неделях.</li>'
                '<li>При нехватке денег дети чаще копят, реже просят у взрослых → в игре есть и копилка, и «семья помогает».</li>'
                '<li>Дети путают «нужно» и «хочется» в отдельных позициях → на этом построено разделение конвертов НУЖНО · ХОЧУ · ЦЕЛЬ.</li></ul>')

    order = ["kid", "u7", "teen", "older", "parent", "teacher", "grown", "adult"]
    body.append('<nav class="toc">' + "".join(f'<a href="#b-{b}">{html.escape(BRANCH_TITLE[b])}</a>' for b in order if b in sv["branches"]) + '</nav>')
    age_q = Q["age"]
    body.append('<h3>Первый вопрос для всех</h3>' + q_block("age", age_q, responses, "выбор ветки"))
    for b in order:
        if b not in sv["branches"]:
            continue
        rows = by_branch.get(b, []) if b != "adult" else [r for r in responses if r.get("branch") in ("parent", "teacher", "grown", "adult")]
        body.append(f'<h2 id="b-{b}">{html.escape(BRANCH_TITLE[b])} <span class="muted">· начали {len(rows)}, дошли {sum(1 for r in rows if r.get("done"))}</span></h2>')
        for sec in sv["branches"][b]["sections"]:
            topic = TOPIC.get(sec["name"], sec["name"].lower())
            body.append(f'<h3>{html.escape(sec["name"])}</h3>')
            for qid in sec["ids"]:
                body.append(q_block(qid, Q[qid], rows, topic))
    body.append('<h2>В конце у всех</h2>')
    for qid in sv.get("final", []):
        body.append(q_block(qid, Q[qid], responses, "обратная связь"))
    body.append('</main>')

    page = ('<!doctype html><html lang="ru"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
            '<title>Питомец Финни — для экспертов</title><meta name="robots" content="noindex">'
            f'<style>{CSS}</style></head><body>' + "".join(body) + '</body></html>')
    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / "index.html").write_text(page, encoding="utf-8")
    print(f"expert page: {total} responses, {len(Q)} questions -> {out_dir / 'index.html'}")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("responses")
    ap.add_argument("out")
    ap.add_argument("--links")
    a = ap.parse_args()
    data = json.loads(Path(a.responses).read_text(encoding="utf-8"))
    build(data if isinstance(data, list) else data["responses"], Path(a.out),
          json.loads(Path(a.links).read_text(encoding="utf-8")) if a.links else {})
