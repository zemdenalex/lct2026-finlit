"""All asset-generation prompts on one page (prompts-all.html), by group, for manual ChatGPT generation.

Format (E:/Projects/.claude/rules/prompty-ruchnoy-generacii.md): one line = one full prompt starting with
«Generate image:», game context first, then the picture, then the tail (style + Avoid); 4 variants in a 2x2 grid;
the palette is never invented - it comes from the attached sample image.

The data lives here (not in hand-written JSON) because most groups are generated from the game's own files:
room_layout.json, economy.json (dishes), the art registry (Finni looks, furniture). build_all() also writes
docs/prompts/vse-29-09.json and .txt so the prompts are reviewable in git.
"""
import html
import json
import shutil
import subprocess

from uploads_js import JS_FILES
from pathlib import Path

try:
    from PIL import Image
except ImportError:  # contact sheets are prebuilt in docs/prompts/refs/; the page builds without Pillow
    Image = None

GAME = ("Context: art for 'Finni', a mobile money-management game for kids aged 7-11: a young creature lives on "
        "its own for the first time and the child plans its weekly budget, works small jobs and saves for goals; "
        "cosy, warm, friendly, every object must read as what it is at first glance on a phone screen.")
STYLE = ("Style: cosy pixel art, crisp pixel grid, flat colours, soft warm light from the top-left, colours and "
         "pixel size matched to the attached sample image (take the palette from it, do not invent one).")
AVOID = ("Avoid: 3D render, glossy look, gradients, any text, letters or numbers, logos and real brands, black "
         "outlines, recognisable styles or characters of other games")
GRID = "Show 4 variants in a 2x2 grid, same scale and same camera in every tile"
SPRITE_BG = "each on a plain flat light background #EFE9DF, one object per tile, centred, nothing cut off"


def _p(picture: str, *, grid: str = GRID, bg: str = SPRITE_BG, avoid_extra: str = "") -> str:
    avoid = AVOID + (", " + avoid_extra if avoid_extra else "") + "."
    return f"Generate image: {GAME} Picture: {picture} {grid}, {bg}. {STYLE} {avoid}"


# --- Group 1: rooms (reuses the R4 round texts and refs) --------------------------------------------------
LIGHT = [("как в раунде R4", ""),
         ("днём, светлее", " Time of day: bright daylight through the window, clear sky."),
         ("вечер, горит лампа", " Time of day: evening, dark blue sky in the window, a warm lamp is on.")]


def group_rooms(repo: Path) -> dict:
    r4 = json.loads((repo / "docs/prompts/komnaty-29-09.json").read_text(encoding="utf-8"))
    items = []
    stages = [("Деревня", r4[0]), ("Город", r4[1]), ("Москва", r4[2])]
    n = 0
    for stage, src in stages:
        for label, light in LIGHT:
            n += 1
            p = src["prompt"]
            if light:
                p = p.replace(" Show 4 variants", light + " Show 4 variants", 1)
            items.append({"code": f"G1-{n}", "title": f"{stage} · {label}", "refs": src["refs"], "prompt": p})
    check = r4[3]
    for stage, what in (("Город", "town flat: tidier, brighter, a small bookshelf"),
                        ("Москва", "Moscow flat: modern, big city skyline in the window")):
        n += 1
        p = check["prompt"].replace("[town flat: tidier, brighter / Moscow flat: modern, big city in the window]", what)
        items.append({"code": f"G1-{n}", "title": f"Проверка: {stage} из выбранной деревни (тот же чат)",
                      "refs": check["refs"], "prompt": p})
    return {"code": "G1", "title": "1. Комнаты — квадрат 1:1 по раскладке room_layout.json", "cat": "rooms",
            "samples": ["ref-komnata-seychas.png", "raskladka-komnaty-vid-speredi.png"],
            "note": "Приложить образец стиля и схему раскладки. Предметы стоят на одних и тех же местах во всех трёх "
                    "стадиях: касание предмета открывает его экран.",
            "items": items}


def _items(code: str, rows: list, *, sprite: str, refs: list, extra_avoid: str = "", grid: str = GRID,
           bg: str = SPRITE_BG) -> list[dict]:
    """rows: (russian title, english subject, [3-4 variant descriptions]) -> one prompt per variant."""
    out, n = [], 0
    for title, subject, variants in rows:
        for k, v in enumerate(variants, 1):
            n += 1
            out.append({"code": f"{code}-{n}", "title": f"{title} · вариант {k}", "refs": refs,
                        "prompt": _p(f"{sprite} {subject}: {v}.", grid=grid, bg=bg, avoid_extra=extra_avoid)})
    return out


