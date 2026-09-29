"""Two extra pages for the team site: prompts with references (copy button) and uploads by category.

Uploads go to /uploads/<category>/ on the same host: nginx WebDAV PUT behind the same secret-key
check (tools/site/nginx-finni.conf), stored in /opt/finni-data so a site deploy never wipes them.
Only images are accepted there; listing comes from nginx autoindex in JSON.
"""
import html
import json
import shutil
import zipfile

from uploads_js import JS_FILES
from pathlib import Path

CATEGORIES = [("finni", "Финни"), ("pets", "Питомцы"), ("buildings", "Здания"), ("rooms", "Комнаты"),
              ("decor", "Декор и аксессуары"), ("other", "Другое")]
CAT_OF_CODE = {"F": "finni", "C": "pets", "L": "pets", "B": "buildings", "R": "rooms"}

JS_COPY = """<script>
document.querySelectorAll('button.copy').forEach(b=>b.addEventListener('click',async()=>{
  const t=document.getElementById(b.dataset.for).innerText;
  try{await navigator.clipboard.writeText(t);b.textContent='Скопировано';}catch(e){
    const r=document.createRange();r.selectNodeContents(document.getElementById(b.dataset.for));
    const s=getSelection();s.removeAllRanges();s.addRange(r);b.textContent='Выделено: Ctrl+C';}
  setTimeout(()=>b.textContent='Копировать',1800);}));
</script>"""

CSS_EXTRA = """
.pr{background:var(--panel);border:1px solid var(--line);border-radius:var(--r);padding:14px;margin:10px 0;display:grid;gap:8px}
.pr .head{display:flex;justify-content:space-between;gap:10px;flex-wrap:wrap;align-items:baseline}
.pr pre{white-space:pre-wrap;background:var(--code);padding:10px;border-radius:6px;margin:0;font-size:13px;max-height:9em;overflow:auto}
.refs{display:flex;gap:8px;flex-wrap:wrap}
.refs a{display:flex;flex-direction:column;align-items:center;gap:2px;font-size:12px;text-decoration:none}
.refs img{height:64px;width:auto;border-radius:4px;border:1px solid var(--line);image-rendering:pixelated;background:#efe9df}
button.copy,button.up{border:1px solid var(--accent);background:var(--accent);color:#fff;border-radius:6px;padding:6px 12px;font:inherit;font-size:14px;cursor:pointer}
.upl{background:var(--panel);border:1px solid var(--line);border-radius:var(--r);padding:14px;display:grid;gap:10px;max-width:640px}
.upl label{display:grid;gap:4px;font-size:14px}
.upl select,.upl input{font:inherit;padding:6px;border:1px solid var(--line);border-radius:6px;background:var(--bg);color:var(--ink)}
.gal{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:10px}
.gal figure{margin:0;background:var(--panel);border:1px solid var(--line);border-radius:var(--r);padding:8px;display:grid;gap:4px;font-size:12px;overflow-wrap:anywhere}
.gal img{width:100%;height:auto;image-rendering:pixelated;background:#efe9df;border-radius:4px}
#status{font-size:14px;color:var(--muted)}
.uf{display:flex;gap:8px;flex-wrap:wrap;align-items:flex-end}
.uf figure{margin:0;display:grid;gap:2px;justify-items:center}
.uf img{height:64px;width:auto;border-radius:4px;border:1px solid var(--line);image-rendering:pixelated;background:#efe9df}
.uf button,.gal button{font:inherit;font-size:12px;padding:2px 6px;border:1px solid var(--line);border-radius:4px;background:var(--bg);color:var(--ink);cursor:pointer}
"""


