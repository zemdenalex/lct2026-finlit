'use strict';
// Team admin: every link the survey was sent out with, its answer counts and shortlinks.
// The key comes from this page's own URL; the server checks it on every call.

const $ = s => document.querySelector(s);
const esc = s => String(s).replace(/[&<>"]/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;'}[c]));
const KEY = new URLSearchParams(location.search).get('k') || '';
const api = (path, body) => fetch(path + '?k=' + encodeURIComponent(KEY), body ? {method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify(body)} : {})
  .then(async r => r.ok ? r.json() : Promise.reject(new Error(await r.text())));
const abs = p => location.origin + p;
const when = t => t && !t.startsWith('0001') ? new Date(t).toLocaleString('ru-RU', {timeZone: 'Europe/Moscow', day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit'}) : '—';

// Tag suggestion from a Russian name: «Жуковский лицей №14, 3А» → zhuk-l14-3a.
const TR = {а:'a',б:'b',в:'v',г:'g',д:'d',е:'e',ё:'e',ж:'zh',з:'z',и:'i',й:'y',к:'k',л:'l',м:'m',н:'n',о:'o',п:'p',р:'r',с:'s',т:'t',у:'u',ф:'f',х:'h',ц:'ts',ч:'ch',ш:'sh',щ:'sch',ъ:'',ы:'y',ь:'',э:'e',ю:'yu',я:'ya'};
const ABBR = {лицей: 'l', школа: 'sch', гимназия: 'g', класс: '', гбоу: '', моу: '', мбоу: '', сош: 'sch', чат: 'chat', родители: 'rod', учителя: 'uch'};
function suggest(name) {
  const words = name.toLowerCase().replace(/№/g, ' ').split(/[^a-zа-яё0-9]+/).filter(Boolean);
  const out = [];
  for (let i = 0; i < words.length; i++) {
    const w = words[i];
    if (w in ABBR) { if (ABBR[w]) { const next = words[i + 1]; if (next && /^\d+$/.test(next)) { out.push(ABBR[w] + next); i++; } else out.push(ABBR[w]); } continue; }
    const lat = [...w].map(c => TR[c] ?? c).join('');
    out.push(/^\d/.test(w) ? lat : lat.slice(0, 4));
  }
  return out.join('-').replace(/[^a-z0-9-]/g, '').slice(0, 24).replace(/-+$/, '');
}
let tagTouched = false;
$('#name').oninput = () => { if (!tagTouched) $('#tag').value = suggest($('#name').value); };
$('#tag').oninput = () => { tagTouched = true; };

function urlRow(label, url) {
  return `<div class="url"><span class="meta">${label}</span><code>${esc(url)}</code><button class="btn sm" type="button" data-copy="${esc(url)}">Копировать</button></div>`;
}
function item(l) {
  const survey = abs('/s/' + l.tag);
  const results = l.code ? abs('/r/' + l.code) : (l.results ? abs(l.results) : '');
  const title = l.known ? esc(l.name) : (l.tag ? '<span class="meta">без названия</span>' : '<span class="meta">без метки</span>');
  return `<article class="card item${l.archived ? ' arch' : ''}" data-tag="${esc(l.tag)}">
    <div><h3>${title}</h3><span class="tag">${l.tag ? esc(l.tag) : 'обычная ссылка без ?s='}</span>
      <p class="meta">${l.known ? 'создана ' + when(l.created) + ' · ' : ''}последний ответ ${when(l.last)}</p></div>
    <div class="stats"><div><b>${l.n || 0}</b><span>начали</span></div><div><b>${l.done || 0}</b><span>дошли до конца</span></div>${l.excluded ? `<div><b>${l.excluded}</b><span>исключено</span></div>` : ''}</div>
    ${l.tag ? `<div class="urls">${urlRow('Опрос', survey)}${results ? urlRow('Итоги', results) : ''}${l.half ? urlRow('Половина', abs(l.half)) : ''}</div>` : ''}
    <div class="acts">
      ${results ? `<a class="btn sm" href="${esc(results)}" target="_blank" rel="noopener">Открыть итоги</a>` : ''}
      ${l.known ? `<button class="btn sm" type="button" data-act="rename">Переименовать</button>
        <button class="btn sm" type="button" data-act="${l.archived ? 'unarch' : 'arch'}">${l.archived ? 'Вернуть из архива' : 'В архив'}</button>`
        : l.tag ? '<button class="btn sm" type="button" data-act="adopt">Дать название</button>' : ''}
    </div></article>`;
}

let LIST = [];
function draw() {
  const live = LIST.filter(l => !l.archived).sort((a, b) => (b.known - a.known) || String(b.created || '').localeCompare(String(a.created || '')) || b.n - a.n);
  const arch = LIST.filter(l => l.archived);
  $('#list').innerHTML = live.length ? live.map(item).join('') : '<p class="meta">Ссылок пока нет.</p>';
  $('#arch').innerHTML = arch.map(item).join('');
  $('#arch-box').hidden = !arch.length;
  const sum = k => LIST.reduce((a, l) => a + (l[k] || 0), 0);
  $('#totals').innerHTML = `<span>Ссылок: <b>${LIST.filter(l => l.known && !l.archived).length}</b></span><span>Начали: <b>${sum('n')}</b></span><span>Дошли до конца: <b>${sum('done')}</b></span>`;
}
const load = () => api('api/links').then(l => { LIST = l; draw(); }).catch(() => { $('#list').innerHTML = '<p class="err">Не удалось загрузить. Проверьте ссылку с ключом.</p>'; });

$('#new').onsubmit = e => {
  e.preventDefault();
  $('#new-err').textContent = '';
  api('api/links', {name: $('#name').value, tag: $('#tag').value.trim().toLowerCase()})
    .then(() => { $('#new').reset(); tagTouched = false; return load(); })
    .catch(err => { $('#new-err').textContent = err.message; });
};

document.body.addEventListener('click', e => {
  const c = e.target.closest('[data-copy]');
  if (c) { navigator.clipboard.writeText(c.dataset.copy).then(() => { c.textContent = 'Скопировано'; setTimeout(() => { c.textContent = 'Копировать'; }, 1500); }, () => {}); return; }
  const a = e.target.closest('[data-act]');
  if (!a) return;
  const tag = a.closest('[data-tag]').dataset.tag, l = LIST.find(x => x.tag === tag);
  let req;
  if (a.dataset.act === 'rename') { const n = prompt('Новое название', l.name); if (!n) return; req = api('api/links', {update: true, tag, name: n}); }
  if (a.dataset.act === 'adopt') { const n = prompt(`Название для метки «${tag}»`); if (!n) return; req = api('api/links', {tag, name: n}); }
  if (a.dataset.act === 'arch' || a.dataset.act === 'unarch') req = api('api/links', {update: true, tag, archived: a.dataset.act === 'arch'});
  req.then(load).catch(err => alert(err.message));
});

$('#all-results').href = 'itogi?k=' + encodeURIComponent(KEY);
load();

// ── Review: flag suspicious answers, exclude them from every result ─────────
let SV = null, RV = [], rvView = 'flag';
const BRANCH = {kid: 'Дети 7–11', u7: 'Младше 7', teen: '12–14', older: '15–18', parent: 'Родитель', teacher: 'Учитель', grown: 'Взрослый', adult: 'Взрослый'};
const median = xs => { if (!xs.length) return 0; const s = [...xs].sort((a, b) => a - b), m = s.length >> 1; return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2; };
const sec = ms => ms >= 60000 ? `${Math.floor(ms / 60000)} мин ${Math.round(ms % 60000 / 1000)} с` : `${(ms / 1000).toFixed(1).replace('.', ',')} с`;

// Flags come from the server (same rules feed the jury report); here only the timing facts are shown.
function flagsOf(r) {
  const times = Object.values(r.times || {}).filter(Boolean);
  return {f: r.flags || [], med: median(times), total: times.reduce((a, b) => a + b, 0), n: times.length};
}

function answerText(id, v) {
  if (Array.isArray(v)) return v.join(', ');
  if (v && typeof v === 'object') return Object.entries(v).map(([k, c]) => `${k}: ${c}`).join('; ');
  return String(v);
}

let ORDER = null;
// Survey order: age, then every branch's questions as they are asked, then the final block.
function qOrder(id) {
  if (!ORDER) { ORDER = ['age', 'role']; Object.values(SV.branches).forEach(b => b.sections.forEach(s => s.ids.forEach(i => ORDER.includes(i) || ORDER.push(i)))); SV.final.forEach(i => ORDER.push(i)); }
  const i = ORDER.indexOf(id); return i < 0 ? 999 : i;
}

function drawReview() {
  const tag = $('#rv-tag').value, onlyDone = $('#rv-done').checked;
  const rows = RV.map(r => ({r, ...flagsOf(r)}))
    .filter(x => (tag === '*' || (x.r.src || '') === tag) && (!onlyDone || x.r.done))
    .filter(x => rvView === 'excl' ? x.r.excluded : rvView === 'flag' ? !x.r.excluded && x.f.length : true)
    .sort((a, b) => b.f.length - a.f.length || String(b.r.created).localeCompare(String(a.r.created)));
  $('#rv-count').textContent = `Показано: ${rows.length}`;
  const bulk = $('#rv-bulk');
  bulk.hidden = !rows.length;
  bulk.textContent = rvView === 'excl' ? `Вернуть все показанные (${rows.length})` : `Исключить все показанные (${rows.length})`;
  bulk.onclick = () => {
    const ids = rows.map(x => x.r.id);
    if (!confirm(`${rvView === 'excl' ? 'Вернуть' : 'Исключить'} ${ids.length} ответ(ов)?`)) return;
    api('api/review', {ids, excluded: rvView !== 'excl'}).then(loadReview).then(load);
  };
  $('#rv-list').innerHTML = rows.slice(0, 300).map(({r, f, med, total, n}) => `<article class="rv${r.excluded ? ' off' : ''}" data-id="${esc(r.id)}">
      <div><span class="when">${when(r.created)}</span> · ${esc(BRANCH[r.branch] || r.branch || '—')}${r.answers && r.answers.age ? ' · ' + esc(r.answers.age) : ''} · ${esc(r.src || 'без метки')}
        <div class="facts">${r.done ? 'дошёл до конца' : 'не закончил'} · ${n} вопр. · всего ${sec(total)} · в среднем ${med ? sec(med) : '—'} на вопрос</div></div>
      <button class="btn sm" type="button" data-ex="${r.excluded ? '0' : '1'}">${r.excluded ? 'Вернуть' : 'Исключить'}</button>
      ${f.length ? `<div class="flags">${f.map(x => `<span class="flag">⚠ ${esc(x)}</span>`).join('')}</div>` : ''}
      <details><summary>Ответы</summary><dl>${Object.entries(r.answers || {}).sort((x, y) => qOrder(x[0]) - qOrder(y[0])).map(([id, v]) =>
        `<dt>${esc((SV.questions[id] || {}).q || id)}</dt><dd>${esc(answerText(id, v))}</dd>`).join('')}</dl></details>
    </article>`).join('') || '<p class="meta">Нет ответов в этом виде.</p>';
}

function loadReview() {
  return api('api/review').then(list => {
    RV = list;
    const sel = $('#rv-tag'), cur = sel.value || '*';
    const tags = [...new Set(RV.map(r => r.src || ''))].sort();
    sel.innerHTML = '<option value="*">все метки</option>' + tags.map(t => `<option value="${esc(t)}">${t ? esc(t) : 'без метки'}</option>`).join('');
    sel.value = [...sel.options].some(o => o.value === cur) ? cur : '*';
    drawReview();
  });
}

$('#review').addEventListener('click', e => {
  const v = e.target.closest('[data-view]');
  if (v) { rvView = v.dataset.view; document.querySelectorAll('[data-view]').forEach(b => b.setAttribute('aria-pressed', String(b === v))); drawReview(); return; }
  const x = e.target.closest('[data-ex]');
  if (x) api('api/review', {ids: [x.closest('[data-id]').dataset.id], excluded: x.dataset.ex === '1'}).then(loadReview).then(load);
});
$('#rv-tag').onchange = drawReview;
$('#rv-done').onchange = drawReview;
fetch('survey.json').then(r => r.json()).then(sv => { SV = sv; return loadReview(); })
  .catch(() => { $('#rv-list').innerHTML = '<p class="err">Не удалось загрузить ответы.</p>'; });

api('api/views').then(v => { $('#views-out').innerHTML = urlRow('Итоги', abs(v.half)); }).catch(() => {});
