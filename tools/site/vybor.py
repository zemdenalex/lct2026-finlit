"""Page «Выбор»: every uploaded generation, grouped by prompt code, with 2×2 sheets cut into four tiles а б в г.

The team compares the variants and presses «выбрать» on a tile. The pick is stored as
/uploads/picks/<CODE>.txt ("G1-3в <file name>"), a WebDAV PUT behind the site key (nginx-finni-uploads.conf), so the
agents that put art into the game read the picks from the server instead of from the chat.
Tiles are cut in the browser (canvas), so nothing is preprocessed on the server.
"""
import json

CATS = ["rooms", "buildings", "decor", "other", "finni", "pets"]

JS = r"""<script>
const T=__TITLES__, CATS=__CATS__, L=['а','б','в','г'];
const box=document.getElementById('vy');
function natural(a,b){const p=s=>s.split(/(\d+)/).map(x=>/^\d+$/.test(x)?+x:x);const x=p(a),y=p(b);
  for(let i=0;i<Math.min(x.length,y.length);i++){if(x[i]!==y[i])return x[i]<y[i]?-1:1}return x.length-y.length}
async function ls(dir){const r=await fetch('uploads/'+dir+'/',{cache:'no-store'});return r.ok?(await r.json()).filter(x=>x.type==='file'):[]}
function tile(img,q,w){const c=document.createElement('canvas');const hw=img.naturalWidth/2,hh=img.naturalHeight/2;
  c.width=w;c.height=Math.round(w*hh/hw);const x=c.getContext('2d');x.imageSmoothingEnabled=false;
  if(q<0)x.drawImage(img,0,0,img.naturalWidth,img.naturalHeight,0,0,c.width,c.height);
  else x.drawImage(img,(q%2)*hw,(q>>1)*hh,hw,hh,0,0,c.width,c.height);return c}
// Votes: one file per prompt code and voter, picks/<CODE>--<voter>.txt = "<CODE><tile> <file>".
const V={denis:'Денис',alina:'Алина',nastya:'Настя',sasha:'Саша'};
let me=null;try{me=localStorage.getItem('finni-voter')}catch(e){}
const VOTES={};  // code -> {voter: label}
async function loadVotes(){for(const f of await ls('picks')){const m=f.name.match(/^(.+)--([a-z]+)\.txt$/);if(!m)continue;
  const r=await fetch('uploads/picks/'+encodeURIComponent(f.name),{cache:'no-store'});
  if(r.ok){const t=(await r.text()).trim().split(' ')[0];(VOTES[m[1]]=VOTES[m[1]]||{})[m[2]]=t.slice(m[1].length)}}}
function winner(code){const v=VOTES[code]||{},n={};for(const k in v)n[v[k]]=(n[v[k]]||0)+1;
  const top=Math.max(0,...Object.values(n));const best=Object.keys(n).filter(l=>n[l]===top);
  if(!best.length)return '';return best.length>1&&v.denis&&best.includes(v.denis)?v.denis:best[0]}
function paint(code){const v=VOTES[code]||{},w=winner(code);
  document.querySelectorAll('[data-code="'+code+'"] .t').forEach(d=>{const l=d.dataset.l;
    const who=Object.keys(v).filter(k=>v[k]===l).map(k=>V[k]||k);
    d.querySelector('.who').textContent=who.length?who.length+': '+who.join(', '):'';
    d.classList.toggle('on',!!w&&l===w);d.classList.toggle('mine',!!me&&v[me]===l)});
  document.getElementById('p-'+code).textContent=w?'лидирует: '+code+w+' ('+Object.keys(v).length+' голос.)':'голосов нет';}
async function choose(code,label,file){
  if(!me){alert('Сначала выберите, кто голосует, — вверху страницы');window.scrollTo(0,0);return}
  const r=await fetch('uploads/picks/'+encodeURIComponent(code)+'--'+me+'.txt',{method:'PUT',body:code+label+' '+file});
  if(!r.ok){alert('Не сохранилось: ошибка '+r.status);return}
  (VOTES[code]=VOTES[code]||{})[me]=label;paint(code);
}
function voterBar(){const b=document.getElementById('who');b.innerHTML='Кто голосует: ';
  for(const k in V){const x=document.createElement('button');x.textContent=V[k];x.className=k===me?'sel':'';
    x.onclick=()=>{me=k;try{localStorage.setItem('finni-voter',k)}catch(e){}voterBar();document.querySelectorAll('.code').forEach(s=>paint(s.dataset.code))};b.append(x)}}
(async()=>{
  voterBar();await loadVotes();const by={};
  for(const cat of CATS){for(const f of await ls(cat)){const i=f.name.indexOf('__');const code=i>0?f.name.slice(0,i):'без номера';
    (by[code]=by[code]||[]).push({cat,name:f.name,mtime:f.mtime})}}
  const codes=Object.keys(by).sort(natural);
  if(!codes.length){box.textContent='Загрузок пока нет';return}
  document.getElementById('cnt').textContent=codes.length+' номеров, '+codes.reduce((s,c)=>s+by[c].length,0)+' файлов';
  box.textContent='';let group='';
  for(const code of codes){
    const g=code.split('-')[0];if(g!==group){group=g;const h=document.createElement('h2');h.textContent=T[g]||g;box.append(h)}
    const sec=document.createElement('section');sec.className='code';sec.dataset.code=code;sec.id=code;
    sec.innerHTML='<h3>'+code+' <small>'+(T[code]||'')+'</small></h3><div class="pick" id="p-'+code+'"></div>';
    box.append(sec);paint(code);
    by[code].sort((a,b)=>new Date(b.mtime)-new Date(a.mtime)).forEach((f,n)=>{
      const row=document.createElement('div');row.className='file';
      const pre=by[code].length>1?String.fromCharCode(49+n):'';  // several files: tiles are 1а, 2в …
      row.innerHTML='<div class="fn">'+(pre?'файл '+pre+' · ':'')+f.name+'</div><div class="tiles"></div>';sec.append(row);
      const img=new Image();img.onload=()=>{
        const tl=row.querySelector('.tiles');
        [[-1,'0'],[0,'а'],[1,'б'],[2,'в'],[3,'г']].forEach(([q,l])=>{
          const lab=pre+l, d=document.createElement('div');d.className='t';d.dataset.l=lab;
          d.append(tile(img,q,q<0?220:160));
          const b=document.createElement('button');b.textContent=(q<0?'целиком ':'')+code+lab+' — голос';
          b.onclick=()=>choose(code,lab,f.name);d.append(b);
          const w=document.createElement('div');w.className='who';d.append(w);tl.append(d)});
        paint(code);
      };img.src='uploads/'+f.cat+'/'+encodeURIComponent(f.name);
    });
  }
  if(location.hash){const e=document.getElementById(location.hash.slice(1));if(e)e.scrollIntoView()}
})();
</script>"""

