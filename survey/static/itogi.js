'use strict';
// Results page: loads every response and aggregates in the browser, so the
// charts and the downloadable CSV always come from the same data.

const esc = s => String(s).replace(/[&<>"]/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;'}[c]));
const $ = s => document.querySelector(s);
const OTHER = 'Другое: ';
let SV, ALL = [], CHANGES = [], STATUS = {open: true}, filter = 'kid', onlyDone = false;
// Cross-filters for correlations: every condition must hold ("has own money = Нет" AND "7–8").
let conds = [], src = '';

// Access comes from the page's own link: ?k= is the team's full view, ?t=tag.sig a school's
// view of the answers that came through its tag. The server checks both.
const P = new URLSearchParams(location.search);
const KEY = P.get('k') || '';
const SAMPLE = !KEY && !!(P.get('v') || P.get('h'));
const AUTH = KEY ? 'k=' + encodeURIComponent(KEY) : P.get('v') ? 'v=' + encodeURIComponent(P.get('v'))
  : P.get('h') ? 'h=' + encodeURIComponent(P.get('h')) : 't=' + encodeURIComponent(P.get('t') || '');
const TAG = KEY ? '' : (P.get('h') || P.get('t') || '').split('.')[0];

const GROUPS = [
  {k: 'all', name: 'Все', test: () => true},
  {k: 'kid', name: '7–11', test: r => r.branch === 'kid'},
  {k: '78', name: '7–8', test: r => r.branch === 'kid' && ans(r, 'age') === '7–8'},
  {k: '911', name: '9–11', test: r => r.branch === 'kid' && ans(r, 'age') === '9–11'},
  {k: 'u7', name: 'Младше 7', test: r => r.branch === 'u7'},
  {k: 'teen', name: '12–14', test: r => r.branch === 'teen'},
  {k: 'older', name: '15–18', test: r => r.branch === 'older'},
  {k: 'parent', name: 'Родители', test: r => r.branch === 'parent'},
  {k: 'teacher', name: 'Учителя', test: r => r.branch === 'teacher'},
  {k: 'grown', name: 'Другие взрослые', test: r => r.branch === 'grown'}
];

function ans(r, id) { const v = r.answers && r.answers[id]; return v; }
const pct = (a, b) => b ? Math.round(100 * a / b) : 0;
function median(xs) { if (!xs.length) return 0; const s = [...xs].sort((a, b) => a - b), m = s.length >> 1; return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2; }
const secs = ms => ms >= 60000 ? `${Math.floor(ms / 60000)} мин ${Math.round(ms % 60000 / 1000)} с` : `${Math.round(ms / 1000)} с`;
const plural = (n, a, b, c) => { const m = n % 10, h = n % 100; return m === 1 && h !== 11 ? a : m >= 2 && m <= 4 && (h < 12 || h > 14) ? b : c; };

function match(r, c) { const v = ans(r, c.id); return Array.isArray(v) ? v.includes(c.v) : v === c.v; }
// base: group + tag + answer conditions; rows additionally drops unfinished when asked.
function base() {
  const g = GROUPS.find(x => x.k === filter);
  return ALL.filter(r => g.test(r) && (!src || r.src === src) && conds.every(c => match(r, c)));
}
function rows() { return base().filter(r => !onlyDone || r.done); }

// ── Aggregation ───────────────────────────────────────────────────────────
function countOne(list, id) {
  const q = SV.questions[id], counts = new Map(q.o.map(o => [o.t, 0]));
  let n = 0;
  for (const r of list) {
    const v = ans(r, id);
    if (v == null) continue;
    n++;
    if (v === 'Другое') counts.set('Другое', (counts.get('Другое') || 0) + 1);
    else if (Array.isArray(v)) v.forEach(x => counts.set(x, (counts.get(x) || 0) + 1));
    else counts.set(v, (counts.get(v) || 0) + 1);
  }
  return {n, counts};
}
function topN(list, id, k) {
  const {n, counts} = countOne(list, id);
  return {n, items: [...counts].filter(([, c]) => c > 0).sort((a, b) => b[1] - a[1]).slice(0, k)};
}
function sortStats(list, id) {
  const q = SV.questions[id];
  return q.items.map(it => {
    const c = Object.fromEntries(q.cols.map(x => [x, 0]));
    let n = 0;
    for (const r of list) { const m = ans(r, id); if (m && m[it.t]) { c[m[it.t]]++; n++; } }
    return {it, c, n, ok: pct(c[q.key[it.t]], n)};
  });
}

// ── Rendering ─────────────────────────────────────────────────────────────
function drawKpis() {
  const list = base();
  const done = list.filter(r => r.done);
  const t = done.map(r => Object.values(r.times || {}).reduce((a, b) => a + b, 0)).filter(Boolean);
  const kids = ALL.filter(r => r.branch === 'kid' && r.done).length;
  $('#kpis').innerHTML = [
    [list.length, 'начали опрос'],
    [done.length, 'дошли до конца'],
    [pct(done.length, list.length) + '%', 'завершили'],
    [t.length ? secs(median(t)) : '—', 'медиана времени']
  ].map(([b, s]) => `<div class="kpi"><b>${b}</b><span>${s}${filter !== 'all' ? ' · <span style="white-space:nowrap">' + esc(GROUPS.find(x => x.k === filter).name) + '</span>' : ''}</span></div>`).join('');
  // The timestamp comes from the data, not the clock: after the survey closes the page must not change.
  const last = ALL.reduce((m, r) => r.updated > m ? r.updated : m, '');
  const when = t => new Date(t).toLocaleString('ru-RU', {timeZone: 'Europe/Moscow', day: 'numeric', month: 'long', hour: '2-digit', minute: '2-digit'});
  $('#updated').textContent = `${SAMPLE ? 'В выборке ответов' : 'Всего ответов'}: ${ALL.length}, из них детей 7–11, завершивших опрос: ${kids}.` +
    (last ? ` Последний ответ — ${when(last)} МСК.` : '') +
    (STATUS.open ? ` Опрос открыт до ${when(STATUS.closeAt)} МСК.` : ` Опрос закрыт ${when(STATUS.closeAt)} МСК, данные зафиксированы.`);
}

function drawFilters() {
  const box = $('#filters');
  box.innerHTML = '';
  for (const g of GROUPS) {
    const n = ALL.filter(g.test).length;
    if (!n && g.k !== filter && g.k !== 'kid') continue;
    const b = document.createElement('button');
    b.className = 'chip'; b.type = 'button';
    b.setAttribute('aria-pressed', String(g.k === filter));
    b.innerHTML = `${esc(g.name)}<small>${n}</small>`;
    b.onclick = () => { filter = g.k; draw(); };
    box.appendChild(b);
  }
  const lab = document.createElement('label');
  lab.className = 'toggle';
  lab.innerHTML = `<input type="checkbox" id="only-done" ${onlyDone ? 'checked' : ''}> только завершённые`;
  lab.querySelector('input').onchange = e => { onlyDone = e.target.checked; draw(); };
  box.appendChild(lab);
  drawConds();
}

const short = t => t.length > 34 ? t.slice(0, 32) + '…' : t;
function drawConds() {
  const box = $('#conds');
  box.innerHTML = '';
  const chip = (html, off) => {
    const b = document.createElement('button');
    b.type = 'button'; b.className = 'chip cond'; b.setAttribute('aria-pressed', 'true');
    b.innerHTML = html + ' ✕'; b.title = 'Убрать условие'; b.onclick = off;
    box.appendChild(b);
  };
  // Tags only matter on the team view: a school link already shows one tag.
  const tags = [...new Set(ALL.map(r => r.src || ''))];
  if (!TAG && tags.length > 1) {
    if (src) chip(`метка: <b>${esc(src)}</b>`, () => { src = ''; draw(); });
    else {
      const sel = document.createElement('select');
      sel.setAttribute('aria-label', 'Метка ссылки');
      sel.innerHTML = '<option value="">все метки</option>' + tags.filter(Boolean).map(t => `<option>${esc(t)}</option>`).join('');
      sel.onchange = () => { src = sel.value; draw(); };
      box.appendChild(sel);
    }
  }
  conds.forEach((c, i) => chip(`${esc(short(SV.questions[c.id].q))} <b>${esc(c.v)}</b>`, () => { conds.splice(i, 1); draw(); }));
  // The builder lists only questions someone answered, and options with their count in the current slice.
  const qs = Object.keys(SV.questions).filter(id => ['one', 'many'].includes(SV.questions[id].type) && id !== 'role' && ALL.some(r => ans(r, id) != null));
  if (!qs.length) return;
  const q1 = document.createElement('select'), q2 = document.createElement('select');
  q1.setAttribute('aria-label', 'Вопрос для условия'); q2.setAttribute('aria-label', 'Ответ для условия');
  q1.innerHTML = '<option value="">+ условие: ответ на вопрос…</option>' + qs.map(id => `<option value="${id}">${esc(short(SV.questions[id].q))}</option>`).join('');
  q2.hidden = true;
  q1.onchange = () => {
    const id = q1.value;
    if (!id) { q2.hidden = true; return; }
    const {counts} = countOne(base(), id);
    q2.innerHTML = '<option value="">…выбери ответ</option>' + [...counts].filter(([, c]) => c > 0).map(([k, c]) => `<option value="${esc(k)}">${esc(k)} · ${c}</option>`).join('');
    q2.hidden = false; q2.focus();
  };
  q2.onchange = () => { if (q2.value) { conds.push({id: q1.value, v: q2.value}); draw(); } };
  box.append(q1, q2);
}

function barRow(label, emoji, count, base, ok, long) {
  const p = pct(count, base);
  return `<div class="b${ok ? ' ok' : ''}${long ? ' long' : ''}" title="${esc(label)}: ${count} из ${base} (${p}%)">
    <span class="l">${emoji ? `<span class="e" aria-hidden="true">${emoji}</span>` : ''}${esc(label)}</span>
    <span class="t"><i style="width:${p}%"></i></span>
    <span class="v"><b>${p}%</b> · ${count}</span></div>`;
}

function card(id, list) {
  const q = SV.questions[id];
  if (id === 'role') return '';
  const head = `<h3>${esc(q.q)}</h3>`;
  if (q.type === 'text') {
    const n = list.filter(r => ans(r, id)).length;
    if (!n) return '';
    return `<div class="card">${head}<p class="meta">${n} ${plural(n, 'ответ', 'ответа', 'ответов')} своими словами</p>
      <p class="empty">Текст детей не публикуется: в нём могут оказаться имена. Команда читает его отдельно и переносит выводы в таблицу «Что берём в приложение».</p></div>`;
  }
  if (q.type === 'sort') {
    const st = sortStats(list, id), n = Math.max(0, ...st.map(s => s.n));
    if (!n) return '';
    const [c1, c2, c3] = q.cols;
    return `<div class="card wide">${head}<p class="meta">${n} ${plural(n, 'ответ', 'ответа', 'ответов')} · справа — доля верных</p>
      <div class="legend"><span><i class="s-need"></i>${c1}</span><span><i class="s-want"></i>${c2}</span><span><i class="s-none"></i>${c3}</span></div>
      <div class="bars">${st.map(s => `<div class="sortrow" title="${esc(s.it.t)}: ${c1} ${s.c[c1]}, ${c2} ${s.c[c2]}, ${c3} ${s.c[c3]}; верно — ${q.key[s.it.t]}">
        <span class="l"><span class="e" aria-hidden="true">${s.it.e}</span> ${esc(s.it.t)}</span>
        <span class="stack">${[['s-need', c1], ['s-want', c2], ['s-none', c3]].map(([cls, k]) => s.c[k] ? `<i class="${cls}" style="flex:${s.c[k]}"></i>` : '').join('')}</span>
        <span class="v">${s.ok}% ✓</span></div>`).join('')}</div></div>`;
  }
  const {n, counts} = countOne(list, id);
  if (!n) return '';
  const emo = new Map(q.o.map(o => [o.t, o.e]));
  const bars = [...counts].filter(([k, c]) => c > 0 || k !== 'Другое')
    .map(([k, c]) => barRow(k, emo.get(k) || (k === 'Другое' ? '✏️' : ''), c, n, q.correct && k === q.correct)).join('');
  const multi = q.type === 'many' ? ' · можно было выбрать несколько' : '';
  return `<div class="card">${head}<p class="meta">${n} ${plural(n, 'ответ', 'ответа', 'ответов')}${multi}${q.opt ? ' · вопрос необязательный' : ''}</p>
    <div class="bars">${bars}</div></div>`;
}

function questionOrder() {
  // "all" maps to null (every branch); `??` would turn that null back into "all" and crash.
  const map = {all: null, kid: 'kid', '78': 'kid', '911': 'kid'};
  const b = filter in map ? map[filter] : filter;
  const order = ['age'];
  const add = k => SV.branches[k].sections.forEach(s => s.ids.forEach(id => order.includes(id) || order.push(id)));
  if (b) add(b); else Object.keys(SV.branches).forEach(add);
  if (!b || !SV.branches[b].kid) SV.final.forEach(id => order.push(id));
  return order;
}

function drawCards() {
  const list = rows();
  const html = questionOrder().filter(id => id !== 'age' || filter === 'all').map(id => card(id, list)).join('');
  $('#cards').innerHTML = html || '<p class="empty">Ответов в этой группе пока нет.</p>';
}

function drawFunnel() {
  const list = base();
  const b = {kid: 'kid', '78': 'kid', '911': 'kid'}[filter] || (SV.branches[filter] ? filter : null);
  const cardEl = $('#funnel-card');
  if (!b || !list.length) { cardEl.hidden = true; return; }
  cardEl.hidden = false;
  const ids = SV.branches[b].sections.flatMap(s => s.ids).concat(SV.branches[b].kid ? [] : SV.final);
  $('#funnel').innerHTML = ids.map(id => {
    const reached = list.filter(r => (r.reached || []).includes(id)).length;
    const t = median(list.map(r => (r.times || {})[id]).filter(Boolean));
    const label = SV.questions[id].q;
    const p = pct(reached, list.length);
    return `<div class="b long" title="${esc(label)}: дошли ${reached} из ${list.length}, медиана ${t ? secs(t) : '—'}">
      <span class="l">${esc(label)}</span><span class="t"><i style="width:${p}%"></i></span>
      <span class="v"><b>${p}%</b> · ${t ? secs(t) : '—'}</span></div>`;
  }).join('');
}

// A school link sees only its tag: the jury report and research blocks are the team's.
function setupTagView() {
  document.title = `Итоги опроса по ссылке «${TAG}»`;
  $('#eyebrow').textContent = `Опрос «Финансовая грамотность» · ссылка «${TAG}»`;
  $('#lead').textContent = 'Обобщённые ответы, пришедшие по вашей ссылке. Имена и контакты не собирались, ответы своими словами не показываются.';
  // Team-only blocks are cut out on the server; this only covers anything left.
  for (const sel of ['.report', '#research', '#raw', '#m-check']) { const el = $(sel); if (el) el.hidden = true; }
}

// A shared sample: says plainly that it is part of the answers, without the total.
function setupSampleView() {
  document.title = 'Итоги опроса — выборка';
  $('#eyebrow').textContent = 'Опрос «Финансовая грамотность» · выборка';
  $('#lead').textContent = 'Показана часть ответов — случайная выборка, отобранная без учёта содержания ответов. Имена и контакты не собирались, ответы своими словами не показываются.';
  for (const sel of ['.report', '#research', '#raw', '#m-check']) { const el = $(sel); if (el) el.hidden = true; }
}

// drawReport, drawInsights and drawLinks exist only on the team page: the server inlines them with the key.
const team = name => typeof window[name] === 'function' ? window[name]() : undefined;
function draw() { drawFilters(); drawKpis(); team('drawReport'); drawCards(); drawFunnel(); team('drawInsights'); }

if ($('#dl-csv')) { $('#dl-csv').href = 'itogi/otvety.csv?' + AUTH; $('#dl-json').href = 'api/responses?' + AUTH; }
if (TAG) setupTagView();
if (SAMPLE) setupSampleView();
if (SAMPLE && TAG) $('#eyebrow').textContent = `Опрос «Финансовая грамотность» · ссылка «${TAG}» · выборка`;

Promise.all([fetch('survey.json').then(r => r.json()), fetch('api/responses?' + AUTH).then(r => r.ok ? r.json() : Promise.reject(r.status)), fetch('api/status').then(r => r.json()).catch(() => ({open: true})), KEY ? fetch('api/changes?' + AUTH).then(r => r.ok ? r.json() : []).catch(() => []) : []])
  .then(([sv, list, status, changes]) => { SV = sv; ALL = list || []; STATUS = status; CHANGES = changes;
    // Open on kids 7–11 when there are any, otherwise on everyone (a school link may have only a teacher so far).
    if (!ALL.some(r => r.branch === 'kid')) filter = 'all';
    team('drawLinks'); draw(); })
  .catch(() => { $('#cards').innerHTML = '<p class="empty">Не удалось загрузить данные. Обновите страницу.</p>'; });