ROOM_SPRITE = ("a single room furniture sprite for the side-view room scene (camera from the front, slightly from "
               "above, like the attached sample sheet), the same pixel size and outline as the sample -")


def group_furniture(repo: Path) -> dict:
    rows = [
        ("Кровать · деревня", "Finni's bed in the village flat", [
            "a thin old mattress on the floor with a green plaid blanket and a pillow, no frame",
            "a simple low wooden bed with a patched quilt", "an old metal-frame bed with a knitted blanket"]),
        ("Кровать · город", "Finni's bed in the town flat", [
            "a neat single wooden bed with a checked duvet and a small bedside lamp",
            "a light wooden bed with a striped duvet", "a single bed with drawers underneath and a soft throw"]),
        ("Кровать · Москва", "Finni's bed in the Moscow flat", [
            "a modern bed with a soft headboard and a cream duvet",
            "a Scandinavian-style bed with a grey duvet and cushions", "a modern bed with shelves in the headboard"]),
        ("Стол и стул · деревня", "a work desk with a chair, village flat", [
            "an old wooden table with a stool and a notebook", "a small school desk with a wooden chair",
            "a folding table with a plastic chair and a desk lamp"]),
        ("Стол и стул · город", "a work desk with a chair, town flat", [
            "a wooden desk with drawers, a desk lamp and an old monitor", "a light desk with a swivel chair",
            "a corner desk with a shelf and a chair"]),
        ("Стол и стул · Москва", "a work desk with a chair, Moscow flat", [
            "a modern white desk with a laptop stand and an office chair", "a standing desk with a comfy chair",
            "an L-shaped desk with a monitor and a plant"]),
        ("Тумбочка", "a small bedside cabinet (a piggy bank stands on it in the room)", [
            "an old wooden cabinet with one drawer", "a painted cabinet with two drawers",
            "a light modern cabinet with a door"]),
        ("Копилка", "a large ceramic piggy bank", [
            "classic pink pig with a coin slot on top", "a pig with painted flowers",
            "a golden-coloured pig with a shiny coin next to it"]),
        ("Холодильник", "a fridge with the door open, empty shelves visible (the game adds the food)", [
            "an old small white fridge", "a tall two-door fridge", "a retro rounded fridge in a pastel colour"]),
        ("Уголок питомца", "a pet corner: a small round rug with a pet bed and a bowl", [
            "a woven basket bed and a steel bowl", "a round cushion bed and a ceramic bowl",
            "a pet house with a bowl and a toy ball"]),
        ("Ковёр", "a round or oval floor rug seen from slightly above", [
            "a rainbow striped round rug", "a knitted round rug in warm colours", "an oval rug with a simple pattern"]),
        ("Глобус", "a desk globe on a stand", [
            "a classic globe on a wooden stand", "an old globe on a brass stand", "a small modern globe"]),
        ("Книги", "a small stack or shelf of books", [
            "a stack of books with a mug on top", "a few books between bookends", "a small bookshelf with books"]),
        ("Плюшевый мишка", "a plush teddy bear sitting", [
            "a brown classic teddy", "a worn old teddy with a patch", "a teddy with a scarf"]),
        ("Постеры", "a framed wall poster with a picture and no writing", [
            "a city skyline at night", "a cat and a dog in a meadow", "a guitar and music notes (no letters)",
            "a space rocket and planets"]),
        ("Растения", "a potted house plant", [
            "a cactus in a clay pot", "a flowering plant in a pot", "a tall floor plant", "a small lemon tree"]),
        ("Лампы", "a lamp", [
            "a bare hanging light bulb", "a desk lamp", "a lava lamp", "a star-shaped night light"]),
        ("Гирлянды", "a string of lights to hang on the wall", [
            "a short warm-white garland", "a long colourful garland", "a garland with paper stars"]),
    ]
    return {"code": "G2", "title": "2. Мебель и декор комнаты", "cat": "decor",
            "samples": ["obrazec-mebel-dekor.png"],
            "note": "Образец — лист нынешних спрайтов мебели (заглушки ночи 29.09, их стиль Денису понравился). "
                    "Каждый предмет — отдельный спрайт, фон потом убирается скриптом.",
            "items": _items("G2", rows, sprite=ROOM_SPRITE, refs=["obrazec-mebel-dekor.png"],
                            extra_avoid="people, animals, a room around the object")}


