"""Build the team site for finni.archifex.space: visuals, art with downloads, docs (read + download).

Static output, served by nginx behind a secret link (see deploy_site.sh). Sources:
this repository only: concept docs, the docs/game graph, docs/research (hand-picked research
and survey docs, copied from the private H004 workspace without keys or personal data) and the art
registry. Output goes to site-build/ (git-ignored); tools/site/deploy_site.sh uploads it.

    python tools/site/site_build.py       # -> site-build/
"""
import html
import json
import re
import shutil
from pathlib import Path

import markdown

import sys
sys.path.insert(0, str(Path(__file__).resolve().parent))
from pages_prompts import CSS_EXTRA, JS_COPY, all_codes, build_prompts, build_upload  # noqa: E402
import prompts_all  # noqa: E402
import vybor  # noqa: E402

REPO = Path(__file__).resolve().parents[2]
OUT = REPO / "site-build"

# (group, source path, title). Order is the order on the index page.
REPO_DOCS = [
    ("Сборка к 29.09", "docs/plan-sborki-29-09.md", "План сборки к 29.09"),
    ("Сборка к 29.09", "docs/tasks-sborki-29-09.md", "Чек-лист сборки"),
    ("Концепт", "CONCEPT.md", "Концепт мира"),
    ("Концепт", "docs/spec-igry.md", "Спецификация игры"),
    ("Концепт", "docs/dlya-sashi-napravlenie.md", "Направление для разработки"),
    ("Концепт", "docs/izometriya-goroda.md", "Изометрия города: техника"),
    ("Арт", "assets/README.md", "Арт-ассеты: что есть и как устроено"),
    ("Арт", "docs/prompty-generacii.md", "Промпты генерации: как пользоваться"),
]
RESEARCH_DOCS = [
    ("ТЗ и заказчик", "docs/research/tz-kratko-2026-09-15.md", "ТЗ коротко"),
    ("ТЗ и заказчик", "docs/research/razbor-chata-zadachi-2026-09-24.md", "Разбор чата задачи"),
    ("ТЗ и заказчик", "docs/research/voprosy-zhyuri-2026-09-18.md", "Вопросы жюри"),
    ("Опрос и исследования", "docs/research/opros-promezhutochno-2026-09-24.md", "Опрос: промежуточные итоги"),
    ("Опрос и исследования", "docs/research/oprosniki-deti-i-roditeli-2026-09-18.md", "Опросники детей и родителей"),
    ("Опрос и исследования", "docs/research/dokazatelnaya-baza-2026-09-24.md", "Доказательная база"),
    ("Опрос и исследования", "docs/research/research-izvlechenie-1-2026-09-24.md", "Исследования: выжимка 1"),
    ("Опрос и исследования", "docs/research/research-izvlechenie-2-2026-09-24.md", "Исследования: выжимка 2"),
]
FILES = [
    ("ТЗ задачи 6 (PDF)", REPO / "docs/research/source/tz-zadacha6-depfin.pdf"),
    ("Промпты для ChatGPT (.txt)", REPO / "docs/prompty-generacii.txt"),
    ("Экономика: цены, доходы, пороги (economy.json)", REPO / "content/economy.json"),
    ("Профессии (jobs.json)", REPO / "content/jobs.json"),
    ("События недели (events.json)", REPO / "content/events.json"),
    ("Реестр арта id → файл (registry.json)", REPO / "assets/registry.json"),
]