CSS = """<style>
.code{border-top:1px solid var(--line);padding:10px 0}.code h3{margin:4px 0}.code h3 small{color:var(--muted);font-weight:400}
.pick{font-weight:700;color:var(--accent);margin:2px 0 6px}.fn{font-size:13px;color:var(--muted);margin:6px 0 4px;overflow-wrap:anywhere}
.tiles{display:flex;flex-wrap:wrap;gap:8px;align-items:flex-start}
.t{display:flex;flex-direction:column;gap:4px;border:2px solid transparent;border-radius:8px;padding:3px;background:var(--panel)}
.t.on{border-color:var(--accent)}.t canvas{max-width:100%;height:auto;image-rendering:pixelated;border-radius:6px;background:repeating-conic-gradient(#ccc 0 25%,#fff 0 50%) 0 0/16px 16px}
.t button{font:inherit;font-size:14px;padding:6px 8px;border-radius:6px;border:1px solid var(--line);background:var(--code);color:var(--ink);cursor:pointer}
.t.on button{background:var(--accent);color:#fff}.t.mine{box-shadow:0 0 0 3px #f2c84b}.who{font-size:13px;color:var(--muted);min-height:18px}
#who{position:sticky;top:0;z-index:2;background:var(--bg);padding:8px 0;display:flex;flex-wrap:wrap;gap:6px;align-items:center;font-weight:700}
#who button{font:inherit;padding:6px 12px;border-radius:6px;border:1px solid var(--line);background:var(--panel);color:var(--ink);cursor:pointer}#who button.sel{background:var(--accent);color:#fff}
@media (max-width:420px){.t canvas{width:140px}}
</style>"""


def build_page(repo, out, page):
    rows = json.loads((repo / "docs/prompts/vse-29-09.json").read_text(encoding="utf-8"))
    titles = {r["code"]: r["title"] for r in rows}
    import prompts_all  # group titles («G1» → «1. Комнаты …») live with the prompt groups
    for g in prompts_all.build_all(repo):
        titles[g["code"]] = g["title"]
    js = JS.replace("__TITLES__", json.dumps(titles, ensure_ascii=False)).replace("__CATS__", json.dumps(CATS))
    body = (CSS + '<h1>Выбор вариантов</h1><p class="lead">Все загрузки по номерам промптов. Сетка 2×2 нарезана на '
            'плитки а, б, в, г (слева направо, сверху вниз), «0» — картинка целиком. Выберите себя вверху и жмите «голос» под '
            'плиткой: у каждого один голос на номер, его можно менять. Синяя рамка — лидер (при ничьей решает голос '
            'Дениса), жёлтая — ваш голос. Голоса сразу видят агенты; голосование до 21:45. Если у номера несколько файлов, плитки подписаны 1а, 2в … (1 — '
            'самый свежий). <span id="cnt"></span></p><div id="who"></div><div id="vy">Загружаю…</div>' + js)
    (out / "vybor.html").write_text(page("Выбор", body), encoding="utf-8")