def group_work(repo: Path) -> dict:
    sp = ("a single item sprite, an object Finni buys or uses for a job, three-quarter view like the attached "
          "sample sheet -")
    rows = [
        ("Ноутбук", "a simple student laptop, open", [
            "grey plastic, basic", "a silver thin laptop", "a laptop with stickers (no letters)"]),
        ("Мощный ноутбук", "a powerful laptop for hard programming tasks, open", [
            "a dark laptop with a glowing keyboard", "a sleek aluminium pro laptop",
            "a laptop with a second small screen"]),
        ("Велосипед", "a bicycle (unlocks the courier job)", [
            "a city bike with a basket", "a mountain bike", "a small folding bike"]),
        ("Самокат", "a kick scooter", ["a classic metal kick scooter", "an electric scooter",
                                       "a colourful kids' scooter"]),
        ("Скейтборд", "a skateboard", ["a classic wooden skateboard", "a longboard",
                                       "a skateboard with a simple pattern"]),
        ("Касса", "a shop cash register (cashier job)", [
            "an old mechanical register", "a modern till with a screen", "a register with a card reader"]),
        ("Лейка", "a watering can (unlocks the gardener job)", [
            "a green metal watering can", "a red plastic watering can", "a copper watering can with a long spout"]),
        ("Садовые инструменты", "garden tools", [
            "a small shovel, a rake and gloves", "a trowel and seed packets without writing",
            "a wheelbarrow with a pot of soil"]),
        ("Сумка курьера", "a courier delivery bag", [
            "a big square thermal backpack", "a shoulder messenger bag", "a backpack with a parcel"]),
        ("Тетрадь учёта и калькулятор", "an accountant's ledger with a calculator", [
            "an open ledger with lines and a calculator", "a folder with papers and a calculator",
            "a notebook with a pencil and coins"]),
        ("Ценники", "price tags (consultant job)", [
            "a bundle of blank paper price tags on strings", "a price-tag gun and blank tags",
            "blank shelf price labels"]),
        ("Поводок", "a dog leash (dog walker job)", [
            "a red leash with a collar", "a retractable leash", "a leash with a bag of treats"]),
    ]
    return {"code": "G3", "title": "3. Вещи для работы", "cat": "decor",
            "samples": ["obrazec-veshchi-dlya-raboty.png"],
            "note": "Покупки, которые открывают работы (ноутбук — программист, транспорт — курьер, лейка — садовник), "
                    "и вещи на экранах смен. Образец — лист нынешних спрайтов.",
            "items": _items("G3", rows, sprite=sp, refs=["obrazec-veshchi-dlya-raboty.png"],
                            extra_avoid="people, animals, readable numbers on screens or paper")}


ISO = ("STRICT GEOMETRY: true 2:1 pixel-art isometric projection exactly like the attached town screenshot and the "
       "attached footprint diagram - the object stands on one diamond-shaped tile whose width is twice its height, "
       "vertical edges stay vertical, no perspective, no tilt.")
STAGES = [("деревня", "a Russian village"), ("город", "an ordinary Russian town"), ("Москва", "Moscow")]


def group_city(repo: Path) -> dict:
    b5 = json.loads((repo / "docs/prompts/zdaniya-b-29-09.json").read_text(encoding="utf-8"))
    refs = ["ref-gorod-ugol-b.png", "raskladka-zdaniya-izometriya.png"]
    items, n = [], 0
    for src in b5[:3]:  # the home: already one building per stage
        n += 1
        items.append({"code": f"G4-{n}", "title": f"Здание: {src['style']}", "refs": refs, "prompt": src["prompt"]})
    for src in b5[3:]:
        a = src["prompt"].index("Picture: ") + len("Picture: ")
        b = src["prompt"].index(" STRICT")
        pic = src["prompt"][a:b]
        for ru, en in STAGES:
            n += 1
            p = src["prompt"][:a] + pic.rstrip(".") + f", built in the style of {en} (game stage: {ru})." + \
                src["prompt"][b:]
            items.append({"code": f"G4-{n}", "title": f"Здание: {src['style']} · {ru}", "refs": refs, "prompt": p})
    decor = [
        ("Дорога: грунт", "road tiles of packed dirt, a set of pieces that join: straight, corner, T-junction, crossing"),
        ("Дорога: брусчатка", "road tiles of paving stones, pieces that join: straight, corner, T-junction, crossing"),
        ("Дорога: асфальт", "asphalt road tiles with white lane markings, pieces that join: straight, corner, "
                            "T-junction, crossing"),
        ("Кусты", "bushes of different sizes"),
        ("Деревья", "trees: birch, oak, pine, a small blossoming tree"),
        ("Фонари", "street lamps"),
        ("Заборы", "fence pieces"),
        ("Скамейки", "park benches"),
        ("Фонтан", "a small town fountain"),
        ("Клумбы", "flowerbeds with bright flowers"),
    ]
    for ru, en in decor:
        for sru, sen in STAGES:
            n += 1
            items.append({"code": f"G4-{n}", "title": f"Декор города: {ru} · {sru}",
                          "refs": refs + ["obrazec-gorod-dekor.png"],
                          "prompt": _p(f"city decor for the town map: {en}, in the style of {sen}. {ISO}",
                                       bg="each on its own grass tile on a flat light background #EFE9DF",
                                       avoid_extra="perspective or fisheye, crooked edges, people, animals, signs "
                                                   "with writing")})
    return {"code": "G4", "title": "4. Город B — здания по стадиям и декор (изометрия 2:1)", "cat": "buildings",
            "samples": ["ref-gorod-ugol-b.png", "raskladka-zdaniya-izometriya.png", "obrazec-gorod-dekor.png"],
            "note": "Тексты зданий — из раунда B5. Приложить скриншот города B и схему плитки: здание стоит ровно на "
                    "одной ромбовидной клетке 2:1.",
            "items": items}