CSS = """
:root{--bg:#f4f5f8;--panel:#ffffff;--ink:#141a2b;--muted:#5b6478;--line:#dde1ea;--accent:#2f5fd0;--code:#eef1f7;--r:8px}
@media (prefers-color-scheme:dark){:root:not([data-theme="light"]){--bg:#10141f;--panel:#182033;--ink:#e8ecf5;--muted:#9aa4ba;--line:#26304a;--accent:#7aa2ff;--code:#1f2940}}
:root[data-theme="dark"]{--bg:#10141f;--panel:#182033;--ink:#e8ecf5;--muted:#9aa4ba;--line:#26304a;--accent:#7aa2ff;--code:#1f2940}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.55 Onest,system-ui,sans-serif}
a{color:var(--accent)}
.wrap{max-width:1100px;margin:0 auto;padding:20px 16px 60px}
header.top{display:flex;gap:14px;align-items:center;flex-wrap:wrap;border-bottom:1px solid var(--line);padding-bottom:12px;margin-bottom:20px}
header.top b{font-family:Unbounded,Onest,sans-serif;font-size:18px}
header.top nav{display:flex;gap:14px;flex-wrap:wrap;font-size:15px}
h1,h2,h3{font-family:Unbounded,Onest,sans-serif;line-height:1.25}
h1{font-size:26px;margin:4px 0 8px}
h2{font-size:20px;margin:28px 0 10px}
.lead{color:var(--muted);max-width:720px}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(240px,1fr));gap:12px}
.card{background:var(--panel);border:1px solid var(--line);border-radius:var(--r);padding:14px;text-decoration:none;color:inherit;display:flex;flex-direction:column;gap:6px}
.card:hover{border-color:var(--accent)}
.card small{color:var(--muted)}
.art{display:grid;grid-template-columns:repeat(auto-fill,minmax(200px,1fr));gap:12px}
.art figure{margin:0;background:var(--panel);border:1px solid var(--line);border-radius:var(--r);padding:10px;display:flex;flex-direction:column;gap:6px}
.art .pic{background:#4f6b4a;border-radius:6px;display:flex;align-items:flex-end;justify-content:center;min-height:150px;padding:8px}
.art .pic.light{background:#e9e4da}
.art img{image-rendering:pixelated;max-width:100%;height:auto}
.art figcaption{font-size:14px;display:flex;justify-content:space-between;gap:8px;align-items:baseline}
.art figcaption a{font-size:13px}
.doc{background:var(--panel);border:1px solid var(--line);border-radius:var(--r);padding:18px 20px;overflow-wrap:anywhere}
.doc table{border-collapse:collapse;display:block;overflow-x:auto;margin:10px 0;font-size:14px}
.doc th,.doc td{border:1px solid var(--line);padding:6px 8px;vertical-align:top;text-align:left}
.doc code{background:var(--code);padding:1px 4px;border-radius:4px;font-size:.9em}
.doc pre{background:var(--code);padding:10px;border-radius:6px;overflow-x:auto}
.doc pre code{padding:0;background:none}
.doc img{max-width:100%}
.meta{display:flex;gap:10px;flex-wrap:wrap;color:var(--muted);font-size:14px;margin-bottom:12px}
.dl{display:inline-block;border:1px solid var(--line);border-radius:6px;padding:4px 10px;text-decoration:none;font-size:14px;background:var(--panel)}
ul.files{list-style:none;padding:0;display:grid;gap:8px}
ul.files li{background:var(--panel);border:1px solid var(--line);border-radius:var(--r);padding:10px 14px;display:flex;justify-content:space-between;gap:10px;flex-wrap:wrap}
iframe.vis{width:100%;height:80vh;border:1px solid var(--line);border-radius:var(--r);background:#fff}
"""

FONTS = ('<link rel="preconnect" href="https://fonts.googleapis.com">'
         '<link href="https://fonts.googleapis.com/css2?family=Onest:wght@400;600&family=Unbounded:wght@600&display=swap" rel="stylesheet">')


def page(title, body, depth=0):
    up = "../" * depth
    nav = (f'<header class="top"><b>Финни</b><nav><a href="{up}index.html">Главная</a><a href="{up}visual.html">Визуалы</a>'
           f'<a href="{up}art.html">Арт</a><a href="{up}prompts-all.html">Все промпты</a><a href="{up}prompts.html">Промпты</a><a href="{up}upload.html">Загрузки</a><a href="{up}vybor.html">Выбор</a><a href="{up}index.html#docs">Документы</a><a href="{up}index.html#files">Файлы</a></nav></header>')
    return (f'<!doctype html><html lang="ru"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
            f'<meta name="robots" content="noindex,nofollow"><title>{html.escape(title)} · Финни</title>{FONTS}'
            f'<link rel="stylesheet" href="{up}site.css"></head><body><div class="wrap">{nav}{body}</div></body></html>')


def slug(src):
    return re.sub(r"[^a-z0-9-]+", "-", Path(src).stem.lower()).strip("-")


def split_front(text):
    """YAML frontmatter of docs/game nodes -> (dict of simple fields, body)."""
    m = re.match(r"^---\n(.*?)\n---\n", text, re.S)
    if not m:
        return {}, text
    meta = {}
    for line in m.group(1).splitlines():
        k, _, v = line.partition(":")
        meta[k.strip()] = v.strip().strip('"')
    return meta, text[m.end():]


def render(text, linkmap, depth, here):
    meta, body = split_front(text)
    body = re.sub(r"<!--.*?-->", "", body, flags=re.S)
    out = markdown.markdown(body, extensions=["tables", "fenced_code", "sane_lists"])

    def fix(m):
        href = m.group(1)
        if re.match(r"^(https?:|mailto:|#)", href):
            return m.group(0)
        target = linkmap.get((here / href.split("#")[0]).resolve())
        if target:
            return f'href="{"../" * depth}{target}"'
        return 'data-unpublished="1"'
    out = re.sub(r'href="([^"]+)"', fix, out)
    out = re.sub(r'<a data-unpublished="1">(.*?)</a>', r"\1", out, flags=re.S)
    return meta, out


