'use strict';
// "Финансовая грамотность" survey engine. Questions and branches come from survey.json;
// answers are saved after every step so drop-off shows up in the results.

const KEY = 'opros-v4';
const MINE = 'opros-mine';     // ids answered on this device, for «Удалить мои ответы»
const CONSENT = '2026-09-24';  // version of /privacy the respondent agreed to
const OTHER = 'Другое: ';
let SV = null;   // survey.json
let st = null;   // {id, answers, pos, reached, times, done, src}
let sortI = 0, shownAt = 0, saveTimer = 0, otherOpen = false;

const $ = s => document.querySelector(s);
const esc = s => String(s).replace(/[&<>"]/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;'}[c]));
const el = (tag, cls, html) => { const n = document.createElement(tag); if (cls) n.className = cls; if (html != null) n.innerHTML = html; return n; };
const goal = name => { try { if (window.ym && window.METRIKA_ID) window.ym(window.METRIKA_ID, 'reachGoal', name); } catch (e) {} };

function newId() {
  const a = new Uint8Array(12);
  (window.crypto || {}).getRandomValues ? crypto.getRandomValues(a) : a.forEach((_, i) => a[i] = Math.random() * 256);
  return Array.from(a, b => b.toString(16).padStart(2, '0')).join('');
}
function fresh() {
  const src = (new URLSearchParams(location.search).get('s') || '').toLowerCase().replace(/[^a-z0-9_-]/g, '').slice(0, 24);
  return {id: newId(), answers: {}, pos: -1, reached: [], times: {}, done: false, src, consent: ''};
}
function persist() { try { localStorage.setItem(KEY, JSON.stringify(st)); } catch (e) {} }
function restore() {
  try { const s = JSON.parse(localStorage.getItem(KEY)); if (s && s.id && !s.done && s.consent === CONSENT) return s; } catch (e) {}
  return fresh();
}
// A random number per browser, not tied to the person: lets the team see several answers from one phone.
function device() {
  try { let d = localStorage.getItem('opros-dev'); if (!d) { d = newId(); localStorage.setItem('opros-dev', d); } return d; } catch (e) { return ''; }
}
function mine() { try { return JSON.parse(localStorage.getItem(MINE)) || []; } catch (e) { return []; } }
function remember(id) {
  const list = mine();
  if (!list.includes(id)) list.push(id);
  try { localStorage.setItem(MINE, JSON.stringify(list.slice(-20))); } catch (e) {}
}
async function deleteMine() {
  const list = mine();
  for (const id of list) {
    const r = await fetch('api/r/delete', {method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify({id})});
    if (!r.ok && r.status !== 404) throw new Error('delete failed');
  }
  try { localStorage.removeItem(MINE); localStorage.removeItem(KEY); } catch (e) {}
  return list.length;
}

// ── Flow ──────────────────────────────────────────────────────────────────
const ids = key => (SV.branches[key] ? SV.branches[key].sections.flatMap(s => s.ids) : []);
const branchKey = () => SV.routes.age[st.answers.age];
const roleKey = () => SV.routes.role[st.answers.role];
const isKid = () => !!(SV.branches[branchKey()] || {}).kid;
// A question with "when" is asked only after a matching earlier answer
// (money every day → "how much a day", otherwise "how much a week").
const shown = id => {
  const w = SV.questions[id].when;
  if (!w) return true;
  const v = st.answers[w.q];
  return (Array.isArray(v) ? v : [v]).some(x => w.in.includes(x));
};
function plan() {
  const list = ['age'], b = branchKey();
  if (!b) return list;
  list.push(...ids(b).filter(shown));
  if (b === 'adult') { const r = roleKey(); if (!r) return list; list.push(...ids(r).filter(shown)); }
  if (!isKid()) list.push(...SV.final);
  return list;
}
function sections() {
  const b = branchKey();
  if (!b) return [];
  const secs = [...SV.branches[b].sections];
  if (b === 'adult' && roleKey()) secs.push(...SV.branches[roleKey()].sections);
  if (!isKid()) secs.push({name: 'Финал', ids: SV.final});
  return b === 'adult' && roleKey() ? secs.slice(1) : secs;
}
const storedBranch = () => (branchKey() === 'adult' && roleKey()) ? roleKey() : (branchKey() || '');

// ── Saving ────────────────────────────────────────────────────────────────
function payload() {
  const inPlan = new Set(plan()), answers = {}, times = {};
  for (const k in st.answers) if (inPlan.has(k)) answers[k] = st.answers[k];
  for (const k in st.times) if (inPlan.has(k)) times[k] = Math.round(st.times[k]);
  return {id: st.id, branch: storedBranch(), answers, reached: st.reached.filter(k => inPlan.has(k)), times, done: st.done, src: st.src, consent: st.consent, dev: device()};
}
async function send() {
  const r = await fetch('api/r', {method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify(payload()), keepalive: true});
  if (!r.ok) throw new Error(await r.text());
  remember(st.id);
}
function queueSave() {
  persist();
  clearTimeout(saveTimer);
  saveTimer = setTimeout(() => send().catch(() => { saveTimer = setTimeout(queueSave, 4000); }), 300);
}

// ── Navigation ────────────────────────────────────────────────────────────
function leave() {
  const q = plan()[st.pos];
  if (q && shownAt) st.times[q] = (st.times[q] || 0) + Math.min(performance.now() - shownAt, 600000);
  shownAt = 0;
}
function next() {
  leave();
  st.pos++; sortI = 0; otherOpen = false;
  if (st.pos >= plan().length) return finish();
  queueSave(); render();
}
function back() {
  const q = SV.questions[plan()[st.pos]];
  if (q && q.type === 'sort' && sortI > 0) { sortI--; render(); return; }
  if (st.pos < 0) return;
  leave(); st.pos--; sortI = 0; shownAt = 0; otherOpen = false; persist(); render();
}
async function finish() {
  st.done = true; persist(); clearTimeout(saveTimer);
  render();
  try { await send(); goal('done'); goal(isKid() ? 'done_kid' : 'done_adult'); }
  catch (e) {
    const box = $('#screen');
    const p = el('p', 'err', 'Не получилось отправить ответы — проверьте интернет.');
    const b = el('button', 'btn', 'Отправить ещё раз'); b.onclick = () => { st.done = false; finish(); };
    box.append(p, b);
  }
}
function setAnswer(id, v) {
  st.answers[id] = v;
  if (id === 'age') goal(SV.routes.age[v] === 'kid' ? 'start_kid' : 'start_other');
}

// ── Rendering ─────────────────────────────────────────────────────────────
function drawTop() {
  $('#back').disabled = st.pos < 0 || st.done;
  const p = $('#prog'); p.innerHTML = '';
  if (st.pos < 0 || st.done) return;
  const list = plan(), cur = list[st.pos];
  for (const sec of sections()) {
    const inPlan = sec.ids.filter(id => list.includes(id));
    const done = inPlan.filter(id => list.indexOf(id) < st.pos).length;
    const seg = el('div', 'seg' + (sec.ids.includes(cur) ? ' on' : ''));
    seg.innerHTML = `<div class="bar"><i style="width:${inPlan.length ? 100 * done / inPlan.length : 0}%"></i></div><span>${esc(sec.name)}</span>`;
    p.appendChild(seg);
  }
}

function tile(o, selected) {
  const b = el('button', 'tile' + (selected ? ' sel' : ''));
  b.type = 'button';
  b.innerHTML = o.n ? `<span class="n">${esc(o.n)}</span>` : `<span class="e" aria-hidden="true">${emo(o.e)}</span>${esc(o.t)}`;
  if (o.n) b.setAttribute('aria-label', o.t);
  return b;
}
function row(o, selected) {
  const b = el('button', 'row' + (selected ? ' sel' : ''));
  b.type = 'button';
  b.innerHTML = esc(o.t) + (o.s ? `<small>${esc(o.s)}</small>` : '');
  return b;
}
function spanLast(grid, n, cols) { if (n % cols === 1) grid.lastChild.style.gridColumn = '1 / -1'; }

function render() {
  drawTop();
  const box = $('#screen'); box.innerHTML = '';
  if (st.done) return renderDone(box);
  if (st.pos < 0) return renderIntro(box);
  const id = plan()[st.pos], q = SV.questions[id];
  if (!st.reached.includes(id)) st.reached.push(id);
  if (!shownAt) shownAt = performance.now(); // re-renders inside one question keep its clock
  const kid = isKid() || id === 'age';
  box.className = 'screen' + (kid ? '' : ' adult');

  box.appendChild(el('h1', 'q', esc(q.q)));
  if (q.hint) box.appendChild(el('p', 'hint', esc(q.hint)));
  if (q.puzzle) box.appendChild(el('div', 'sum',
    '<span class="grp"><span class="e" aria-hidden="true">⚽</span>стоит 600 ₽</span><span class="grp"><span class="e" aria-hidden="true">' + PIG + '</span>+100 ₽ <span class="op">каждую неделю</span></span>'));
  try {
    // The goal question became many-choice (up to 3), so its answer can be a list.
    const gv = q.showGoal && st.answers[q.showGoal];
    const picked = (Array.isArray(gv) ? gv : gv ? [gv] : []).filter(v => typeof v === 'string');
    if (picked.length) {
      const src = SV.questions[q.showGoal].o;
      box.appendChild(el('div', 'hero', picked.map(v => {
        const g = src.find(o => o.t === v);
        return `<span class="grp"><span class="e" aria-hidden="true">${g ? emo(g.e) : '✏️'}</span><b>${esc(g ? g.t : v.replace(OTHER, ''))}</b></span>`;
      }).join('')));
    }

    if (q.type === 'one' || q.type === 'many') renderChoices(box, id, q, kid);
    if (q.type === 'sort') return renderSort(box, id, q);
    if (q.type === 'text') renderText(box, id, q);
  } catch (e) {
    // A broken question must never trap the child on a screen without buttons (26.09: blank «cost»).
    console.error(e);
    if (!box.querySelector('.skip')) { const s = el('button', 'skip', 'Пропустить'); s.onclick = next; box.appendChild(s); }
    return;
  }
  if (q.opt && q.type !== 'text') { const s = el('button', 'skip', 'Пропустить'); s.onclick = next; box.appendChild(s); }
}

function renderChoices(box, id, q, kid) {
  const pics = kid && q.o.some(o => o.e || o.n);
  const opts = q.other ? [...q.o, {e: '✏️', t: 'Другое', other: true}] : q.o;
  const cols = pics && opts.length >= 6 && !opts[0].n ? 3 : 2;
  const wrap = el('div', pics ? 'grid' + (cols === 3 ? ' c3' : '') : 'list');
  // Saved before the question became many-choice: one string, now a one-item list.
  if (q.type === 'many' && typeof st.answers[id] === 'string') st.answers[id] = [st.answers[id]];
  const cur = st.answers[id];
  // In a many-choice question the typed "Другое: …" is one more entry of the array.
  const typed = q.type === 'many' ? (cur || []).find(x => x.startsWith(OTHER)) : (typeof cur === 'string' && cur.startsWith(OTHER) ? cur : undefined);
  opts.forEach(o => {
    const on = o.other ? !!typed || otherOpen
      : q.type === 'many' ? (cur || []).includes(o.t) : cur === o.t;
    const b = pics ? tile(o, on) : row(o, on);
    b.onclick = () => {
      if (o.other && q.type === 'many' && on) {
        otherOpen = false; st.answers[id] = (st.answers[id] || []).filter(x => !x.startsWith(OTHER)); persist(); render(); return;
      }
      if (o.other) { otherOpen = true; render(); return; }
      if (q.type === 'one') {
        otherOpen = false; setAnswer(id, o.t);
        wrap.querySelectorAll('.sel').forEach(t => t.classList.remove('sel'));
        b.classList.add('sel');
        setTimeout(next, 260);
      } else {
        // Read the live array: typing into «Другое» replaces it after this tile was drawn.
        const arr = Array.isArray(st.answers[id]) ? st.answers[id] : (st.answers[id] = []);
        const k = arr.indexOf(o.t);
        // An "only" option («Нет», «Денег нет») cannot stand next to the others.
        const onlyT = new Set(q.o.filter(x => x.only).map(x => x.t));
        if (k >= 0) arr.splice(k, 1);
        else if (o.only) { arr.length = 0; arr.push(o.t); otherOpen = false; }
        else {
          for (let i = arr.length - 1; i >= 0; i--) if (onlyT.has(arr[i])) arr.splice(i, 1);
          if (!q.max || arr.length < q.max) arr.push(o.t);
        }
        persist(); render();
      }
    };
    wrap.appendChild(b);
  });
  if (pics) spanLast(wrap, opts.length, cols);
  box.appendChild(wrap);

  if (otherOpen || (q.other && typed)) {
    const inp = el('input'); inp.type = 'text'; inp.id = 'other-' + id; inp.maxLength = 100;
    inp.placeholder = 'Напиши сам'; inp.value = typed ? typed.slice(OTHER.length) : '';
    if (q.type === 'many') {
      // Kept in the array as the child types; the question's own «Дальше» moves on.
      inp.oninput = () => {
        const rest = (st.answers[id] || []).filter(x => !x.startsWith(OTHER)), v = inp.value.trim();
        st.answers[id] = v && (!q.max || rest.length < q.max) ? [...rest, OTHER + v] : rest;
        persist();
      };
      box.append(inp);
    } else {
      const go = el('button', 'btn', 'Дальше');
      const sync = () => { go.disabled = !inp.value.trim(); };
      inp.oninput = sync; sync();
      go.onclick = () => { setAnswer(id, OTHER + inp.value.trim()); next(); };
      box.append(inp, go);
    }
    if (!typed) setTimeout(() => inp.focus(), 50);
  }
  if (q.type === 'many') {
    const n = (st.answers[id] || []).length;
    const go = el('button', 'btn', n ? `Дальше · выбрано ${n}${q.max ? ' из ' + q.max : ''}` : 'Дальше');
    go.disabled = !n; go.onclick = next; box.appendChild(go);
  }
}

function renderSort(box, id, q) {
  const it = q.items[sortI];
  box.appendChild(el('div', 'hero', `<small>${sortI + 1} из ${q.items.length}</small><span class="e" aria-hidden="true">${emo(it.e)}</span><b>${esc(it.t)}</b>`));
  const pick = v => {
    (st.answers[id] = st.answers[id] || {})[it.t] = v;
    if (sortI < q.items.length - 1) { sortI++; persist(); render(); } else next();
  };
  const pair = el('div', 'pair');
  const a = el('button', 'btn', esc(q.cols[0])); a.onclick = () => pick(q.cols[0]);
  const b = el('button', 'btn want', esc(q.cols[1])); b.onclick = () => pick(q.cols[1]);
  pair.append(a, b); box.appendChild(pair);
  const dk = el('button', 'skip', esc(q.cols[2])); dk.onclick = () => pick(q.cols[2]);
  box.appendChild(dk);
}

function renderText(box, id, q) {
  const t = el(isKid() ? 'input' : 'textarea'); if (isKid()) t.type = 'text';
  t.id = 'text-' + id; t.maxLength = 500; t.placeholder = q.ph || 'Можно пропустить';
  t.value = st.answers[id] || '';
  t.oninput = () => { if (t.value.trim()) st.answers[id] = t.value; else delete st.answers[id]; persist(); };
  const last = st.pos === plan().length - 1;
  const go = el('button', 'btn', last ? 'Готово' : 'Дальше'); go.onclick = next;
  box.append(t, go);
  if (q.opt) { const s = el('button', 'skip', 'Пропустить'); s.onclick = () => { delete st.answers[id]; next(); }; box.appendChild(s); }
}

// The pig emoji reads as "a pig", not "a piggy bank" (team feedback 24.09), so it is drawn as a picture.
const PIG = '<img class="pig" src="img/kopilka.webp" alt="">';
function emo(e) { return e === '🐷' ? PIG : (e || ''); }

function renderIntro(box) {
  box.className = 'screen intro';
  box.innerHTML = `
    <div class="big e" aria-hidden="true">${PIG}🪙🎯</div>
    <h1>Финансовая грамотность</h1>
    <ul class="facts">
      <li><span class="e" aria-hidden="true">🧒</span>Опрос для детей 7–11 лет. Дайте ребёнку телефон</li>
      <li><span class="e" aria-hidden="true">👂</span>Младшим читайте вслух, но не подсказывайте</li>
      <li><span class="e" aria-hidden="true">⏱️</span>3–4 минуты, анонимно</li>
      <li><span class="e" aria-hidden="true">🧑‍🏫</span>Родители и учителя тоже могут ответить</li>
    </ul>`;
  const go = el('button', 'btn', 'Начать');
  // Consent is implied by starting: the note sits right under the button it applies to.
  go.onclick = () => { st.consent = CONSENT; st.pos = 0; persist(); render(); };
  const agree = el('p', 'agree',
    'Начиная опрос, вы соглашаетесь на обработку обезличенных ответов. ' +
    'Если ребёнку нет 14 — согласие даёт взрослый, который передал телефон. <a href="privacy">Подробнее</a>');
  box.append(go, agree);
  if (mine().length) {
    const del = el('button', 'skip', 'Удалить мои прошлые ответы');
    del.onclick = () => askDelete(box, del);
    box.appendChild(del);
  }
  box.appendChild(el('p', 'fine',
    'Опрос проводит команда хакатона «Лидеры цифровой трансформации»: мы делаем бесплатную игру, в которой дети учатся обращаться с деньгами. ' +
    'Имя, школу и контакты не спрашиваем. Ответы видит только команда, в обобщённом виде. ' +
    'Посещения считает Яндекс Метрика, запись экрана выключена.'));
}

function renderDone(box) {
  box.className = 'screen';
  const kid = isKid();
  box.innerHTML = `<div class="done"><span class="e" aria-hidden="true">🎉</span><h1 class="q">Спасибо!</h1>
    <p class="hint" style="margin:0">${kid ? 'Твои ответы помогут сделать игру лучше' : 'Ваши ответы помогут сделать приложение понятнее для детей'}</p></div>`;
  // A parent's own view is one answer; each child's view is the child's own pass (feedback 24.09:
  // a parent of three answered "as I feel them" — that is a guess, not the child's answer).
  const parent = storedBranch() === 'parent';
  const again = el('button', 'btn', kid ? 'Взрослый рядом? Ответить тоже' : parent ? 'Дать телефон ребёнку' : 'Пройти ещё раз');
  again.onclick = () => { st = fresh(); st.consent = CONSENT; st.pos = 0; persist(); render(); };
  box.appendChild(again);
  if (parent) box.appendChild(el('p', 'fine', 'У каждого ребёнка 7–11 лет своя часть на 3–4 минуты, в картинках. Если детей несколько — по очереди, после каждого нажмите «Ответить тоже».'));
  const del = el('button', 'skip', 'Удалить мои ответы');
  del.onclick = () => askDelete(box, del);
  box.appendChild(del);
}

// Two-step delete: the first tap asks, the second deletes. No browser confirm():
// it looks like an error to a child and is blocked in some in-app browsers.
function askDelete(box, trigger) {
  const n = mine().length;
  const wrap = el('div', 'confirm',
    `<p>Удалить ${n > 1 ? 'все ответы с этого телефона (' + n + ')' : 'ответы с этого телефона'}? Вернуть их будет нельзя.</p>`);
  const yes = el('button', 'btn danger', 'Да, удалить');
  const no = el('button', 'skip', 'Не удалять');
  no.onclick = () => { wrap.remove(); trigger.hidden = false; };
  yes.onclick = async () => {
    yes.disabled = true;
    try { await deleteMine(); wrap.innerHTML = '<p>Ответы удалены. Спасибо, что заглянули.</p>'; st = fresh(); }
    catch (e) { wrap.appendChild(el('p', 'err', 'Не получилось удалить — проверьте интернет и попробуйте ещё раз.')); yes.disabled = false; }
  };
  wrap.append(yes, no);
  trigger.hidden = true;
  box.appendChild(wrap);
}

function renderClosed() {
  $('#back').disabled = true;
  const box = $('#screen');
  box.className = 'screen';
  box.innerHTML = `<div class="done"><span class="e" aria-hidden="true">🔒</span><h1 class="q">Опрос закрыт</h1>
    <p class="hint" style="margin:0">Спасибо всем, кто ответил! Ответы зафиксированы 29 сентября.</p></div>`;
}

// ── Boot ──────────────────────────────────────────────────────────────────
$('#back').onclick = back;
Promise.all([fetch('survey.json').then(r => r.json()), fetch('api/status').then(r => r.json()).catch(() => ({open: true}))]).then(([sv, status]) => {
  SV = sv;
  if (!status.open) return renderClosed();
  st = restore();
  if (st.pos >= plan().length) st.pos = plan().length - 1;
  render();
}).catch(() => { $('#screen').innerHTML = '<p class="err">Не удалось загрузить опрос. Обновите страницу.</p>'; });