def _economy(repo: Path) -> dict:
    """content/economy.json of the app branch (this docs branch carries an older copy)."""
    try:
        out = subprocess.run(["git", "show", "origin/feat/world-v2:content/economy.json"], cwd=repo,
                             capture_output=True, check=True).stdout
        return json.loads(out.decode("utf-8"))
    except (subprocess.CalledProcessError, OSError, ValueError):
        return json.loads((repo / "content/economy.json").read_text(encoding="utf-8"))


def group_food(repo: Path) -> dict:
    serve = ["on a simple plate", "in a bowl on a small tray", "on a plate with a fork and a napkin"]
    rows = [(o["name"], f"a dish «{o['name']}» (draw exactly what the Russian name says)", serve)
            for o in _economy(repo)["food"]["options"]]
    sp = "a single food icon sprite for the fridge and the food shop, seen slightly from above like the sample -"
    return {"code": "G5", "title": f"5. Еда — все {len(rows)} блюд из economy.json", "cat": "other",
            "samples": ["obrazec-eda.png"],
            "note": "Названия — как в content/economy.json → food.options. Образец — нынешние картинки блюд.",
            "items": _items("G5", rows, sprite=sp, refs=["obrazec-eda.png"], extra_avoid="people, hands")}


def group_hud(repo: Path) -> dict:
    sp = ("a small HUD icon for the top bar of the game (read at 18-24 px: bold simple shape, few colours), "
          "pixel art like the sample -")
    rows = [("Монета", "a coin (money)", ["a gold coin with a simple star", "a stack of two coins",
                                          "a coin with a shine"]),
            ("Молния", "a lightning bolt (energy)", ["a yellow bolt", "a bolt with a glow", "a bolt in a circle"]),
            ("Настроение", "a smiling face (mood)", ["a round pink smile", "a heart with a smile",
                                                    "a sun with a smile"]),
            ("Копилка", "a piggy bank (savings)", ["a pink piggy bank side view", "a jar with coins",
                                                    "a piggy with a coin going in"]),
            ("Флажок цели", "a goal flag", ["a small red flag on a pole", "a flag with a star",
                                            "a checkered finish flag"])]
    return {"code": "G6", "title": "6. Иконки HUD (пиксель-арт)", "cat": "other",
            "samples": ["obrazec-eda.png", "obrazec-mebel-dekor.png"],
            "note": "Иконки ряда показателей: монеты, копилка, энергия, настроение, флажок цели. Должны читаться "
                    "на 18–24 px — крупная простая форма.",
            "items": _items("G6", rows, sprite=sp, refs=["obrazec-eda.png"],
                            extra_avoid="thin details, more than 4-5 colours")}


SPECIES = {"finni-a1": ("Росток", "a small leaf-sprout creature"), "finni-a2": ("Енот", "a young raccoon"),
           "finni-a3": ("Бурундук", "a young chipmunk")}
ANIM = [("шаг — 4 кадра", "a walk cycle, 4 frames in a 2x2 grid in reading order (contact, down, passing, up), "
                          "side view facing right, same size and same ground line in every frame"),
        ("сон", "sleeping, 4 variants in a 2x2 grid - curled up asleep on the floor or sitting with closed eyes"),
        ("радость", "joy, 4 variants in a 2x2 grid - jumping with arms up, a happy smile, small sparkles")]


