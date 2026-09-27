'use strict';
// Team-only part of the results page: served inline, and only with the key.
// Uses helpers from itogi.js (loaded after this file, called later).

// Each row ties a question to the app decision it feeds. Computed on kids 7–11 who finished.
function drawInsights() {
  const kids = ALL.filter(r => r.branch === 'kid' && r.done);
  const fmt = t => t.n < 5 ? `<span class="empty">мало ответов (${t.n})</span>`
    : t.items.map(([k, c]) => `${esc(k.replace(OTHER, ''))} — ${pct(c, t.n)}%`).join(', ');
  const need = sortStats(kids, 'need'), needN = Math.max(0, ...need.map(s => s.n));
  const hardest = [...need].sort((a, b) => a.ok - b.ok)[0];
  const puzzle = g => { const l = kids.filter(r => ans(r, 'age') === g && ans(r, 'puzzle') != null); return l.length < 3 ? `${g}: мало ответов` : `${g}: ${pct(l.filter(r => ans(r, 'puzzle') === '6').length, l.length)}% верно`; };
  const data = [
    ['На что копят', fmt(topN(kids, 'goal', 3)), 'Три самых частых ответа становятся тремя целями в игре (ТЗ §2.6)'],
    ['Что покупают сами', fmt(topN(kids, 'buy', 4)), 'Из этого собираются 8 покупок игры, а не из наших догадок'],
    ['Как часто бывают деньги', fmt(topN(kids, 'money', 3)), 'Шаг бюджета в игре: день или неделя'],
    ['Сколько денег в неделю', fmt(topN(kids, 'amount', 2)), 'Порядок сумм в бюджете игрового периода'],
    ['Сколько денег в день', fmt(topN(kids, 'amount_day', 2)), 'То же для тех, кому дают каждый день'],
    ['Сколько готовы ждать', fmt(topN(kids, 'wait', 2)), 'Расстояние до цели в игровых неделях (ТЗ §2.5.7.4)'],
    ['Нужно или хочется', needN < 5 ? `<span class="empty">мало ответов (${needN})</span>` :
      `верно в среднем ${Math.round(need.reduce((a, s) => a + s.ok, 0) / need.length)}%, труднее всего — «${esc(hardest.it.t)}» (${hardest.ok}%)`,
      'Три конверта бюджета; где дети путаются — туда задания посложнее'],
    ['Задачка на срок', `${puzzle('7–8')} · ${puzzle('9–11')}`, 'Показывать срок до цели числом недель или только полоской'],
    ['Откуда деньги у детей', fmt(topN(kids, 'source', 3)), 'Откуда берётся базовый бюджет недели: карманные, заработок или смесь'],
    ['Что нравится в играх', fmt(topN(kids, 'like', 2)), 'Забота о питомце или строительство мира'],
    ['Что приятнее всего', fmt(topN(kids, 'reward', 2)), 'Главный прогресс: личная цель, свой мир или рост героя'],
    ['За кого играть', fmt(topN(kids, 'hero', 2)), 'Герой — ребёнок или взрослый'],
    ['Заходить каждый день', fmt(topN(kids, 'daily', 2)), 'Без обязательных ежедневных заходов и штрафов за пропуск'],
    ['Сколько играют за раз', fmt(topN(kids, 'len', 2)), 'Длина игровой недели: цель 5–8 минут'],
    ['С кем играют', fmt(topN(kids, 'friends', 2)), 'Нужен ли режим «вместе»: с другом, с семьёй или игра в одиночку'],
    ['Кто отвечал', fmt(topN(kids, 'who', 3)), 'Качество данных: сам ребёнок или взрослый за него'],
    ['Родители: откуда бюджет', fmt(topN(ALL.filter(r => r.branch === 'parent' && r.done), 'p_base', 2)), 'То же решение глазами родителей']
  ];
  $('#insights').innerHTML = `<thead><tr><th>Вопрос</th><th>Что показывают ответы</th><th>Что это решает в приложении</th></tr></thead>
    <tbody>${data.map(([a, b, c]) => `<tr><td>${a}</td><td>${b}</td><td>${c}</td></tr>`).join('')}</tbody>`;
}

// Report blocks follow the setter's Q&A answer (16.09): ages, tasks, observations, difficulties, changes.
function drawReport() {
  drawQuality();
  const done = ALL.filter(r => r.done);
  const groups = GROUPS.filter(g => !['all', 'kid'].includes(g.k)).map(g => [g.name, done.filter(g.test).length]).filter(([, n]) => n);
  $('#r-ages').innerHTML = groups.length ? groups.map(([k, n]) => barRow(k, '', n, done.length)).join('')
    : '<p class="empty">Пока никто не завершил опрос.</p>';

  const kids = ALL.filter(r => r.branch === 'kid');
  const ids = SV.branches.kid.sections.flatMap(s => s.ids).filter(id => SV.questions[id].type !== 'text');
  const unsure = /^(Не знаю|Не пробовали)$/;
  const hard = ids.map(id => {
    const seen = kids.filter(r => (r.reached || []).includes(id));
    if (seen.length < 3) return null;
    let miss = 0;
    for (const r of seen) {
      const v = ans(r, id);
      if (v == null) miss++;
      else if (typeof v === 'string' && unsure.test(v)) miss++;
      else if (id === 'puzzle' && v !== SV.questions.puzzle.correct) miss++;
      else if (id === 'need') {
        // share of the six items sorted wrongly or marked «Не знаю», not all-or-nothing
        const items = SV.questions.need.items.length;
        miss += Object.entries(v).filter(([k, c]) => c !== SV.questions.need.key[k]).length / items + (items - Object.keys(v).length) / items;
      }
    }
    return [SV.questions[id].q, Math.round(miss), seen.length];
  }).filter(Boolean).sort((a, b) => b[1] / b[2] - a[1] / a[2]).slice(0, 5);
  $('#r-hard').innerHTML = hard.length ? hard.map(([q, m, n]) => barRow(q, '', m, n, false, true)).join('')
    : '<p class="empty">Появится, когда ответят хотя бы трое детей.</p>';

  const ch = CHANGES || [];
  $('#r-changes').innerHTML = ch.length
    ? `<ul class="plain">${ch.map(c => `<li><b>${esc(c.what)}</b>${c.why ? ` — ${esc(c.why)}` : ''}${c.date ? ` <span class="meta">(${esc(c.date)})</span>` : ''}</li>`).join('')}</ul>`
    : '<p class="empty">Правки в приложение по итогам опроса вносятся до 29.09 и появятся здесь с указанием ответа, который к ним привёл.</p>';
}

// Team view only: link management lives on /admin with the same key.
function drawLinks() {
  $('#links').hidden = false;
  $('#admin-link').href = 'admin?k=' + encodeURIComponent(KEY);
}


// Data quality for the jury: collected, flagged, excluded. Counts come from the team review list.
function drawQuality() {
  fetch('api/review?k=' + encodeURIComponent(KEY)).then(r => r.ok ? r.json() : Promise.reject()).then(list => {
    const excl = list.filter(r => r.excluded), kept = list.filter(r => !r.excluded);
    const flaggedKept = kept.filter(r => (r.flags || []).length).length;
    const cell = (n, t) => `<span><b>${n}</b>${t}</span>`;
    $('#r-quality').innerHTML = cell(list.length, 'начали опрос') + cell(list.filter(r => r.done).length, 'дошли до конца') +
      cell(excl.length, 'исключено при проверке') + cell(flaggedKept, 'с флагом, но не исключено');
  }).catch(() => { $('#r-quality').textContent = ''; });
}