# Rounds, newest first: (json, txt, heading). Picks: code -> mark shown next to the prompt.
ROUNDS = [("zdaniya-b-29-09", "Раунд 5 (29.09): здания для города B — изометрия 2:1, как на карте (делать сейчас)"),
          ("komnaty-29-09", "Раунд 4 (29.09): комнаты — квадрат, расстановка по схеме Дениса (делать сейчас)"),
          ("obrazcy-stilya-3", "Раунд 3: комнаты по стадиям — альбомные, стиль S3 (делать сейчас)"),
          ("obrazcy-stilya-2", "Раунд 2: Финни-существо (мальчик + девочка) и здания Москвы (делать сейчас)"),
          ("obrazcy-stilya", "Раунд 1: 5 категорий × 5 стилей")]
PICKS = {"F-S1": "✅ выбран", "C-S2": "✅ выбран", "L-S5": "✅ выбран", "R-S3": "✅ выбран", "L-S4": "❌ худший"}


def all_codes(repo: Path) -> list[str]:
    return [d["code"] for name, _ in ROUNDS for d in json.loads((repo / f"docs/prompts/{name}.json").read_text(encoding="utf-8"))]


def build_prompts(repo: Path, out: Path, page) -> None:
    refs_src = repo / "docs/prompts/refs"
    refs_dst = out / "prompts" / "refs"
    refs_dst.mkdir(parents=True)
    for f in refs_src.iterdir():
        shutil.copy2(f, refs_dst / f.name)
    with zipfile.ZipFile(out / "prompts" / "refs.zip", "w", zipfile.ZIP_DEFLATED) as z:
        for f in sorted(refs_src.iterdir()):
            z.write(f, f.name)
    for name, _ in ROUNDS:
        shutil.copy2(repo / f"docs/prompts/{name}.txt", out / "prompts" / f"{name}.txt")

    body = ('<p class="lead"><b>Все промпты для генерации одной страницей — <a href="prompts-all.html">'
            'здесь</a>.</b></p><h1>Промпты: пробные раунды стилей</h1><p class="lead">5 категорий × одни и те же 5 стилей (S1–S5). '
            'Для каждого промпта: приложить указанные картинки, вставить текст целиком в ChatGPT. Выбираем по стилю на категорию, '
            'дальше все варианты — в нём. Результат — в <a href="upload.html">Загрузки</a> с кодом промпта.</p>'
            '<p><a class="dl" href="prompts/refs.zip" download>Все референсы одним zip</a> '
            + " ".join(f'<a class="dl" href="prompts/{n}.txt" download>{n}.txt</a>' for n, _ in ROUNDS)
            + ' <a class="dl" href="prompts/refs/SOURCES.md" download>Откуда фото и лицензии</a></p>')
    i = 0
    for name, heading in ROUNDS:
      data = json.loads((repo / f"docs/prompts/{name}.json").read_text(encoding="utf-8"))
      body += f'<h2 style="border-top:1px solid var(--line);padding-top:16px">{html.escape(heading)}</h2>'
      cat = None
      for d in data:
        i += 1
        if d["cat"] != cat:
            cat = d["cat"]
            body += f'<h3>{html.escape(d["title"])}</h3>'
        refs = "".join(f'<a href="prompts/refs/{r}" download><img src="prompts/refs/{r}" alt="{r}" loading="lazy">{r}</a>'
                       for r in d["refs"])
        body += (f'<div class="pr" id="{d["code"]}"><div class="head"><b>{d["code"]} · {html.escape(d["style"])} {PICKS.get(d["code"], "")}</b>'
                 f'<button class="copy" data-for="p{i}">Копировать</button></div>'
                 f'<div class="refs"><span style="font-size:13px">Приложить:</span>{refs}</div>'
                 f'<pre id="p{i}">{html.escape(d["prompt"])}</pre></div>')
    (out / "prompts.html").write_text(page("Промпты", body + JS_COPY), encoding="utf-8")