def group_finni(repo: Path) -> dict:
    items, n = [], 0
    for sp, (ru, en) in SPECIES.items():
        for look in range(1, 5):
            ref = f"obrazec-{sp}-{look}.png"
            for aru, aen in ANIM:
                n += 1
                items.append({"code": f"G7-{n}", "title": f"{ru}, облик {look} · {aru}", "refs": [ref],
                              "prompt": f"Generate image: {GAME} Picture: sprite frames of Finni, the main character "
                                        f"- {en} in clothes - SAME CHARACTER AS ATTACHED: same species, face, colours, "
                                        f"clothes, backpack and proportions, same pixel size. Frames: {aen}. Each "
                                        f"frame on a plain flat light background #EFE9DF, full body, nothing cut "
                                        f"off. {STYLE} {AVOID}, a different character, changed clothes or colours, "
                                        f"extra limbs, letters such as 'z'."})
    return {"code": "G7", "title": "7. Финни — шаг, сон, радость для всех 12 обликов", "cat": "finni",
            "samples": [f"obrazec-{sp}-1.png" for sp in SPECIES],
            "note": "3 вида × 4 облика. Приложить нынешний спрайт облика (он указан в каждом промпте) — «тот же "
                    "персонаж». Кадры шага потом режет скрипт сетки 2×2.",
            "items": items}


GROUPS = [group_rooms, group_furniture, group_work, group_city, group_food, group_hud, group_finni]


def build_all(repo: Path) -> list[dict]:
    groups = [g(repo) for g in GROUPS]
    # Code first, as a bracketed label the model ignores: the result can be matched to its prompt.
    for g in groups:
        for it in g["items"]:
            it["prompt"] = f"[{it['code']}] {it['prompt']}"
    flat = [dict(it, group=g["code"]) for g in groups for it in g["items"]]
    (repo / "docs/prompts/vse-29-09.json").write_text(json.dumps(flat, ensure_ascii=False, indent=1) + "\n",
                                                      encoding="utf-8")
    lines = []
    for g in groups:
        lines.append(f"# {g['title']}")
        for it in g["items"]:
            lines += [f"{it['code']} — {it['title']} (приложить: {', '.join(it['refs'])})", it["prompt"], ""]
    (repo / "docs/prompts/vse-29-09.txt").write_text("\n".join(lines), encoding="utf-8")
    return groups


def codes(repo: Path) -> list[str]:
    return [it["code"] for g in build_all(repo) for it in g["items"]]


# Inline upload per prompt: the same name scheme and endpoint as upload.html (tools/site/pages_prompts.py).
JS_UPLOAD = r"""<script>
function safe(n){return n.normalize('NFKD').replace(/[^A-Za-z0-9._-]+/g,'-').replace(/-+/g,'-').slice(-60)}
document.querySelectorAll('button.up[data-code]').forEach(b=>{
  const inp=b.nextElementSibling, st=inp.nextElementSibling;
  b.addEventListener('click',()=>inp.click());
  inp.addEventListener('change',async()=>{
    const fs=[...inp.files]; if(!fs.length) return; let ok=0, err='';
    for(const f of fs){
      const ext=(f.name.match(/\.(png|jpe?g|webp|gif)$/i)||[''])[0].toLowerCase();
      if(!ext){err='не картинка: '+f.name;continue}
      const ts=new Date().toISOString().replace(/[-:T]/g,'').slice(0,14);
      const name=b.dataset.code+'__'+ts+'__'+safe(f.name.replace(/\.[^.]+$/,''))+ext;
      st.textContent='Загружаю '+f.name+'…';
      try{const r=await fetch('uploads/'+b.dataset.cat+'/'+name,{method:'PUT',body:f});
        if(r.ok) ok++;
        else err='ошибка '+r.status+' на '+f.name}catch(e){err='сеть: '+e.message}
    }
    st.textContent='Загружено '+ok+(err?' · '+err:''); st.style.color=err?'#b3261e':''; inp.value='';
    refresh([b.dataset.cat]);
  });
});
// Files already uploaded for each prompt: thumbnails with «Удалить» and «Перенести» (another code).
const CODECAT={}; document.querySelectorAll('.uf').forEach(d=>CODECAT[d.dataset.code]=d.dataset.cat);
function esc(t){return t.replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'})[c])}
async function refresh(cats){
  for(const c of cats) await FU.list(c,true);
  document.querySelectorAll('.uf').forEach(d=>{
    if(!cats.includes(d.dataset.cat)) return;
    const mine=(FU.cache[d.dataset.cat]||[]).filter(x=>FU.codeOf(x.name)===d.dataset.code);
    d.innerHTML=mine.length?'<span style="font-size:13px">Загружено по этому номеру:</span>':'';
    for(const x of mine){const u='uploads/'+d.dataset.cat+'/'+encodeURIComponent(x.name);
      d.insertAdjacentHTML('beforeend',`<figure data-name="${esc(x.name)}"><a href="${u}" target="_blank"><img src="${u}" alt="" loading="lazy"></a>`+
        `<button class="fdel">Удалить</button><button class="fmove">Перенести</button></figure>`)}
  });
}
document.addEventListener('click',async e=>{
  const bt=e.target.closest('.uf button'); if(!bt) return;
  const d=bt.closest('.uf'), name=bt.closest('figure').dataset.name, cat=d.dataset.cat;
  try{
    const done=bt.classList.contains('fdel')?await FU.del(cat,name):await FU.move(cat,name,c=>CODECAT[c]||null);
    if(done) await refresh([...new Set(Object.values(CODECAT))]);
  }catch(err){d.insertAdjacentHTML('afterbegin',`<span style="color:#b3261e">${esc(err.message)}</span> `)}
});
refresh([...new Set(Object.values(CODECAT))]);
</script>"""