def build():
    if OUT.exists():
        shutil.rmtree(OUT)
    (OUT / "docs").mkdir(parents=True)
    (OUT / "files").mkdir()
    (OUT / "site.css").write_text(CSS + CSS_EXTRA, encoding="utf-8")

    game = sorted((REPO / "docs/game").glob("*.md"))
    docs = [(g, REPO / s, t) for g, s, t in REPO_DOCS] + [(g, REPO / s, t) for g, s, t in RESEARCH_DOCS]
    game.sort(key=lambda q: q.name != "README.md")
    docs += [("Граф игры", p, "Граф игры — оглавление" if p.name == "README.md" else None) for p in game]
    linkmap = {}
    for g, p, t in docs:
        prefix = {"game": "game-", "assets": "art-"}.get(p.parent.name, "")
        linkmap[p.resolve()] = f"docs/{prefix}{slug(p.name)}.html"
    assert len(set(linkmap.values())) == len(linkmap), "two docs map to one page"
    index_groups = {}
    for g, p, t in docs:
        text = p.read_text(encoding="utf-8")
        meta, body = render(text, linkmap, 1, p.parent)
        title = t or meta.get("title") or p.stem
        target = linkmap[p.resolve()]
        rawname = Path(target).stem + ".md"
        (OUT / "docs" / rawname).write_text(text, encoding="utf-8")
        chips = "".join(f"<span>{html.escape(k)}: {html.escape(v)}</span>" for k, v in meta.items()
                        if k in ("status", "tz") and v)
        body_html = (f'<h1>{html.escape(title)}</h1><div class="meta">{chips}<a class="dl" href="{rawname}" download>Скачать .md</a></div>'
                     f'<article class="doc">{body}</article>')
        (OUT / target).write_text(page(title, body_html, 1), encoding="utf-8")
        lines = len(text.splitlines())
        index_groups.setdefault(g, []).append((title, target, meta.get("status", ""), lines))

    files_html = ""
    for label, src in FILES:
        shutil.copy2(src, OUT / "files" / src.name)
        kb = max(1, src.stat().st_size // 1024)
        files_html += f'<li><span>{html.escape(label)}</span><a class="dl" href="files/{src.name}" download>Скачать · {kb} КБ</a></li>'

    shutil.copy2(REPO / "docs/concept-visual.html", OUT / "concept-visual.html")
    (OUT / "visual.html").write_text(page("Визуалы", '<h1>Визуалы</h1><p class="lead">Концепт мира картинками: экраны, '
                                          'здания, комната, облики Финни, питомцы. <a href="concept-visual.html">Открыть на весь экран</a></p>'
                                          '<iframe class="vis" src="concept-visual.html" title="Визуальный концепт"></iframe>'),
                                     encoding="utf-8")
    build_art()
    build_prompts(REPO, OUT, page)
    prompts_all.build_page(REPO, OUT, page, JS_COPY)
    vybor.build_page(REPO, OUT, page)
    codes = prompts_all.codes(REPO) + all_codes(REPO)
    build_upload(OUT, page, codes)
    # Pages that used to be copied onto the server by hand: a deploy wipes /opt/finni-site, so they ride along.
    shutil.copy2(REPO / "tools/site/chto-delat-2909.html", OUT / "chto-delat-2909.html")
    shutil.copy2(REPO / "tools/site/chto-delat-2909.html", OUT / "chto-delat.html")  # the link the team has
    shutil.copytree(REPO / "tools/site/hud-varianty", OUT / "hud-varianty")

    groups = ""
    for g, items in index_groups.items():
        cards = "".join(f'<a class="card" href="{t}"><b>{html.escape(n)}</b><small>{html.escape(s)} {l} строк</small></a>'
                        for n, t, s, l in items)
        groups += f"<h2>{html.escape(g)}</h2><div class=\"grid\">{cards}</div>"
    body = ('<h1>Финни — материалы команды</h1><p class="lead">Концепт, арт и документы к сдаче 29.09. Только чтение: '
            'каждую страницу и файл можно скачать. Живые правки — в репозитории <code>lct2026-finlit</code>, ветка '
            '<code>docs/concept-2609</code>.</p>'
            '<div class="grid" style="margin-top:14px"><a class="card" href="visual.html"><b>Визуалы</b><small>экраны, город, комната, облики</small></a>'
            '<a class="card" href="art.html"><b>Арт</b><small>все спрайты с загрузкой</small></a>'
            '<a class="card" href="prompts-all.html"><b>Все промпты</b><small>все ассеты по группам, для ручной генерации</small></a>'
            '<a class="card" href="prompts.html"><b>Промпты</b><small>пробный раунд стилей: 25 промптов + референсы</small></a>'
            '<a class="card" href="upload.html"><b>Загрузки</b><small>залить генерации по категориям</small></a>'
            '<a class="card" href="#docs"><b>Документы</b><small>концепт, граф игры, ТЗ, опрос</small></a>'
            '<a class="card" href="#files"><b>Файлы</b><small>ТЗ PDF, JSON контента, промпты</small></a></div>'
            f'<div id="docs">{groups}</div><h2 id="files">Файлы</h2><ul class="files">{files_html}</ul>')
    (OUT / "index.html").write_text(page("Главная", body), encoding="utf-8")
    n = sum(len(v) for v in index_groups.values())
    print(f"site-build: {n} docs, {len(FILES)} files -> {OUT}")


def build_art():
    reg = json.loads((REPO / "assets/registry.json").read_text(encoding="utf-8"))
    (OUT / "art").mkdir()

    def put(rel):
        dst = OUT / "art" / rel.replace("/", "__")
        shutil.copy2(REPO / "assets" / rel, dst)
        return "art/" + dst.name

    def fig(rel, caption, scale=2, light=False, extra=""):
        src = put(rel)
        from PIL import Image
        w = Image.open(REPO / "assets" / rel).width
        return (f'<figure><div class="pic{" light" if light else ""}"><img src="{src}" width="{w * scale}" alt="{html.escape(caption)}"></div>'
                f'<figcaption><span>{html.escape(caption)}</span><span>{extra}<a href="{src}" download>PNG</a></span></figcaption></figure>')

    names = {"home": "Дом", "grocery": "Магазин", "job-centre": "Дом работы", "pet-shop": "Зоомагазин", "park": "Парк",
             "cinema": "Кино и кафе", "piggy-bank": "Копилка"}
    city = "".join(fig(b["default"], names.get(k, k)) for k, b in reg["buildings"].items())
    room = "".join(fig(v, f"Комната, вариант {i}", scale=1) for i, v in enumerate(reg["room"]["home"]["variants"].values(), 1))
    species = {"finni-a1": "A1 существо", "finni-a2": "A2 енот", "finni-a3": "A3 хомяк"}
    finni = ""
    for k, f in reg["finni"].items():
        gif = f["sheet"].replace("_sheet.png", "_preview.gif")
        g = put(gif)
        finni += (f'<figure><div class="pic light"><img src="{g}" alt="{species[k]}: анимация"></div><figcaption>'
                  f'<span>{species[k]} · анимация</span><span><a href="{put(f["sheet"])}" download>лист</a> '
                  f'<a href="{put(f["data"])}" download>JSON</a></span></figcaption></figure>')
        finni += "".join(fig(p, f"{species[k]}, облик {i}", light=True) for i, p in enumerate(f["looks"], 1))
    pets_ru = {"pet_kitten": "Котёнок", "pet_dog": "Щенок", "pet_hamster": "Хомяк", "pet_fish": "Рыбка", "pet_turtle": "Черепаха"}
    pets = ""
    for k, f in reg["pets"].items():
        g = put(f["sheet"].replace("_sheet.png", "_preview.gif"))
        pets += (f'<figure><div class="pic light"><img src="{g}" alt="{pets_ru.get(k, k)}"></div><figcaption><span>{pets_ru.get(k, k)}</span>'
                 f'<span><a href="{put(f["sheet"])}" download>лист</a> <a href="{put(f["data"])}" download>JSON</a></span></figcaption></figure>')
    body = ('<h1>Арт</h1><p class="lead">Пиксель-арт к сборке. Масштабировать только целым числом и без сглаживания. '
            'id и размеры — в <a href="files/registry.json" download>registry.json</a>.</p>'
            f'<h2>Город — 7 зданий</h2><div class="art">{city}</div>'
            f'<h2>Комната — 4 варианта, выбираем один</h2><div class="art">{room}</div>'
            f'<h2>Финни — 3 вида × 4 облика</h2><div class="art">{finni}</div>'
            f'<h2>Питомцы</h2><div class="art">{pets}</div>')
    (OUT / "art.html").write_text(page("Арт", body), encoding="utf-8")


if __name__ == "__main__":
    build()