def build_upload(out: Path, page, codes: list[str]) -> None:
    opts = "".join(f'<option value="{k}">{v}</option>' for k, v in CATEGORIES)
    code_opts = '<option value="">— без кода —</option>' + "".join(f"<option>{c}</option>" for c in codes)
    body = f"""<h1>Загрузки</h1><p class="lead">Сюда — результаты генераций по категориям. Только картинки (PNG, JPG, WEBP, GIF), до 25 МБ.
Выбери категорию и код промпта, если картинка по промпту: имя файла соберётся само, и потом видно, из какого промпта что вышло.</p>
<div class="upl"><label>Категория<select id="cat">{opts}</select></label>
<label>Код промпта<select id="code">{code_opts}</select></label>
<label>Файлы<input type="file" id="files" accept="image/png,image/jpeg,image/webp,image/gif" multiple></label>
<div><button class="up" id="go">Загрузить</button> <span id="status"></span></div></div>
<h2 id="gtitle">Загружено</h2><div class="gal" id="gal"></div>
<script>
const $=s=>document.querySelector(s);
const CAT={json.dumps(dict(CATEGORIES), ensure_ascii=False)};
function safe(n){{return n.normalize('NFKD').replace(/[^A-Za-z0-9._-]+/g,'-').replace(/-+/g,'-').slice(-60)}}
async function list(){{
  const c=$('#cat').value; $('#gtitle').textContent='Загружено · '+CAT[c]; const g=$('#gal'); g.innerHTML='';
  const r=await fetch('uploads/'+c+'/',{{cache:'no-store'}}); if(!r.ok){{g.textContent='Пока пусто';return}}
  const items=(await r.json()).filter(x=>x.type==='file').sort((a,b)=>Date.parse(b.mtime)-Date.parse(a.mtime));
  if(!items.length){{g.textContent='Пока пусто';return}}
  for(const it of items){{const u='uploads/'+c+'/'+encodeURIComponent(it.name);
    g.insertAdjacentHTML('beforeend',`<figure><a href="${{u}}" target="_blank"><img src="${{u}}" loading="lazy" alt=""></a><span>${{it.name}}</span><a href="${{u}}" download>скачать</a><span><button data-a="del" data-n="${{it.name}}">Удалить</button> <button data-a="move" data-n="${{it.name}}">Перенести</button></span></figure>`)}}
}}
$('#go').onclick=async()=>{{
  const fs=[...$('#files').files]; if(!fs.length){{$('#status').textContent='Выбери файлы';return}}
  const c=$('#cat').value, code=$('#code').value; let ok=0;
  for(const f of fs){{
    const ext=(f.name.match(/\\.(png|jpe?g|webp|gif)$/i)||[''])[0].toLowerCase();
    if(!ext){{$('#status').textContent='Пропущен не-картинка: '+f.name;continue}}
    const ts=new Date().toISOString().replace(/[-:T]/g,'').slice(0,14);
    const name=(code?code+'__':'')+ts+'__'+safe(f.name.replace(/\\.[^.]+$/,''))+ext;
    $('#status').textContent='Загружаю '+f.name+'…';
    const r=await fetch('uploads/'+c+'/'+name,{{method:'PUT',body:f}});
    if(r.ok) ok++; else $('#status').textContent='Ошибка '+r.status+' на '+f.name;
  }}
  $('#status').textContent='Загружено: '+ok+' из '+fs.length; $('#files').value=''; list();
}};
{{const q=new URLSearchParams(location.search);const qc=q.get('cat'),qk=q.get('code');
  if(qc&&CAT[qc])$('#cat').value=qc;
  if(qk&&[...$('#code').options].some(o=>o.value===qk))$('#code').value=qk;}}
$('#gal').onclick=async e=>{{const b=e.target.closest('button[data-a]');if(!b)return;const c=$('#cat').value;
  try{{const ok=b.dataset.a==='del'?await FU.del(c,b.dataset.n):await FU.move(c,b.dataset.n,null);if(ok)list()}}
  catch(err){{$('#status').textContent=err.message}}}};
$('#cat').onchange=list; $('#code').onchange=()=>{{const v=$('#code').value;const m={json.dumps(CAT_OF_CODE)};if(v)$('#cat').value=m[v[0]]||'other';list()}};
list();
</script>"""
    (out / "upload.html").write_text(page("Загрузки", JS_FILES + body), encoding="utf-8")