def build_page(repo: Path, out: Path, page, js_copy: str) -> None:
    groups = build_all(repo)
    (out / "prompts").mkdir(exist_ok=True)
    shutil.copy2(repo / "docs/prompts/vse-29-09.txt", out / "prompts" / "vse-29-09.txt")
    total = sum(len(g["items"]) for g in groups)
    toc = " · ".join(f'<a href="#{g["code"]}">{html.escape(g["title"].split(" — ")[0])} ({len(g["items"])})</a>'
                     for g in groups)
    body = ('<h1>Все промпты для генерации</h1><p class="lead">Ручная генерация в ChatGPT: приложить образец '
            'стиля группы (палитру берём из него), вставить промпт целиком — одна строка, в ней уже всё. '
            'Каждый промпт даёт 4 варианта сеткой 2×2. Результат — кнопкой «Загрузить файл» рядом с промптом: '
            f'файл сразу уйдёт в загрузки с номером этого промпта (все загрузки — <a href="upload.html">здесь</a>).</p><p>{total} промптов · {toc} · '
            '<a class="dl" href="prompts/vse-29-09.txt" download>все одним .txt</a> · '
            '<a class="dl" href="prompts/refs.zip" download>все образцы zip</a></p>')
    i = 0
    for g in groups:
        samples = "".join(f'<a href="prompts/refs/{r}" download><img src="prompts/refs/{r}" alt="{r}" '
                          f'loading="lazy" style="height:120px">{r}</a>' for r in g["samples"])
        body += (f'<h2 id="{g["code"]}" style="border-top:1px solid var(--line);padding-top:16px">'
                 f'{html.escape(g["title"])}</h2><p>{html.escape(g["note"])}</p>'
                 f'<div class="refs"><span style="font-size:13px">Образец стиля:</span>{samples}</div>')
        for it in g["items"]:
            i += 1
            refs = "".join(f'<a href="prompts/refs/{r}" download><img src="prompts/refs/{r}" alt="{r}" '
                           f'loading="lazy">{r}</a>' for r in it["refs"])
            body += (f'<div class="pr" id="{it["code"]}"><div class="head"><b>{it["code"]} · '
                     f'{html.escape(it["title"])}</b><span><button class="copy" data-for="a{i}">Копировать</button> '
                     f'<button class="up" data-cat="{g["cat"]}" data-code="{it["code"]}">Загрузить файл</button>'
                     f'<input type="file" accept="image/*" multiple hidden> <span class="ust"></span></span></div>'
                     f'<div class="refs"><span style="font-size:13px">Приложить:</span>{refs}</div>'
                     f'<pre id="a{i}">{html.escape(it["prompt"])}</pre>'
                     f'<div class="uf" data-cat="{g["cat"]}" data-code="{it["code"]}"></div></div>')
    (out / "prompts-all.html").write_text(page("Все промпты", body + js_copy + JS_FILES + JS_UPLOAD),
                                          encoding="utf-8")
    print(f"prompts-all: {total} prompts in {len(groups)} groups")
