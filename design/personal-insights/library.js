/* GoodMood — личные инсайты: библиотека, захват, условия, поиск, просмотр, корзина.
   Classic script. Defines global library(route) and inline-handler helpers.
   Only synthetic demo data; all state is in memory for this prototype. */
(function () {
  'use strict';

  /* ------------------------------------------------------------------ */
  /* Utilities                                                           */
  /* ------------------------------------------------------------------ */

  const DAY = 24 * 60 * 60 * 1000;

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }

  function attr(value) { return esc(value); }

  function icon(name, size) {
    if (typeof window.icon === 'function') {
      try {
        if (size) return window.icon(name, size);
        return window.icon(name);
      } catch (_) { /* fall through */ }
    }
    return '';
  }

  function goRoute(route) {
    if (typeof window.go === 'function') window.go(route);
    else window.location.hash = '#/' + route;
  }

  function showToast(text, actionLabel, action) {
    if (typeof window.toast === 'function') {
      try { window.toast(text, actionLabel, action); return; } catch (_) { /* fall through */ }
    }
    // Minimal fallback for standalone viewing.
    let layer = document.getElementById('toast-layer');
    if (!layer) {
      layer = document.createElement('div');
      layer.id = 'toast-layer';
      layer.style.cssText = 'position:fixed;left:50%;bottom:24px;transform:translateX(-50%);z-index:200;';
      document.body.appendChild(layer);
    }
    layer.textContent = text;
  }

  function plural(n, one, few, many) {
    const n10 = n % 10, n100 = n % 100;
    if (n10 === 1 && n100 !== 11) return one;
    if (n10 >= 2 && n10 <= 4 && (n100 < 10 || n100 >= 20)) return few;
    return many;
  }

  function pad2(n) { return String(n).padStart(2, '0'); }

  const MONTHS = ['января', 'февраля', 'марта', 'апреля', 'мая', 'июня', 'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря'];

  function dateObj(iso) {
    const d = new Date(iso);
    return isNaN(d.getTime()) ? new Date() : d;
  }

  function dayDiff(iso) {
    const d = dateObj(iso), now = new Date();
    const a = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
    const b = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
    return Math.round((a - b) / DAY);
  }

  function fmtDate(iso) {
    const d = dateObj(iso), diff = dayDiff(iso);
    if (diff === 0) return 'сегодня';
    if (diff === 1) return 'вчера';
    const base = d.getDate() + ' ' + MONTHS[d.getMonth()];
    return d.getFullYear() === new Date().getFullYear() ? base : base + ' ' + d.getFullYear();
  }

  function cap(s) { return s ? s.charAt(0).toUpperCase() + s.slice(1) : s; }

  function fmtDateCap(iso) { return cap(fmtDate(iso)); }

  function fmtTime(iso) {
    const d = dateObj(iso);
    return pad2(d.getHours()) + ':' + pad2(d.getMinutes());
  }

  function fmtDateTime(iso) { return fmtDate(iso) + ', ' + fmtTime(iso); }
  function fmtDateTimeCap(iso) { return cap(fmtDateTime(iso)); }

  function ago(ms) { return new Date(Date.now() - ms).toISOString(); }
  function agoDays(days, hours, minutes) {
    const d = new Date();
    d.setDate(d.getDate() - days);
    if (hours != null) d.setHours(hours, minutes || 0, 0, 0);
    return d.toISOString();
  }
  function todayAt(hours, minutes) {
    const d = new Date();
    d.setHours(hours, minutes || 0, 0, 0);
    return d.toISOString();
  }
  function byUpdatedDesc(a, b) { return new Date(b.updatedAt).getTime() - new Date(a.updatedAt).getTime(); }

  function normText(text) {
    return String(text == null ? '' : text).replace(/\s+/g, ' ').trim().toLowerCase();
  }

  function flatText(text) {
    return String(text == null ? '' : text).replace(/\s+/g, ' ').trim();
  }

  function sliceText(flat, maxLen) {
    if (flat.length <= maxLen) return flat;
    let cut = flat.slice(0, maxLen);
    const lastSpace = cut.lastIndexOf(' ');
    if (lastSpace > maxLen * 0.55) cut = cut.slice(0, lastSpace);
    return cut.replace(/[.,;:!?\s]+$/, '') + '…';
  }

  function excerptPlain(text, maxLen) {
    return sliceText(flatText(text), maxLen || 180);
  }

  function highlightHtml(text, query) {
    const q = normText(query);
    if (!q) return esc(text);
    const lower = text.toLowerCase();
    let from = 0, out = '';
    while (from < text.length) {
      const idx = lower.indexOf(q, from);
      if (idx < 0) { out += esc(text.slice(from)); break; }
      out += esc(text.slice(from, idx));
      out += '<mark class="lib-mark">' + esc(text.slice(idx, idx + q.length)) + '</mark>';
      from = idx + q.length;
    }
    return out || esc(text);
  }

  function excerptHtml(text, query, maxLen) {
    const flat = flatText(text);
    const q = normText(query);
    if (!q) return esc(sliceText(flat, maxLen || 190));
    const idx = flat.toLowerCase().indexOf(q);
    if (idx < 0) return esc(sliceText(flat, maxLen || 190));
    const limit = maxLen || 180;
    let start = Math.max(0, idx - Math.floor(limit * 0.35));
    let end = Math.min(flat.length, start + limit);
    if (end - start < limit) start = Math.max(0, end - limit);
    let html = highlightHtml(flat.slice(start, end), query);
    if (start > 0) html = '…' + html;
    if (end < flat.length) html += '…';
    return html;
  }

  function textHtml(text) {
    const raw = String(text == null ? '' : text).replace(/\r\n?/g, '\n').trim();
    if (!raw) return '<p class="muted">Текст мысли пуст.</p>';
    return raw.split(/\n{2,}/).map(function (block) {
      return '<p>' + esc(block).replace(/\n/g, '<br>') + '</p>';
    }).join('');
  }

  /* ------------------------------------------------------------------ */
  /* Scales, entries, and synthetic insights                             */
  /* ------------------------------------------------------------------ */

  const SCALES = [
    { id: 'mood', label: 'Настроение', gender: 'n' },
    { id: 'energy', label: 'Энергия', gender: 'f' },
    { id: 'anxiety', label: 'Тревога', gender: 'f' },
    { id: 'focus', label: 'Фокус', gender: 'm' }
  ];
  const SCALE_MAP = {};
  SCALES.forEach(function (s) { SCALE_MAP[s.id] = s; });
  function scaleLabel(id) { return SCALE_MAP[id] ? SCALE_MAP[id].label : String(id); }
  function scaleGender(id) { return SCALE_MAP[id] && SCALE_MAP[id].gender ? SCALE_MAP[id].gender : 'f'; }

  const PRESETS = [
    { key: 'low', labels: { n: 'Низкое', f: 'Низкая', m: 'Низкий' }, from: 0, to: 3 },
    { key: 'mid', labels: { n: 'Среднее', f: 'Средняя', m: 'Средний' }, from: 4, to: 6 },
    { key: 'high', labels: { n: 'Высокое', f: 'Высокая', m: 'Высокий' }, from: 7, to: 10 }
  ];
  function presetLabel(preset, scaleId) {
    const g = scaleGender(scaleId);
    return (preset.labels && preset.labels[g]) || preset.labels.f || '';
  }

  const ENTRIES = [
    {
      id: 'e1',
      at: todayAt(9, 40),
      values: { mood: 6, energy: 4, anxiety: 7, focus: 3 },
      note: 'Спала мало, но с утра нашла силы начать с главного дела. Тревога ещё фоном, но уже не громче меня.'
    },
    {
      id: 'e2',
      at: agoDays(1, 21, 40),
      values: { mood: 5, energy: 4, anxiety: 6, focus: 5 },
      note: 'День был плотным. Вечером стало чуть легче, когда выключила уведомления и просто поужинала без телефона.'
    },
    {
      id: 'e3',
      at: agoDays(2, 20, 15),
      values: { mood: 6, energy: 5, anxiety: 5, focus: 6 },
      note: 'Гуляла после работы. Заметила, что тревога отступает, когда иду пешком без наушников.'
    },
    {
      id: 'e5',
      at: agoDays(5, 21, 5),
      values: { mood: 7, energy: 7, anxiety: 3, focus: null },
      note: 'Выспалась. Многое успела без спешки и почти не тревожилась.'
    }
  ];

  function entryById(id) {
    for (let i = 0; i < ENTRIES.length; i++) if (ENTRIES[i].id === id) return ENTRIES[i];
    return null;
  }
  function latestEntry() {
    return ENTRIES.slice().sort(function (a, b) { return new Date(b.at) - new Date(a.at); })[0] || null;
  }
  function entryValuesChips(entry) {
    if (!entry) return '';
    return SCALES.filter(function (s) { return entry.values[s.id] != null; }).map(function (s) {
      return '<span class="lib-value-chip">' + esc(s.label) + ' <b>' + esc(entry.values[s.id]) + '</b></span>';
    }).join('');
  }

  function cond(scale, from, to) { return { scale: scale, from: from, to: to }; }
  function cloneConds(list) {
    return (list || []).map(function (c) { return { scale: c.scale, from: c.from, to: c.to }; });
  }
  function condSummary(list) {
    return (list || []).map(function (c) { return scaleLabel(c.scale) + ' ' + c.from + '–' + c.to; }).join(' · ');
  }

  function fitConditions(conditions) {
    const list = conditions || [];
    if (!list.length) return { has: false, exact: false, near: false, failed: [], missing: [] };
    const entry = latestEntry();
    const values = entry ? entry.values : {};
    let exact = true, withinTolerance = true;
    const failed = [], missing = [];
    list.forEach(function (c) {
      const v = values[c.scale];
      if (v == null) {
        exact = false; withinTolerance = false;
        missing.push({ condition: c, label: scaleLabel(c.scale) });
        return;
      }
      if (v >= c.from && v <= c.to) return;
      exact = false;
      const dist = v < c.from ? c.from - v : v - c.to;
      if (dist > 1) withinTolerance = false;
      failed.push({ condition: c, label: scaleLabel(c.scale), value: v, distance: dist });
    });
    return {
      has: true,
      exact: exact,
      near: !exact && withinTolerance && failed.length > 0 && missing.length === 0,
      failed: failed,
      missing: missing,
      entry: entry
    };
  }

  function fitText(conditions) {
    const fit = fitConditions(conditions);
    if (!fit.has) return 'Условий нет — мысль не попадает в подбор.';
    if (!fit.entry) return 'Пока нет записи, по которой можно проверить условия.';
    const date = fmtDate(fit.entry.at);
    if (fit.exact) return 'Последняя запись (' + date + ') подходит — все условия выполнены.';
    if (fit.missing.length) {
      const m = fit.missing[0];
      return 'Последняя запись (' + date + ') не подходит: в ней нет оценки «' + m.label + '».';
    }
    const f = fit.failed[0];
    return 'Последняя запись (' + date + ') не подходит: ' + f.label + ' ' + f.value + ' не входит в ' + f.condition.from + '–' + f.condition.to + '.';
  }

  function fitHtml(conditions, extraId) {
    const fit = fitConditions(conditions);
    const good = fit.has && fit.exact;
    const cls = 'lib-fit ' + (good ? 'is-ok' : (fit.has ? 'is-miss' : 'is-neutral'));
    const idAttr = extraId ? ' id="' + attr(extraId) + '"' : '';
    return '<div' + idAttr + ' class="' + cls + '">' + icon(good ? 'check' : 'info', 'sm') + '<span>' + esc(fitText(conditions)) + '</span></div>';
  }

  const INSIGHTS = [
    {
      id: 'i1',
      text: 'Когда день переполнен делами, я записываю на завтра самый важный пункт. Остальное может подождать до утра.',
      conditions: [cond('mood', 5, 7), cond('anxiety', 6, 10)],
      link: 'e1',
      createdAt: ago(18 * DAY),
      updatedAt: ago(35 * 60 * 1000),
      trashedAt: null
    },
    {
      id: 'i2',
      text: 'Если сил почти нет, я не пытаюсь доделать начатое. Закрываю ноутбук, наливаю чай и полчаса просто сижу у окна. Потом решаю, хватит ли сил ещё на что-то.',
      conditions: [cond('energy', 0, 4)],
      link: 'e1',
      createdAt: ago(12 * DAY),
      updatedAt: ago(3 * 60 * 60 * 1000),
      trashedAt: null
    },
    {
      id: 'i3',
      text: 'В тихие дни я записываю, что помогло. Потом в шумные дни просто читаю этот список и выбираю одно.',
      conditions: [cond('mood', 5, 7), cond('energy', 5, 7)],
      link: null,
      createdAt: ago(7 * DAY),
      updatedAt: ago(2 * DAY),
      trashedAt: null
    },
    {
      id: 'i4',
      text: 'В шумные дни мне помогает убрать лишние звуки: выключаю уведомления, закрываю лишние вкладки и оставляю только текущую задачу. Так проще заметить, что я устал, и остановиться.',
      conditions: [cond('energy', 0, 4), cond('focus', 0, 4)],
      link: 'e3',
      createdAt: ago(10 * DAY),
      updatedAt: ago(6 * 60 * 60 * 1000),
      trashedAt: null
    },
    {
      id: 'i5',
      text: 'Я стараюсь не ставить важные разговоры на утро после короткого сна. Если перенести встречу нельзя, предупреждаю заранее, что могу быть не в лучшей форме.',
      conditions: [cond('energy', 5, 8)],
      link: null,
      createdAt: ago(6 * DAY),
      updatedAt: ago(4 * DAY),
      trashedAt: null
    },
    {
      id: 'i6',
      text: 'Иногда достаточно написать одно предложение о том, что происходит. Не чтобы решить, а чтобы увидеть.',
      conditions: [],
      link: null,
      createdAt: ago(9 * DAY),
      updatedAt: ago(1 * DAY),
      trashedAt: null
    },
    {
      id: 'i7',
      text: 'В конце дня мне помогает короткая прогулка без телефона. Я просто иду по знакомой улице и смотрю по сторонам — без цели и без плана.',
      conditions: [cond('energy', 0, 4), cond('mood', 5, 7)],
      link: 'e2',
      createdAt: ago(20 * DAY),
      updatedAt: ago(10 * DAY),
      trashedAt: ago(2 * DAY)
    },
    {
      id: 'i8',
      text: 'Я записываю одно дело на завтра и закрываю список. Остальное подождёт до утра.',
      conditions: [],
      link: 'e-old',
      createdAt: ago(15 * DAY),
      updatedAt: ago(12 * DAY),
      trashedAt: ago(4 * DAY)
    }
  ];

  let nextInsightId = 9;

  const state = {
    activeTab: 'assigned',
    draft: { text: '', conditions: [], link: null },
    searchQuery: '',
    focusSearch: false,
    condDraft: null,
    editDraft: null,
    entryPickerTarget: null,
    highlightId: null,
    restoreScrollTop: null,
    lastRoot: 'library',
    prevRoute: '',
    currentRoute: '',
    globalSynced: false,
    helpedSeeded: false,
    swipe: null,
    justSwiped: 0,
    renderTimer: null
  };

  function findThought(id) {
    for (let i = 0; i < INSIGHTS.length; i++) if (INSIGHTS[i].id === id) return INSIGHTS[i];
    return null;
  }
  function activeThoughts() { return INSIGHTS.filter(function (t) { return !t.trashedAt; }); }
  function trashedThoughts() { return INSIGHTS.filter(function (t) { return !!t.trashedAt; }); }

  function publishedInsights() {
    return activeThoughts().sort(byUpdatedDesc).map(function (t) {
      const fit = fitConditions(t.conditions);
      return {
        id: t.id,
        text: t.text,
        kind: t.conditions.length ? 'assigned' : 'unassigned',
        conditions: cloneConds(t.conditions),
        exact: !!fit.exact,
        near: !!fit.near,
        sourceAt: (fit.exact || fit.near) && fit.entry ? fit.entry.at : null,
        createdAt: t.createdAt,
        updatedAt: t.updatedAt,
        link: t.link || null
      };
    });
  }

  function publishInsights() {
    const list = publishedInsights();
    if (!Array.isArray(window.INSIGHTS)) window.INSIGHTS = [];
    window.INSIGHTS.splice.apply(window.INSIGHTS, [0, window.INSIGHTS.length].concat(list));
    if (Array.isArray(window.GM_INSIGHTS)) {
      window.GM_INSIGHTS.splice.apply(window.GM_INSIGHTS, [0, window.GM_INSIGHTS.length].concat(list.map(function (item) {
        return {
          id: item.id,
          text: item.text,
          kind: item.kind,
          conditions: item.conditions.map(function (c) { return { scale: c.scale, label: scaleLabel(c.scale), from: c.from, to: c.to }; }),
          sourceAt: item.sourceAt,
          exact: item.exact,
          near: item.near
        };
      })));
    }
  }

  function syncGlobalOnce() {
    if (state.globalSynced) return;
    state.globalSynced = true;
    seedHelped();
    publishInsights();
  }

  /* ------------------------------------------------------------------ */
  /* "Мне помогло" store (shared with app.js)                            */
  /* ------------------------------------------------------------------ */

  function helpedFallbackRead() {
    try {
      const raw = window.localStorage ? window.localStorage.getItem('gm_helped_v1') : null;
      if (!raw) return {};
      const parsed = JSON.parse(raw);
      return parsed && typeof parsed === 'object' && !Array.isArray(parsed) ? parsed : {};
    } catch (_) { return {}; }
  }
  function helpedFallbackWrite(data) {
    try { if (window.localStorage) window.localStorage.setItem('gm_helped_v1', JSON.stringify(data)); } catch (_) { /* ignore */ }
  }

  function helpedEvents(id) {
    let list = null;
    if (typeof window.helpedList === 'function') {
      try { list = window.helpedList(id); } catch (_) { list = null; }
    }
    if (!Array.isArray(list)) {
      const data = helpedFallbackRead();
      list = Array.isArray(data[id]) ? data[id] : [];
    }
    return list.filter(function (x) { return !!x; }).slice().sort(function (a, b) {
      return new Date(b).getTime() - new Date(a).getTime();
    });
  }

  function addHelpedEvent(id, iso) {
    const stamp = iso || new Date().toISOString();
    if (typeof window.addHelped === 'function') {
      try {
        window.addHelped(id, stamp);
        return stamp;
      } catch (_) { /* fall through */ }
    }
    const data = helpedFallbackRead();
    data[id] = Array.isArray(data[id]) ? data[id] : [];
    data[id].push(stamp);
    helpedFallbackWrite(data);
    return stamp;
  }

  function removeHelpedEvent(id, iso) {
    if (typeof window.removeHelped === 'function') {
      try { window.removeHelped(id, iso); return; } catch (_) { /* fall through */ }
    }
    const data = helpedFallbackRead();
    const list = Array.isArray(data[id]) ? data[id].slice() : [];
    if (iso) {
      const idx = list.indexOf(iso);
      if (idx >= 0) list.splice(idx, 1);
      else if (list.length) list.pop();
    } else if (list.length) {
      list.pop();
    }
    data[id] = list;
    helpedFallbackWrite(data);
  }

  function seedHelped() {
    if (state.helpedSeeded) return;
    state.helpedSeeded = true;
    try {
      if (!window.localStorage) return;
      if (window.localStorage.getItem('gm_helped_v1') !== null) return;
    } catch (_) { return; }
    const seed = {
      i1: [ago(2 * 60 * 60 * 1000), ago(5 * DAY)],
      i2: [ago(DAY + 3 * 60 * 60 * 1000)],
      i4: [ago(3 * DAY)],
      i6: [ago(6 * DAY)],
      i7: [ago(9 * DAY)]
    };
    Object.keys(seed).forEach(function (id) {
      seed[id].forEach(function (iso) { addHelpedEvent(id, iso); });
    });
  }

  /* ------------------------------------------------------------------ */
  /* Scoped styles                                                       */
  /* ------------------------------------------------------------------ */

  const LIB_CSS = `
.lib-screen { display: flex; flex-direction: column; background: var(--bg); color: var(--ink); }
.lib-screen, .lib-screen *, .lib-screen *::before, .lib-screen *::after { box-sizing: border-box; }
.lib-screen button, .lib-screen input, .lib-screen textarea { font: inherit; }
.lib-screen button { -webkit-tap-highlight-color: transparent; }
.lib-screen button.primary { color: var(--primary-ink, var(--surface)); }
.lib-screen button:focus-visible, .lib-screen [tabindex]:focus-visible, .lib-screen input:focus-visible, .lib-screen textarea:focus-visible { outline: 2px solid var(--primary); outline-offset: 2px; }
.lib-screen svg { flex: none; }
.lib-topbar { flex: none; display: flex; align-items: center; justify-content: space-between; gap: 8px; min-height: 56px; padding: calc(10px + env(safe-area-inset-top, 0px)) 6px 4px 2px; max-width: 720px; width: 100%; margin: 0 auto; background: var(--bg); position: relative; z-index: 2; }
.lib-root .lib-topbar { padding: calc(13px + env(safe-area-inset-top, 0px)) 6px 6px 16px; }
.lib-topbar-left { display: flex; align-items: center; gap: 2px; min-width: 0; flex: 1; }
.lib-topbar-actions { display: flex; align-items: center; gap: 0; flex: none; }
.lib-title { margin: 0; min-width: 0; font-size: clamp(19px, 5.4vw, 23px); line-height: 1.2; font-weight: 700; letter-spacing: -0.01em; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.lib-topbar .lib-title { margin: 0; font-size: clamp(19px, 5.4vw, 23px); line-height: 1.2; font-weight: 720; letter-spacing: -0.015em; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.lib-icon-btn { width: 48px; height: 48px; min-width: 48px; padding: 0; display: inline-flex; align-items: center; justify-content: center; border: 0; border-radius: 50%; background: transparent; color: var(--ink); cursor: pointer; position: relative; }
.lib-icon-btn:hover { background: var(--soft); }
.lib-icon-btn svg { width: 24px; height: 24px; }
.lib-icon-btn.lib-sm { width: 44px; height: 44px; min-width: 44px; }
.lib-icon-btn.lib-sm svg { width: 20px; height: 20px; }
.lib-badge { position: absolute; top: 3px; right: 2px; min-width: 18px; height: 18px; padding: 0 4px; border-radius: 999px; background: var(--primary); color: var(--primary-ink, var(--surface)); font-size: 11px; font-weight: 700; line-height: 18px; text-align: center; }
.lib-page { flex: 1; min-height: 0; overflow-y: auto; -webkit-overflow-scrolling: touch; width: 100%; max-width: 720px; margin: 0 auto; padding: 4px 16px calc(32px + env(safe-area-inset-bottom, 0px)); }
.lib-root .lib-page { padding-bottom: calc(32px + env(safe-area-inset-bottom, 0px)); }
.lib-page-intro { margin: 2px 0 14px; color: var(--muted); font-size: 14px; line-height: 1.45; }
.lib-small { font-size: 13px; line-height: 1.4; }
.lib-primary-btn { display: inline-flex; align-items: center; justify-content: center; gap: 8px; min-height: 48px; padding: 0 18px; border-radius: 16px; font-weight: 600; cursor: pointer; text-align: center; line-height: 1.25; }
.lib-primary-btn svg { width: 20px; height: 20px; }
.lib-primary-block { width: 100%; }
.lib-primary-compact { padding: 0 14px; }
.lib-header-actions { display: flex; align-items: stretch; gap: 8px; margin: 0 0 14px; }
.lib-header-actions .primary { flex: 1; min-width: 0; padding-left: 12px; padding-right: 12px; }
.lib-header-actions .primary svg { width: 20px; height: 20px; flex: none; }
.lib-matches-btn { flex: none; min-height: 50px; padding: 0 14px; display: inline-flex; align-items: center; justify-content: center; gap: 6px; border: 1px solid var(--line); border-radius: 16px; background: var(--surface); color: var(--ink); font-size: 14px; font-weight: 650; cursor: pointer; white-space: nowrap; line-height: 1.2; }
.lib-matches-btn:hover { background: var(--soft); }
.lib-matches-btn svg { width: 19px; height: 19px; color: var(--primary); flex: none; }
.lib-secondary-btn { display: inline-flex; align-items: center; justify-content: center; gap: 8px; min-height: 48px; padding: 0 16px; border-radius: 16px; border: 1px solid var(--line); background: var(--surface); color: var(--ink); font-weight: 600; cursor: pointer; text-align: center; line-height: 1.25; }
.lib-secondary-btn:hover { background: var(--soft); }
.lib-secondary-btn svg { width: 20px; height: 20px; }
.lib-text-btn { display: inline-flex; align-items: center; justify-content: center; gap: 6px; min-height: 44px; padding: 0 10px; border: 0; border-radius: 12px; background: transparent; color: var(--primary); font-weight: 600; cursor: pointer; line-height: 1.25; }
.lib-text-btn:hover { background: var(--soft); text-decoration: none; }
.lib-text-btn svg { width: 18px; height: 18px; }
.lib-danger-text { color: var(--danger, #BA1A1A); }
.lib-danger-text:hover { background: var(--bg); }
.lib-divider { height: 1px; background: var(--line); width: 100%; }
.lib-card { background: var(--surface); border: 1px solid var(--line); border-radius: var(--radius-card, 16px); padding: 16px; }
.lib-tabs { display: grid; grid-template-columns: 1fr 1fr; gap: 4px; background: var(--surface); border: 1px solid var(--line); border-radius: 16px; padding: 4px; margin: 0 0 14px; }
.lib-tab { min-width: 0; min-height: 44px; padding: 6px 8px; border: 0; border-radius: 12px; background: transparent; color: var(--muted); font-size: 14px; font-weight: 600; display: flex; align-items: center; justify-content: center; gap: 6px; cursor: pointer; line-height: 1.2; }
.lib-tab.active { background: var(--soft); color: var(--ink); box-shadow: inset 0 0 0 1px var(--primary); }
.lib-tab-count { flex: none; min-width: 20px; height: 20px; padding: 0 5px; border-radius: 999px; background: var(--bg); color: var(--muted); font-size: 12px; font-weight: 600; display: inline-flex; align-items: center; justify-content: center; font-variant-numeric: tabular-nums; }
.lib-tab.active .lib-tab-count { background: var(--surface); color: var(--ink); }
.lib-list { display: flex; flex-direction: column; gap: 12px; touch-action: pan-y; }
.lib-thought-card { display: flex; flex-direction: column; gap: 10px; padding: 16px; transition: border-color .15s ease; }
.lib-thought-card:hover { border-color: var(--primary); }
.lib-card-main { display: flex; flex-direction: column; gap: 10px; align-items: stretch; width: 100%; padding: 0; margin: 0; border: 0; background: transparent; color: inherit; text-align: left; cursor: pointer; }
.lib-card-meta { display: flex; align-items: center; flex-wrap: wrap; gap: 8px; }
.lib-card-date { display: inline-flex; align-items: center; gap: 4px; font-size: 12.5px; line-height: 1.3; color: var(--muted); }
.lib-card-date svg { width: 15px; height: 15px; }
.lib-status-chip { display: inline-flex; align-items: center; gap: 5px; max-width: 100%; padding: 4px 9px; border-radius: 999px; background: var(--soft); color: var(--ink); font-size: 12px; font-weight: 600; line-height: 1.25; }
.lib-status-chip svg { width: 15px; height: 15px; }
.lib-status-chip.is-unassigned { background: var(--bg); color: var(--muted); box-shadow: inset 0 0 0 1px var(--line); }
.lib-status-chip.is-trash { background: var(--bg); color: var(--muted); box-shadow: inset 0 0 0 1px var(--line); }
.lib-thought-preview { margin: 0; color: var(--ink); font-size: 16px; line-height: 1.5; overflow-wrap: anywhere; word-break: break-word; display: -webkit-box; -webkit-line-clamp: 3; -webkit-box-orient: vertical; overflow: hidden; }
.lib-mark { background: var(--soft); color: var(--ink); border-radius: 4px; padding: 0 2px; font-weight: 600; }
.lib-cond-chips { display: flex; flex-wrap: wrap; gap: 6px; }
.lib-cond-chip { display: inline-flex; align-items: center; gap: 4px; max-width: 100%; min-height: 28px; padding: 4px 9px; border-radius: 999px; border: 1px solid var(--line); background: var(--bg); color: var(--ink); font-size: 12.5px; line-height: 1.25; overflow-wrap: anywhere; }
.lib-more-chip { color: var(--muted); }
.lib-card-footer { display: flex; align-items: center; justify-content: space-between; flex-wrap: nowrap; gap: 6px; padding-top: 10px; border-top: 1px solid var(--line); }
.lib-cond-action { display: inline-flex; align-items: center; gap: 5px; flex: none; min-height: 44px; padding: 0 8px; margin-left: -8px; border: 0; border-radius: 12px; background: transparent; color: var(--muted); font-size: 13px; font-weight: 600; cursor: pointer; white-space: nowrap; }
.lib-cond-action:hover { background: var(--bg); color: var(--ink); }
.lib-cond-action svg { width: 18px; height: 18px; }
.lib-helped-btn { display: inline-flex; align-items: center; justify-content: center; gap: 6px; flex: none; min-height: 44px; padding: 0 11px; border-radius: 999px; border: 1px solid var(--line); background: var(--surface); color: var(--ink); font-size: 13px; font-weight: 600; cursor: pointer; white-space: nowrap; }
.lib-helped-btn:hover { background: var(--soft); }
.lib-helped-btn svg { width: 18px; height: 18px; }
.lib-helped-count { font-variant-numeric: tabular-nums; min-width: 20px; padding: 1px 6px; border-radius: 999px; background: var(--bg); color: var(--muted); font-size: 12px; font-weight: 600; }
.lib-empty { display: flex; flex-direction: column; align-items: center; text-align: center; padding: 32px 18px 24px; gap: 10px; }
.lib-empty-icon { width: 56px; height: 56px; border-radius: 50%; background: var(--soft); color: var(--ink); display: grid; place-items: center; margin-bottom: 2px; }
.lib-empty-icon svg { width: 26px; height: 26px; }
.lib-empty-title { margin: 0; font-size: 18px; line-height: 1.3; font-weight: 700; }
.lib-empty-text { margin: 0; max-width: 340px; color: var(--muted); font-size: 14px; line-height: 1.5; }
.lib-empty-actions { display: flex; flex-direction: column; align-items: center; gap: 6px; width: 100%; margin-top: 6px; }
.lib-empty-actions .lib-primary-btn, .lib-empty-actions .lib-secondary-btn { width: 100%; max-width: 300px; }
.lib-example-chip { min-height: 44px; padding: 0 14px; border-radius: 999px; border: 1px solid var(--line); background: var(--surface); color: var(--ink); font-size: 13px; font-weight: 600; cursor: pointer; margin-top: 4px; }
.lib-example-chip:hover { background: var(--soft); }
.lib-search-field { display: flex; align-items: center; gap: 4px; min-height: 52px; padding: 0 4px 0 14px; margin: 2px 0 14px; border: 1px solid var(--line); border-radius: 16px; background: var(--surface); }
.lib-search-field:focus-within { border-color: var(--primary); box-shadow: 0 0 0 3px var(--soft); }
.lib-search-field > svg { width: 22px; height: 22px; color: var(--muted); flex: none; }
.lib-search-field input { flex: 1; min-width: 0; height: 48px; padding: 0 4px; border: 0; outline: none; background: transparent; color: var(--ink); font-size: 16px; line-height: 1.3; }
.lib-search-field input::-webkit-search-cancel-button { -webkit-appearance: none; display: none; }
.lib-search-field input::placeholder { color: var(--muted); opacity: .85; }
.lib-search-clear { width: 44px; height: 44px; min-width: 44px; }
.lib-search-results { display: flex; flex-direction: column; gap: 12px; }
.lib-search-count { font-size: 13px; margin: 0 2px -2px; color: var(--muted); }
.lib-page form, .lib-form { display: flex; flex-direction: column; }
.lib-field-label { display: block; margin: 0 0 8px 2px; font-size: 15px; font-weight: 600; }
.lib-textarea { display: block; width: 100%; min-height: 220px; padding: 15px 16px; border: 1px solid var(--line); border-radius: 16px; background: var(--surface); color: var(--ink); font-size: 17px; line-height: 1.55; resize: vertical; outline: none; overflow-wrap: anywhere; word-break: break-word; }
.lib-textarea:focus { border-color: var(--primary); box-shadow: 0 0 0 3px var(--soft); }
.lib-textarea.has-error { border-color: var(--danger, #BA1A1A); }
.lib-textarea::placeholder { color: var(--muted); opacity: .75; }
.lib-field-hint { margin: 8px 2px 0; color: var(--muted); font-size: 13px; line-height: 1.4; }
.lib-options-card { margin-top: 16px; padding: 2px 16px; }
.lib-option-block { padding: 12px 0; }
.lib-option-head { display: flex; align-items: flex-start; justify-content: space-between; gap: 10px; }
.lib-option-lead { display: flex; align-items: flex-start; gap: 10px; min-width: 0; flex: 1; }
.lib-option-lead > svg { width: 21px; height: 21px; color: var(--primary); margin-top: 2px; }
.lib-option-body { min-width: 0; flex: 1; }
.lib-option-title { font-size: 15px; font-weight: 600; line-height: 1.3; }
.lib-option-sub { margin-top: 2px; color: var(--muted); font-size: 13px; line-height: 1.4; overflow-wrap: anywhere; }
.lib-option-action { flex: none; margin-top: -8px; margin-right: -8px; }
.lib-option-chips { margin-top: 10px; padding-left: 31px; }
.lib-linked-mini { display: flex; align-items: center; gap: 8px; margin-top: 8px; padding: 8px 8px 8px 12px; border-radius: 12px; background: var(--bg); border: 1px solid var(--line); }
.lib-linked-mini-body { flex: 1; min-width: 0; }
.lib-linked-mini-date { font-size: 13px; font-weight: 600; }
.lib-linked-mini-note { font-size: 12.5px; color: var(--muted); line-height: 1.35; overflow-wrap: anywhere; margin-top: 1px; }
.lib-form-actions { margin-top: 18px; }
.lib-form-secondary { display: flex; justify-content: center; margin-top: 6px; }
.lib-error { margin-top: 10px; padding: 10px 12px; border-radius: 12px; background: var(--bg); background: color-mix(in srgb, var(--danger, #BA1A1A) 10%, var(--surface)); color: var(--danger, #BA1A1A); font-size: 13.5px; line-height: 1.4; }
.lib-notice { display: flex; align-items: flex-start; gap: 10px; padding: 12px; border-radius: 14px; background: var(--soft); color: var(--ink); font-size: 13px; line-height: 1.45; margin-top: 12px; }
.lib-notice > svg { width: 19px; height: 19px; margin-top: 1px; }
.lib-notice-body { flex: 1; min-width: 0; }
.lib-notice .lib-text-btn { min-height: 36px; padding: 0 8px; margin: 4px -8px -4px 0; }
.lib-section { margin-top: 16px; }
.lib-card-section { padding: 16px; }
.lib-section-head { display: flex; align-items: center; justify-content: space-between; gap: 8px; margin-bottom: 10px; }
.lib-section-title { display: flex; align-items: center; gap: 8px; margin: 0; font-size: 15px; line-height: 1.3; font-weight: 700; }
.lib-section-title svg { width: 20px; height: 20px; color: var(--primary); }
.lib-section-action { margin: -8px -8px -8px 0; }
.lib-section-note { margin: 8px 0 0; color: var(--muted); font-size: 13px; line-height: 1.45; }
.lib-count-pill { flex: none; padding: 3px 8px; border-radius: 999px; background: var(--bg); color: var(--muted); font-size: 12px; font-weight: 600; white-space: nowrap; font-variant-numeric: tabular-nums; }
.lib-detail-meta { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; margin: 0 0 12px; }
.lib-thought-full { color: var(--ink); font-size: 17px; line-height: 1.6; overflow-wrap: anywhere; word-break: break-word; }
.lib-thought-full p { margin: 0 0 13px; white-space: pre-wrap; }
.lib-thought-full p:last-child { margin-bottom: 0; }
.lib-dates { margin: 10px 2px 0; color: var(--muted); font-size: 12.5px; line-height: 1.4; }
.lib-actions-row { display: flex; align-items: stretch; gap: 10px; margin-top: 16px; }
.lib-actions-row .primary { flex: 1; min-width: 0; }
.lib-actions-row .lib-secondary-btn { flex: none; }
.lib-danger-row { display: flex; justify-content: center; margin-top: 8px; }
.lib-trash-banner { display: flex; flex-direction: column; gap: 12px; margin-bottom: 12px; background: var(--surface); border: 1px solid var(--line); border-radius: var(--radius-card, 16px); padding: 16px; }
.lib-trash-banner-head { display: flex; align-items: flex-start; gap: 10px; }
.lib-trash-banner-head > svg { width: 22px; height: 22px; color: var(--muted); margin-top: 1px; }
.lib-trash-banner-title { font-size: 15px; font-weight: 700; }
.lib-trash-banner-text { margin: 3px 0 0; color: var(--muted); font-size: 13px; line-height: 1.45; }
.lib-cond-list { display: flex; flex-direction: column; gap: 8px; margin-bottom: 12px; }
.lib-cond-item { display: flex; align-items: center; justify-content: space-between; gap: 12px; padding: 11px 12px; border-radius: 12px; background: var(--bg); border: 1px solid var(--line); }
.lib-cond-item-label { font-size: 14px; font-weight: 600; line-height: 1.3; }
.lib-cond-range-pill { flex: none; padding: 4px 10px; border-radius: 999px; background: var(--soft); color: var(--ink); font-size: 13px; font-weight: 600; white-space: nowrap; font-variant-numeric: tabular-nums; }
.lib-fit { display: flex; align-items: flex-start; gap: 8px; padding: 10px 12px; border-radius: 12px; border: 1px solid var(--line); background: var(--bg); color: var(--muted); font-size: 13px; line-height: 1.45; }
.lib-fit > svg { width: 18px; height: 18px; margin-top: 1px; }
.lib-fit.is-ok { background: var(--soft); color: var(--ink); border-color: transparent; }
.lib-fit.is-ok > svg { color: var(--ink); }
.lib-link-entry { display: flex; align-items: center; gap: 10px; width: 100%; padding: 12px; border: 1px solid var(--line); border-radius: 14px; background: var(--bg); color: var(--ink); text-align: left; cursor: pointer; }
.lib-link-entry:hover { border-color: var(--primary); }
.lib-link-entry.is-missing { cursor: default; }
.lib-link-entry-body { flex: 1; min-width: 0; }
.lib-link-entry-title { display: flex; align-items: center; flex-wrap: wrap; gap: 6px; font-size: 14px; font-weight: 600; line-height: 1.35; }
.lib-link-entry-note { margin-top: 2px; color: var(--muted); font-size: 13px; line-height: 1.4; overflow-wrap: anywhere; }
.lib-link-entry > svg { width: 20px; height: 20px; color: var(--muted); flex: none; }
.lib-entry-values { display: flex; flex-wrap: wrap; gap: 6px; margin-top: 10px; }
.lib-value-chip { display: inline-flex; align-items: center; gap: 4px; padding: 3px 8px; border-radius: 999px; background: var(--bg); border: 1px solid var(--line); color: var(--muted); font-size: 12px; line-height: 1.3; white-space: nowrap; }
.lib-value-chip b { color: var(--ink); font-weight: 700; font-variant-numeric: tabular-nums; }
.lib-helped-actions { margin-top: 4px; }
.lib-helped-detail-btn { width: 100%; }
.lib-history-list { margin-top: 12px; }
.lib-history-item { display: flex; align-items: center; gap: 8px; min-height: 44px; padding: 6px 0; border-top: 1px solid var(--line); }
.lib-history-item:first-child { border-top: 0; }
.lib-history-icon { display: inline-flex; align-items: center; justify-content: center; width: 28px; height: 28px; border-radius: 50%; background: var(--soft); color: var(--ink); flex: none; }
.lib-history-icon svg { width: 15px; height: 15px; }
.lib-history-date { flex: 1; min-width: 0; font-size: 13.5px; line-height: 1.35; }
.lib-history-remove { width: 40px; height: 40px; min-width: 40px; color: var(--muted); }
.lib-history-remove svg { width: 18px; height: 18px; }
.lib-context-card { padding: 12px 14px; margin-bottom: 14px; background: var(--bg); }
.lib-context-label { font-size: 12px; color: var(--muted); margin-bottom: 3px; }
.lib-context-text { font-size: 14px; line-height: 1.45; color: var(--ink); overflow-wrap: anywhere; }
.lib-cond-row { display: flex; flex-direction: column; gap: 10px; padding: 14px 16px; }
.lib-cond-head { display: flex; align-items: flex-start; justify-content: space-between; gap: 8px; }
.lib-cond-head-main { min-width: 0; flex: 1; }
.lib-cond-name { font-size: 16px; font-weight: 700; line-height: 1.3; }
.lib-cond-range-text { margin-top: 2px; font-size: 13px; color: var(--muted); font-variant-numeric: tabular-nums; }
.lib-presets { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 6px; }
.lib-preset { min-width: 0; min-height: 50px; padding: 5px 3px; border-radius: 12px; border: 1px solid var(--line); background: var(--bg); color: var(--ink); font-size: 12.5px; font-weight: 600; cursor: pointer; white-space: normal; text-align: center; line-height: 1.2; display: inline-flex; flex-direction: column; align-items: center; justify-content: center; gap: 1px; }
.lib-preset:hover { background: var(--surface); }
.lib-preset.active { background: var(--soft); border-color: var(--primary); color: var(--ink); font-weight: 700; }
.lib-preset-range { font-size: 11px; font-weight: 500; color: var(--muted); font-variant-numeric: tabular-nums; line-height: 1.2; }
.lib-range { position: relative; height: 44px; margin: 2px 2px 0; }
.lib-range-track { position: absolute; left: 0; right: 0; top: 19px; height: 6px; border-radius: 999px; background: var(--line); }
.lib-range-fill { position: absolute; top: 0; bottom: 0; border-radius: 999px; background: var(--primary); left: var(--lo, 0%); width: calc(var(--hi, 100%) - var(--lo, 0%)); }
.lib-range input[type="range"] { position: absolute; left: 0; top: 0; width: 100%; height: 44px; margin: 0; padding: 0; background: transparent; -webkit-appearance: none; appearance: none; pointer-events: none; }
.lib-range input[type="range"]::-webkit-slider-runnable-track { height: 44px; background: transparent; border: 0; }
.lib-range input[type="range"]::-moz-range-track { height: 44px; background: transparent; border: 0; }
.lib-range input[type="range"]::-webkit-slider-thumb { -webkit-appearance: none; pointer-events: auto; width: 26px; height: 26px; margin-top: 9px; border-radius: 50%; background: var(--surface); border: 2px solid var(--primary); box-shadow: 0 1px 4px rgba(0, 0, 0, 0.2); cursor: grab; }
.lib-range input[type="range"]::-webkit-slider-thumb:active { cursor: grabbing; }
.lib-range input[type="range"]::-moz-range-thumb { pointer-events: auto; width: 24px; height: 24px; border-radius: 50%; background: var(--surface); border: 2px solid var(--primary); box-shadow: 0 1px 4px rgba(0, 0, 0, 0.2); cursor: grab; }
.lib-range-scale { display: flex; justify-content: space-between; margin: -8px 2px 0; color: var(--muted); font-size: 11.5px; font-variant-numeric: tabular-nums; }
.lib-add-cond-btn { width: 100%; min-height: 48px; padding: 0 14px; display: inline-flex; align-items: center; justify-content: center; gap: 8px; border: 1px dashed var(--line); border-radius: 16px; background: transparent; color: var(--primary); font-weight: 600; cursor: pointer; }
.lib-add-cond-btn:hover { background: var(--soft); }
.lib-add-cond-btn svg { width: 20px; height: 20px; }
.lib-scale-picker { padding: 14px 16px; }
.lib-scale-picker-head { display: flex; align-items: center; justify-content: space-between; gap: 8px; margin-bottom: 8px; }
.lib-scale-picker-title { margin: 0; font-size: 15px; font-weight: 700; }
.lib-scale-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 8px; }
.lib-scale-btn { min-width: 0; min-height: 46px; padding: 6px 10px; display: flex; align-items: center; justify-content: space-between; gap: 4px; border: 1px solid var(--line); border-radius: 12px; background: var(--bg); color: var(--ink); font-size: 14px; font-weight: 600; cursor: pointer; text-align: left; line-height: 1.25; }
.lib-scale-btn:hover { border-color: var(--primary); background: var(--soft); }
.lib-scale-btn svg { width: 18px; height: 18px; color: var(--muted); }
.lib-source-card { margin-top: 14px; padding: 16px; }
.lib-source-head { display: flex; align-items: flex-start; gap: 10px; }
.lib-source-head > svg { width: 21px; height: 21px; color: var(--primary); margin-top: 1px; }
.lib-source-title { margin: 0; font-size: 15px; font-weight: 700; line-height: 1.3; }
.lib-source-latest { margin-top: 10px; padding: 10px 12px; border-radius: 12px; background: var(--bg); border: 1px solid var(--line); }
.lib-source-latest-head { display: flex; align-items: center; justify-content: space-between; gap: 8px; flex-wrap: wrap; }
.lib-source-date { font-size: 13.5px; font-weight: 600; }
.lib-source-actions { display: flex; align-items: center; flex-wrap: wrap; gap: 4px; margin-top: 8px; }
.lib-source-actions .lib-text-btn { margin-left: -8px; }
.lib-source-note { margin: 8px 0 0; color: var(--muted); font-size: 12.5px; line-height: 1.4; }
.lib-cond-empty { padding: 18px 16px; text-align: center; display: flex; flex-direction: column; align-items: center; gap: 8px; }
.lib-cond-empty-icon { width: 44px; height: 44px; border-radius: 50%; background: var(--soft); display: grid; place-items: center; color: var(--ink); }
.lib-cond-empty-icon svg { width: 22px; height: 22px; }
.lib-cond-empty-title { margin: 0; font-size: 16px; font-weight: 700; }
.lib-cond-empty-text { margin: 0; color: var(--muted); font-size: 13px; line-height: 1.45; max-width: 300px; }
.lib-cond-page { padding-bottom: 0; }
.lib-sticky-actions { position: sticky; bottom: 0; z-index: 15; display: flex; align-items: center; gap: 8px; margin: 16px -16px 0; padding: 10px 16px calc(12px + env(safe-area-inset-bottom, 0px)); background: var(--bg); border-top: 1px solid var(--line); }
.lib-sticky-actions .primary { flex: 1; min-width: 0; }
.lib-sticky-actions .lib-text-btn { flex: none; }
.lib-modal-backdrop { position: absolute; inset: 0; z-index: 80; display: flex; align-items: center; justify-content: center; padding: 16px; background: rgba(20, 24, 20, 0.44); }
.lib-modal-backdrop.lib-sheet-backdrop { align-items: flex-end; padding: 0; }
.lib-dialog { width: 100%; max-width: 380px; max-height: 88%; overflow-y: auto; padding: 20px; border-radius: 20px; background: var(--surface); color: var(--ink); box-shadow: 0 14px 40px rgba(0, 0, 0, 0.24); }
.lib-dialog-title { margin: 0 0 8px; font-size: 18px; line-height: 1.3; font-weight: 700; }
.lib-dialog-text { margin: 0 0 16px; color: var(--muted); font-size: 14px; line-height: 1.5; }
.lib-dialog-actions { display: flex; align-items: center; justify-content: flex-end; flex-wrap: wrap; gap: 6px; }
.lib-sheet { width: 100%; max-width: 640px; max-height: 84%; overflow-y: auto; padding: 14px 16px calc(18px + env(safe-area-inset-bottom, 0px)); border-radius: 20px 20px 0 0; background: var(--surface); color: var(--ink); box-shadow: 0 -8px 32px rgba(0, 0, 0, 0.18); }
.lib-sheet-head { display: flex; align-items: center; justify-content: space-between; gap: 8px; margin-bottom: 2px; }
.lib-sheet-title { margin: 0; font-size: 18px; line-height: 1.3; font-weight: 700; }
.lib-sheet-sub { margin: 0 0 12px; color: var(--muted); font-size: 13px; line-height: 1.45; }
.lib-sheet-list { display: flex; flex-direction: column; gap: 8px; }
.lib-entry-option { display: flex; flex-direction: column; gap: 5px; width: 100%; padding: 12px; border: 1px solid var(--line); border-radius: 14px; background: var(--bg); color: var(--ink); text-align: left; cursor: pointer; }
.lib-entry-option:hover { border-color: var(--primary); background: var(--soft); }
.lib-entry-option-top { display: flex; align-items: center; justify-content: space-between; gap: 8px; flex-wrap: wrap; }
.lib-entry-option-date { font-size: 14px; font-weight: 600; }
.lib-entry-option-note { color: var(--muted); font-size: 13px; line-height: 1.4; overflow-wrap: anywhere; }
.lib-sheet-clear { margin: 8px 0 0 -8px; }
.lib-sheet-empty { padding: 16px 4px; color: var(--muted); font-size: 14px; }
.lib-flash { box-shadow: 0 0 0 2px var(--primary); }
@media (max-width: 350px) {
  .lib-page { padding-left: 12px; padding-right: 12px; }
  .lib-root .lib-topbar { padding-left: 12px; }
  .lib-card { padding: 14px; }
  .lib-cond-page { padding-bottom: 0; }
  .lib-sticky-actions { margin-left: -12px; margin-right: -12px; padding-left: 12px; padding-right: 12px; }
  .lib-tab { font-size: 13px; padding-left: 4px; padding-right: 4px; }
  .lib-header-actions { gap: 6px; margin-bottom: 12px; }
  .lib-header-actions .primary { padding-left: 10px; padding-right: 10px; font-size: 14.5px; }
  .lib-matches-btn { padding: 0 10px; font-size: 13.5px; gap: 5px; }
  .lib-card-footer { gap: 4px; }
  .lib-cond-action { padding: 0 6px; margin-left: -6px; gap: 4px; }
  .lib-helped-btn { padding: 0 8px; gap: 4px; }
  .lib-helped-btn .lib-helped-count { display: none; }
  .lib-option-head { gap: 4px; }
  .lib-option-lead { gap: 8px; }
  .lib-option-action { padding: 0 6px; margin-right: -6px; }
}
@media (prefers-reduced-motion: reduce) {
  .lib-screen * { transition: none !important; animation: none !important; scroll-behavior: auto !important; }
}
`;

  /* ------------------------------------------------------------------ */
  /* Route helpers & state helpers                                       */
  /* ------------------------------------------------------------------ */

  function parseRoute(route) {
    let raw = String(route == null ? 'library' : route).trim();
    raw = raw.replace(/^#\/?/, '').replace(/^\//, '');
    const qi = raw.indexOf('?');
    const pathPart = qi >= 0 ? raw.slice(0, qi) : raw;
    const queryPart = qi >= 0 ? raw.slice(qi + 1) : '';
    const params = {};
    if (queryPart) {
      queryPart.split('&').forEach(function (pair) {
        if (!pair) return;
        const eq = pair.indexOf('=');
        const k = eq >= 0 ? pair.slice(0, eq) : pair;
        let v = eq >= 0 ? pair.slice(eq + 1) : '';
        try { v = decodeURIComponent(v.replace(/\+/g, ' ')); } catch (_) { /* keep */ }
        try { params[decodeURIComponent(k)] = v; } catch (_) { params[k] = v; }
      });
    }
    const parts = pathPart.split('/').filter(Boolean).map(function (p) {
      try { return decodeURIComponent(p); } catch (_) { return p; }
    });
    return { raw: raw, path: pathPart, parts: parts, params: params };
  }

  function cleanFrom(v) {
    const allowed = { library: 1, detail: 1, new: 1, search: 1, trash: 1, feed: 1, summary: 1, settings: 1, matches: 1, entry: 1 };
    return allowed[v] ? v : '';
  }
  function cleanBack(v) {
    const allowed = { search: 1, feed: 1, library: 1, summary: 1, settings: 1, matches: 1 };
    return allowed[v] ? v : '';
  }
  function detailRoute(id, from) {
    return 'detail/' + id + (from ? '?from=' + encodeURIComponent(from) : '');
  }
  function condRoute(id, from, back) {
    const q = [];
    if (from) q.push('from=' + encodeURIComponent(from));
    if (back) q.push('back=' + encodeURIComponent(back));
    return 'conditions/' + id + (q.length ? '?' + q.join('&') : '');
  }

  function rootRouteOf(route) {
    return String(route || '').split('?')[0].split('/')[0];
  }

  function newReturnRoute(consume) {
    const allowed = { feed: 1, summary: 1, library: 1, settings: 1 };
    const r = window.gmReturnRoute;
    if (consume) { try { window.gmReturnRoute = null; } catch (_) { window.gmReturnRoute = undefined; } }
    return allowed[r] ? r : 'library';
  }

  function draftDirty() {
    return state.draft.text.length > 0 || state.draft.conditions.length > 0 || !!state.draft.link;
  }
  function hasDraft() {
    return draftDirty();
  }
  function editDirty(thought) {
    const d = state.editDraft;
    if (!d || !thought) return false;
    return d.text !== thought.text || (d.link || null) !== (thought.link || null);
  }

  function closeModal() {
    const root = document.getElementById('lib-modal-root');
    if (root) root.innerHTML = '';
    state.entryPickerTarget = null;
  }

  function showModal(kind, inner) {
    const root = document.getElementById('lib-modal-root');
    if (!root) return;
    const cls = kind === 'sheet' ? 'lib-modal-backdrop lib-sheet-backdrop' : 'lib-modal-backdrop';
    root.innerHTML = '<div class="' + cls + '" onclick="libBackdropClick(event)"><div class="' + (kind === 'sheet' ? 'lib-sheet' : 'lib-dialog') + '" role="dialog" aria-modal="true">' + inner + '</div></div>';
    setTimeout(function () {
      const auto = root.querySelector('[data-autofocus]') || root.querySelector('button, input, textarea');
      if (auto && typeof auto.focus === 'function') { try { auto.focus({ preventScroll: true }); } catch (_) { auto.focus(); } }
    }, 0);
  }

  function showDialog(inner) { showModal('dialog', inner); }
  function showSheet(inner) { showModal('sheet', inner); }

  function showFormError(errorId, textareaId, message) {
    const errorEl = document.getElementById(errorId);
    const area = document.getElementById(textareaId);
    if (errorEl) { errorEl.textContent = message; errorEl.hidden = false; }
    if (area) {
      area.classList.add('has-error');
      area.setAttribute('aria-invalid', 'true');
      try { area.focus({ preventScroll: false }); } catch (_) { area.focus(); }
    }
  }

  function clearFormError(errorId, textareaId) {
    const errorEl = document.getElementById(errorId);
    const area = document.getElementById(textareaId);
    if (errorEl) { errorEl.hidden = true; errorEl.textContent = ''; }
    if (area) { area.classList.remove('has-error'); area.removeAttribute('aria-invalid'); }
  }

  function autoGrow(el) {
    if (!el) return;
    el.style.height = 'auto';
    const min = 220;
    el.style.height = Math.max(min, el.scrollHeight + 4) + 'px';
  }

  /* ------------------------------------------------------------------ */
  /* Card renderers                                                      */
  /* ------------------------------------------------------------------ */

  function helpedButtonInner(count) {
    return icon('thumb_up', 'sm') + '<span>Мне помогло</span>' + (count > 0 ? '<span class="lib-helped-count">' + count + '</span>' : '');
  }

  function conditionChipsHtml(conditions, limit) {
    const list = conditions || [];
    if (!list.length) return '';
    const shown = limit && list.length > limit ? list.slice(0, limit) : list;
    let html = shown.map(function (c) {
      return '<span class="chip lib-cond-chip">' + esc(scaleLabel(c.scale)) + ' ' + esc(c.from) + '–' + esc(c.to) + '</span>';
    }).join('');
    if (limit && list.length > limit) html += '<span class="chip lib-cond-chip lib-more-chip">+' + (list.length - limit) + '</span>';
    return '<div class="lib-cond-chips" aria-label="Условия">' + html + '</div>';
  }

  function insightCardHtml(t, opts) {
    opts = opts || {};
    const from = opts.from || 'library';
    const conditions = t.conditions || [];
    const helpedCount = helpedEvents(t.id).length;
    const route = detailRoute(t.id, from);
    const preview = opts.query ? excerptHtml(t.text, opts.query, 180) : esc(excerptPlain(t.text, 190));
    const statusChip = opts.showStatus
      ? '<span class="lib-status-chip ' + (conditions.length ? '' : 'is-unassigned') + '">' + icon(conditions.length ? 'lightbulb_outline' : 'notes', 'xs') + '<span>' + (conditions.length ? 'С подсказкой' : 'Без подсказки') + '</span></span>'
      : '';
    return '<article class="card lib-thought-card" data-insight-id="' + attr(t.id) + '">' +
      '<button type="button" class="lib-card-main" onclick="libCardClick(event, \'' + attr(route) + '\')">' +
        '<div class="lib-card-meta">' + statusChip +
          '<span class="muted lib-card-date">' + icon('schedule', 'xs') + '<span>Изменено ' + esc(fmtDate(t.updatedAt)) + '</span></span>' +
        '</div>' +
        '<p class="lib-thought-preview">' + preview + '</p>' +
        conditionChipsHtml(conditions, 2) +
      '</button>' +
      '<div class="lib-card-footer">' +
          '<button type="button" class="lib-cond-action" aria-label="Настроить условия мысли" onclick="libCardConditions(event, \'' + attr(t.id) + '\', \'' + attr(from) + '\')">' +
          icon('tune', 'sm') + '<span>Условия</span>' +
        '</button>' +
        '<button type="button" class="lib-helped-btn" data-helped-btn="' + attr(t.id) + '" aria-label="Отметить «Мне помогло»" onclick="libCardHelped(event, \'' + attr(t.id) + '\')">' +
          helpedButtonInner(helpedCount) +
        '</button>' +
      '</div>' +
    '</article>';
  }

  function trashCardHtml(t) {
    const conditions = t.conditions || [];
    return '<article class="card lib-thought-card lib-trash-card" data-insight-id="' + attr(t.id) + '">' +
      '<button type="button" class="lib-card-main" onclick="libCardClick(event, \'' + attr(detailRoute(t.id, 'trash')) + '\')">' +
        '<div class="lib-card-meta">' +
          '<span class="lib-status-chip ' + (conditions.length ? '' : 'is-unassigned') + '">' + icon(conditions.length ? 'lightbulb_outline' : 'notes', 'xs') + '<span>' + (conditions.length ? 'С подсказкой' : 'Без подсказки') + '</span></span>' +
          '<span class="muted lib-card-date">' + icon('delete_outline', 'xs') + '<span>Удалена ' + esc(fmtDate(t.trashedAt)) + '</span></span>' +
        '</div>' +
        '<p class="lib-thought-preview">' + esc(excerptPlain(t.text, 190)) + '</p>' +
        conditionChipsHtml(conditions, 2) +
      '</button>' +
    '</article>';
  }

  /* ------------------------------------------------------------------ */
  /* Detail, helped section, edit                                        */
  /* ------------------------------------------------------------------ */

  function helpedSectionHtml(t, events) {
    const active = !t.trashedAt;
    let html = '<section class="card lib-card-section lib-section" id="lib-helped-section" data-id="' + attr(t.id) + '" data-trashed="' + (active ? '0' : '1') + '">' +
      '<div class="lib-section-head">' +
        '<h2 class="lib-section-title">' + icon('history') + '<span>Мне помогло</span></h2>' +
        (events.length ? '<span class="lib-count-pill">' + events.length + ' ' + plural(events.length, 'отметка', 'отметки', 'отметок') + '</span>' : '') +
      '</div>';
    if (active) {
      html += '<p class="lib-section-note">Отмечай, когда мысль пригодилась. Это только для тебя.</p>' +
        '<div class="lib-helped-actions"><button type="button" class="lib-secondary-btn lib-helped-detail-btn" onclick="libAddHelped(\'' + attr(t.id) + '\')">' + icon('thumb_up') + '<span>Мне помогло</span></button></div>';
    } else {
      html += '<p class="lib-section-note">Отметки сохранятся после восстановления.</p>';
    }
    if (events.length) {
      html += '<div class="lib-history-list" role="list">' + events.map(function (iso) {
        return '<div class="lib-history-item" role="listitem">' +
          '<span class="lib-history-icon" aria-hidden="true">' + icon('thumb_up', 'xs') + '</span>' +
          '<span class="lib-history-date">' + esc(fmtDateTimeCap(iso)) + '</span>' +
          (active ? '<button type="button" class="icon lib-icon-btn lib-history-remove" aria-label="Убрать отметку от ' + attr(fmtDateTime(iso)) + '" onclick="libRemoveHelped(\'' + attr(t.id) + '\', \'' + attr(iso) + '\')">' + icon('close') + '</button>' : '') +
        '</div>';
      }).join('') + '</div>';
    } else {
      html += '<p class="lib-section-note">Пока нет отметок.</p>';
    }
    return html + '</section>';
  }

  function refreshHelpedUI(id) {
    const t = findThought(id);
    if (!t) return;
    const events = helpedEvents(id);
    const section = document.getElementById('lib-helped-section');
    if (section && section.getAttribute('data-id') === id) {
      section.outerHTML = helpedSectionHtml(t, events);
    }
    const buttons = document.querySelectorAll('[data-helped-btn="' + id.replace(/"/g, '\\"') + '"]');
    for (let i = 0; i < buttons.length; i++) {
      buttons[i].innerHTML = helpedButtonInner(events.length);
      buttons[i].setAttribute('aria-label', 'Отметить «Мне помогло»' + (events.length ? ', отметок: ' + events.length : ''));
    }
  }

  function linkedEntryCardHtml(link) {
    if (!link) return '';
    const entry = entryById(link);
    let body;
    if (entry) {
      body = '<button type="button" class="lib-link-entry" onclick="go(\'entry\')">' +
        '<span class="lib-link-entry-body">' +
          '<span class="lib-link-entry-title">' + icon('calendar', 'xs') + '<span>' + esc(fmtDateTimeCap(entry.at)) + '</span></span>' +
          '<span class="lib-link-entry-note">' + esc(sliceText(flatText(entry.note), 120) || 'Без заметки') + '</span>' +
          '<span class="lib-entry-values">' + entryValuesChips(entry) + '</span>' +
        '</span>' + icon('chevron_right') +
      '</button>';
    } else {
      body = '<div class="lib-link-entry is-missing">' +
        '<span class="lib-link-entry-body">' +
          '<span class="lib-link-entry-title">' + icon('info', 'xs') + '<span>Запись недоступна</span></span>' +
          '<span class="lib-link-entry-note">Ссылка сохранена, но запись не найдена. Мысль и условия не изменились.</span>' +
        '</span>' +
      '</div>';
    }
    return '<section class="lib-section">' +
      '<div class="lib-section-head"><h2 class="lib-section-title">' + icon('link') + '<span>Связанная запись</span></h2></div>' +
      body +
      '<p class="lib-section-note">Ссылка не влияет на подбор и сохранится, даже если запись удалить.</p>' +
    '</section>';
  }

  function thoughtDetailHtml(t, from) {
    const id = t.id;
    const trashed = !!t.trashedAt;
    const conditions = t.conditions || [];
    const events = helpedEvents(id);
    const backLabel = trashed ? 'Назад в корзину' : 'Назад';
    const editRoute = 'detail/' + id + '?edit=1' + (from ? '&from=' + encodeURIComponent(from) : '');
    const condLink = condRoute(id, 'detail', from);
    const topbar = '<header class="topbar lib-topbar">' +
      '<div class="lib-topbar-left">' +
        '<button type="button" class="icon lib-icon-btn" aria-label="' + backLabel + '" onclick="libDetailBack(\'' + attr(from) + '\')">' + icon('arrow_back') + '</button>' +
        '<h1 class="lib-title">' + (trashed ? 'Удалённая мысль' : 'Мысль') + '</h1>' +
      '</div>' +
    '</header>';

    let content = '';
    if (trashed) {
      content += '<section class="lib-trash-banner" aria-label="Мысль в корзине">' +
        '<div class="lib-trash-banner-head">' + icon('delete_outline') +
          '<div><div class="lib-trash-banner-title">Мысль в корзине</div>' +
          '<p class="lib-trash-banner-text">Удалена ' + esc(fmtDateTime(t.trashedAt)) + '. Условия, ссылка и история «Мне помогло» сохранятся после восстановления.</p></div>' +
        '</div>' +
        '<button type="button" class="primary lib-primary-btn lib-primary-block" onclick="libRestore(\'' + attr(id) + '\')">' + icon('restore_from_trash') + '<span>Восстановить</span></button>' +
      '</section>';
    } else {
      content += '<div class="lib-detail-meta">' +
        '<span class="lib-status-chip ' + (conditions.length ? '' : 'is-unassigned') + '">' +
          icon(conditions.length ? 'lightbulb_outline' : 'notes', 'xs') +
          '<span>' + (conditions.length ? 'С подсказкой' : 'Без подсказки') + '</span>' +
        '</span>' +
      '</div>';
    }

    content += '<article class="card lib-card lib-thought-full">' + textHtml(t.text) + '</article>' +
    '<p class="lib-dates">Создано ' + esc(fmtDateTime(t.createdAt)) + (t.updatedAt !== t.createdAt ? ' · Изменено ' + esc(fmtDateTime(t.updatedAt)) : '') + '</p>';

    if (!trashed) {
      content += '<div class="lib-actions-row">' +
        '<button type="button" class="primary lib-primary-btn lib-primary-block" onclick="go(\'' + attr(editRoute) + '\')">' + icon('edit') + '<span>Редактировать</span></button>' +
      '</div>';
    }

    // Conditions section
    content += '<section class="card lib-card-section lib-section">' +
      '<div class="lib-section-head">' +
        '<h2 class="lib-section-title">' + icon('tune') + '<span>Условия</span></h2>' +
        (!trashed ? '<button type="button" class="text-button lib-text-btn lib-section-action" onclick="go(\'' + attr(condLink) + '\')">' + (conditions.length ? 'Изменить' : 'Добавить') + '</button>' : '') +
      '</div>';
    if (conditions.length) {
      content += '<div class="lib-cond-list">' + conditions.map(function (c) {
        return '<div class="lib-cond-item"><span class="lib-cond-item-label">' + esc(scaleLabel(c.scale)) + '</span><span class="lib-cond-range-pill">' + esc(c.from) + '–' + esc(c.to) + '</span></div>';
      }).join('') + '</div>' + fitHtml(conditions);
    } else {
      content += '<p class="lib-section-note" style="margin-top:0">' + (trashed
        ? 'Условий нет — после восстановления мысль будет в «Без подсказки».'
        : 'Условия не заданы. Мысль остаётся в библиотеке и поиске, но не появляется в подборе.') + '</p>';
    }
    content += '</section>';

    if (t.link) content += linkedEntryCardHtml(t.link);

    content += helpedSectionHtml(t, events);

    if (!trashed) {
      content += '<div class="lib-danger-row"><button type="button" class="text-button lib-text-btn lib-danger-text" onclick="libAskDelete(\'' + attr(id) + '\', \'' + attr(from) + '\')">' + icon('delete_outline') + '<span>В корзину</span></button></div>';
    }

    return '<div class="screen lib-screen">' + '<style>' + LIB_CSS + '</style>' + topbar +
      '<main class="page lib-page lib-detail-page">' + content + '</main>' +
      '<div id="lib-modal-root"></div></div>';
  }

  function missingThoughtHtml() {
    return '<div class="screen lib-screen"><style>' + LIB_CSS + '</style>' +
      '<header class="topbar lib-topbar"><div class="lib-topbar-left">' +
        '<button type="button" class="icon lib-icon-btn" aria-label="Назад" onclick="libBack(\'library\')">' + icon('arrow_back') + '</button>' +
        '<h1 class="lib-title">Мысль</h1>' +
      '</div></header>' +
      '<main class="page lib-page"><div class="lib-empty">' +
        '<div class="lib-empty-icon">' + icon('search_off') + '</div>' +
        '<h2 class="lib-empty-title">Мысль не найдена</h2>' +
        '<p class="lib-empty-text">Возможно, ссылка устарела или запись уже недоступна. Вернись в библиотеку, чтобы выбрать другую мысль.</p>' +
        '<div class="lib-empty-actions"><button type="button" class="primary lib-primary-btn" onclick="go(\'library\')">В библиотеку</button></div>' +
      '</div></main><div id="lib-modal-root"></div></div>';
  }

  function linkOptionContentHtml(target) {
    const isDraft = target === 'draft';
    const link = isDraft ? state.draft.link : (state.editDraft ? state.editDraft.link : null);
    const entry = link ? entryById(link) : null;
    let summary;
    if (link && entry) {
      summary = '<div class="lib-linked-mini">' +
        '<div class="lib-linked-mini-body">' +
          '<div class="lib-linked-mini-date">' + esc(fmtDateTimeCap(entry.at)) + '</div>' +
          '<div class="lib-linked-mini-note">' + esc(sliceText(flatText(entry.note), 90) || 'Без заметки') + '</div>' +
        '</div>' +
        '<button type="button" class="icon lib-icon-btn lib-sm" aria-label="Убрать связь с записью" onclick="libUnlink(\'' + attr(target) + '\')">' + icon('close') + '</button>' +
      '</div>';
    } else if (link) {
      summary = '<div class="lib-linked-mini">' +
        '<div class="lib-linked-mini-body">' +
          '<div class="lib-linked-mini-date">Запись недоступна</div>' +
          '<div class="lib-linked-mini-note">Ссылка сохранена, но запись не найдена.</div>' +
        '</div>' +
        '<button type="button" class="icon lib-icon-btn lib-sm" aria-label="Убрать связь с записью" onclick="libUnlink(\'' + attr(target) + '\')">' + icon('close') + '</button>' +
      '</div>';
    } else {
      summary = '';
    }
    return '<div class="lib-option-head">' +
      '<div class="lib-option-lead">' + icon('link') +
        '<div class="lib-option-body"><div class="lib-option-title">Связанная запись</div>' +
        '<div class="lib-option-sub">' + (link ? 'Можно изменить или убрать связь.' : 'Необязательно. Не влияет на подбор.') + '</div></div>' +
      '</div>' +
      '<button type="button" class="text-button lib-text-btn lib-option-action" onclick="libOpenEntryPicker(\'' + attr(target) + '\')">' + (link ? 'Изменить' : 'Выбрать') + '</button>' +
    '</div>' + summary;
  }

  function refreshLinkSection(target) {
    const el = document.getElementById('lib-link-section');
    if (!el || el.getAttribute('data-target') !== target) return;
    el.innerHTML = linkOptionContentHtml(target);
  }

  function editScreenHtml(t, from) {
    const id = t.id;
    const d = state.editDraft;
    const backLabel = 'Назад к мысли';
    return '<div class="screen lib-screen"><style>' + LIB_CSS + '</style>' +
      '<header class="topbar lib-topbar"><div class="lib-topbar-left">' +
        '<button type="button" class="icon lib-icon-btn" aria-label="' + backLabel + '" onclick="libEditBack(\'' + attr(id) + '\', \'' + attr(from) + '\')">' + icon('arrow_back') + '</button>' +
        '<h1 class="lib-title">Изменить мысль</h1>' +
      '</div></header>' +
      '<main class="page lib-page">' +
        '<p class="lib-page-intro">Условия и история «Мне помогло» сохранятся.</p>' +
        '<label class="lib-field-label" for="lib-thought-text">Текст мысли</label>' +
        '<textarea id="lib-thought-text" class="lib-textarea" rows="7" placeholder="Что помогает тебе в трудный момент?" oninput="libEditText(this.value); libAutoGrow(this)">' + esc(d.text) + '</textarea>' +
        '<div id="lib-form-error" class="lib-error" role="alert" hidden></div>' +
        '<section class="card lib-options-card"><div class="lib-option-block" id="lib-link-section" data-target="edit">' + linkOptionContentHtml('edit') + '</div></section>' +
        '<div class="lib-form-actions"><button type="button" class="primary lib-primary-btn lib-primary-block" onclick="libSaveEdit(\'' + attr(id) + '\', \'' + attr(from) + '\')">' + icon('save') + '<span>Сохранить изменения</span></button></div>' +
        '<div class="lib-form-secondary"><button type="button" class="text-button lib-text-btn" onclick="libEditBack(\'' + attr(id) + '\', \'' + attr(from) + '\')">Отмена</button></div>' +
      '</main><div id="lib-modal-root"></div></div>';
  }

  /* ------------------------------------------------------------------ */
  /* New thought screen                                                  */
  /* ------------------------------------------------------------------ */

  function newScreenHtml() {
    const d = state.draft;
    const hasConds = d.conditions.length > 0;
    const condSub = hasConds ? 'Будут показаны, когда совпадут все условия.' : 'Необязательно. Без условий мысль останется в библиотеке.';
    return '<div class="screen lib-screen"><style>' + LIB_CSS + '</style>' +
      '<header class="topbar lib-topbar"><div class="lib-topbar-left">' +
        '<button type="button" class="icon lib-icon-btn" aria-label="Назад" onclick="libNewBack()">' + icon('arrow_back') + '</button>' +
        '<h1 class="lib-title">Новая мысль</h1>' +
      '</div></header>' +
      '<main class="page lib-page">' +
        '<p class="lib-page-intro">Своими словами. Заголовок, категории и оценки не нужны.</p>' +
        '<label class="lib-field-label" for="lib-thought-text">Мысль</label>' +
        '<textarea id="lib-thought-text" class="lib-textarea" rows="7" placeholder="Что помогает тебе в трудный момент?" oninput="libDraftText(this.value); libAutoGrow(this)">' + esc(d.text) + '</textarea>' +
        '<div id="lib-form-error" class="lib-error" role="alert" hidden></div>' +
        '<section class="card lib-options-card" aria-label="Дополнительно">' +
          '<div class="lib-option-block">' +
            '<div class="lib-option-head">' +
              '<div class="lib-option-lead">' + icon('tune') +
                '<div class="lib-option-body"><div class="lib-option-title">Условия подсказки</div><div class="lib-option-sub">' + condSub + '</div></div>' +
              '</div>' +
              '<button type="button" class="text-button lib-text-btn lib-option-action" onclick="go(\'conditions/new?from=new\')">' + (hasConds ? 'Изменить' : 'Настроить') + '</button>' +
            '</div>' +
            (hasConds ? '<div class="lib-option-chips">' + conditionChipsHtml(d.conditions) + '</div>' : '') +
          '</div>' +
          '<div class="lib-divider"></div>' +
          '<div class="lib-option-block" id="lib-link-section" data-target="draft">' + linkOptionContentHtml('draft') + '</div>' +
        '</section>' +
        '<div class="lib-form-actions"><button type="button" class="primary lib-primary-btn lib-primary-block" onclick="libSaveNew()">' + icon('save') + '<span>Сохранить мысль</span></button></div>' +
      '</main><div id="lib-modal-root"></div></div>';
  }

  function entryPickerSheetHtml(target) {
    const entries = ENTRIES.slice().sort(function (a, b) { return new Date(b.at) - new Date(a.at); });
    const rows = entries.map(function (e) {
      return '<button type="button" class="lib-entry-option" onclick="libPickEntry(\'' + attr(e.id) + '\')">' +
        '<span class="lib-entry-option-top"><span class="lib-entry-option-date">' + esc(fmtDateTimeCap(e.at)) + '</span></span>' +
        '<span class="lib-entry-option-note">' + esc(sliceText(flatText(e.note), 110) || 'Без заметки') + '</span>' +
        '<span class="lib-entry-values">' + entryValuesChips(e) + '</span>' +
      '</button>';
    }).join('');
    return '<div class="lib-sheet-head"><h2 class="lib-sheet-title" id="lib-sheet-title">Связать с записью</h2>' +
      '<button type="button" class="icon lib-icon-btn" aria-label="Закрыть" onclick="libCloseModal()">' + icon('close') + '</button></div>' +
      '<p class="lib-sheet-sub">Ссылка не влияет на подбор и сохранится, даже если запись удалить.</p>' +
      (entries.length ? '<div class="lib-sheet-list">' + rows + '</div>' : '<p class="lib-sheet-empty">Записей пока нет.</p>');
  }

  /* ------------------------------------------------------------------ */
  /* Conditions editor                                                   */
  /* ------------------------------------------------------------------ */

  function conditionRowHtml(c, index) {
    const label = scaleLabel(c.scale);
    const presets = PRESETS.map(function (p) {
      const active = c.from === p.from && c.to === p.to;
      return '<button type="button" class="chip lib-preset ' + (active ? 'active' : '') + '" data-from="' + p.from + '" data-to="' + p.to + '" aria-pressed="' + (active ? 'true' : 'false') + '" onclick="libCondPreset(' + index + ',' + p.from + ',' + p.to + ')">' +
        '<span class="lib-preset-label">' + esc(presetLabel(p, c.scale)) + '</span>' +
        '<span class="lib-preset-range">' + p.from + '–' + p.to + '</span></button>';
    }).join('');
    const fill = c.from * 10, hi = c.to * 10;
    return '<div class="card lib-cond-row" data-cond-row="' + index + '">' +
      '<div class="lib-cond-head">' +
        '<div class="lib-cond-head-main">' +
          '<div class="lib-cond-name">' + esc(label) + '</div>' +
          '<div class="lib-cond-range-text" data-range-text aria-live="polite">от ' + esc(c.from) + ' до ' + esc(c.to) + '</div>' +
        '</div>' +
        '<button type="button" class="icon lib-icon-btn lib-sm" aria-label="Убрать условие «' + attr(label) + '»" onclick="libCondRemove(' + index + ')">' + icon('close') + '</button>' +
      '</div>' +
      '<div class="lib-presets" role="group" aria-label="Пресеты для шкалы «' + attr(label) + '»">' + presets + '</div>' +
      '<div class="lib-range">' +
        '<div class="lib-range-track"><div class="lib-range-fill" data-range-fill style="--lo:' + fill + '%;--hi:' + hi + '%"></div></div>' +
        '<input type="range" min="0" max="10" step="1" value="' + c.from + '" data-edge="lo" aria-label="' + attr(label) + ': нижняя граница" oninput="libCondRange(' + index + ', \'lo\', this.value)">' +
        '<input type="range" min="0" max="10" step="1" value="' + c.to + '" data-edge="hi" aria-label="' + attr(label) + ': верхняя граница" oninput="libCondRange(' + index + ', \'hi\', this.value)">' +
      '</div>' +
      '<div class="lib-range-scale" aria-hidden="true"><span>0</span><span>5</span><span>10</span></div>' +
    '</div>';
  }

  function scalePickerHtml() {
    const d = state.condDraft;
    const used = {};
    d.working.forEach(function (c) { used[c.scale] = true; });
    const available = SCALES.filter(function (s) { return !used[s.id]; });
    if (!available.length) return '';
    return '<div class="card lib-scale-picker">' +
      '<div class="lib-scale-picker-head"><h2 class="lib-scale-picker-title">Добавить шкалу</h2>' +
        '<button type="button" class="icon lib-icon-btn lib-sm" aria-label="Скрыть выбор шкалы" onclick="libCondToggleScalePicker()">' + icon('close') + '</button></div>' +
      '<div class="lib-scale-grid">' + available.map(function (s) {
        return '<button type="button" class="lib-scale-btn" onclick="libCondAdd(\'' + attr(s.id) + '\')"><span>' + esc(s.label) + '</span>' + icon('add', 'sm') + '</button>';
      }).join('') + '</div>' +
    '</div>';
  }

  function substitutionNoticeHtml() {
    const d = state.condDraft;
    if (!d || !d.substitutedEntryId) return '';
    const e = entryById(d.substitutedEntryId);
    const skipped = (d.skippedScales || []);
    let when = 'записи';
    if (e) {
      const dLabel = fmtDate(e.at);
      when = dLabel === 'сегодня' ? 'сегодняшней записи' : dLabel === 'вчера' ? 'вчерашней записи' : 'записи от ' + dLabel;
    }
    let text = 'Диапазоны из ' + when + ' (±1). Это снимок, а не связь с записью.';
    if (skipped.length === 1) text += ' Шкала «' + skipped[0] + '» не указана — условие не добавлено.';
    else if (skipped.length > 1) text += ' Не указаны шкалы: ' + skipped.join(', ') + ' — условия не добавлены.';
    return '<div class="lib-notice" role="status">' + icon('info') +
      '<div class="lib-notice-body"><div>' + esc(text) + '</div>' +
        (d.previousBeforeSub !== null ? '<button type="button" class="text-button lib-text-btn" onclick="libCondUndoSubstitute()">' + icon('undo') + '<span>Вернуть прежние</span></button>' : '') +
      '</div></div>';
  }

  function sourceCardHtml() {
    const latest = latestEntry();
    if (!latest) {
      return '<section class="card lib-source-card"><div class="lib-source-head">' + icon('calendar') +
        '<div><h2 class="lib-source-title">Взять из записи</h2><p class="lib-source-note">Записей пока нет. Диапазоны можно настроить вручную или пресетами.</p></div></div></section>';
    }
    return '<section class="card lib-source-card">' +
      '<div class="lib-source-head">' + icon('calendar') +
        '<div class="lib-option-body"><h2 class="lib-source-title">Взять из записи</h2>' +
          '<p class="lib-source-note" style="margin-top:3px">Оценки записи с запасом ±1. Ссылка на мысль не изменится.</p></div>' +
      '</div>' +
      '<div class="lib-source-latest">' +
        '<div class="lib-source-latest-head"><span class="lib-source-date">' + esc(fmtDateTimeCap(latest.at)) + '</span></div>' +
        '<div class="lib-entry-values">' + entryValuesChips(latest) + '</div>' +
        '<div class="lib-source-actions">' +
          '<button type="button" class="text-button lib-text-btn" onclick="libCondApplyEntry(\'' + attr(latest.id) + '\')">' + icon('schedule') + '<span>Из последней записи</span></button>' +
          '<button type="button" class="text-button lib-text-btn" onclick="libCondOpenEntryPicker()">' + icon('history') + '<span>Другая запись</span></button>' +
        '</div>' +
      '</div>' +
    '</section>';
  }

  function conditionsContentHtml() {
    const d = state.condDraft;
    const working = d.working;
    const targetNew = d.targetId === 'new';
    let html = '';
    if (!working.length) {
      html += '<div class="card lib-cond-empty">' +
        '<div class="lib-cond-empty-icon">' + icon('tune') + '</div>' +
        '<h2 class="lib-cond-empty-title">Условий пока нет</h2>' +
        '<p class="lib-cond-empty-text">' + (targetNew
          ? 'Мысль можно сохранить и без них — тогда она останется в «Без подсказки».'
          : 'Мысль останется в «Без подсказки». Условия можно добавить позже.') + '</p>' +
      '</div>';
    } else {
      html += '<div class="lib-cond-list">' + working.map(conditionRowHtml).join('') + '</div>';
    }
    const usedCount = working.length;
    if (d.scalePickerOpen) {
      html += scalePickerHtml();
      if (usedCount >= SCALES.length) html += '<p class="lib-section-note">Все шкалы уже добавлены.</p>';
    } else if (usedCount < SCALES.length) {
      html += '<button type="button" class="lib-add-cond-btn" onclick="libCondToggleScalePicker()">' + icon('add') + '<span>Добавить условие</span></button>';
    } else {
      html += '<p class="lib-section-note">Все шкалы уже добавлены.</p>';
    }
    html += substitutionNoticeHtml();
    if (working.length) html += '<div style="margin-top:12px">' + fitHtml(working, 'lib-cond-live-fit') + '</div>';
    html += '<div style="margin-top:14px">' + sourceCardHtml() + '</div>';
    return html;
  }

  function saveButtonLabel() {
    return state.condDraft && state.condDraft.working.length ? 'Сохранить условия' : 'Сохранить без условий';
  }

  function refreshCondContent() {
    const el = document.getElementById('lib-cond-content');
    if (el) el.innerHTML = conditionsContentHtml();
    const btn = document.getElementById('lib-cond-save-btn');
    if (btn) btn.textContent = saveButtonLabel();
  }

  function updateCondLiveFit() {
    const d = state.condDraft;
    const el = document.getElementById('lib-cond-live-fit');
    if (!d) return;
    if (!el) return;
    if (!d.working.length) { el.parentNode.removeChild(el); return; }
    const fit = fitConditions(d.working);
    const good = fit.exact;
    el.className = 'lib-fit ' + (good ? 'is-ok' : 'is-miss');
    el.innerHTML = icon(good ? 'check' : 'info', 'sm') + '<span>' + esc(fitText(d.working)) + '</span>';
  }

  function syncConditionRow(index) {
    const d = state.condDraft;
    if (!d || !d.working[index]) return;
    const c = d.working[index];
    const row = document.querySelector('[data-cond-row="' + index + '"]');
    if (!row) return;
    const rangeText = row.querySelector('[data-range-text]');
    if (rangeText) rangeText.textContent = 'от ' + c.from + ' до ' + c.to;
    const fill = row.querySelector('[data-range-fill]');
    if (fill) { fill.style.setProperty('--lo', (c.from * 10) + '%'); fill.style.setProperty('--hi', (c.to * 10) + '%'); }
    const lo = row.querySelector('input[data-edge="lo"]');
    const hi = row.querySelector('input[data-edge="hi"]');
    if (lo) { lo.value = c.from; lo.style.zIndex = c.from >= c.to ? '6' : '4'; }
    if (hi) { hi.value = c.to; hi.style.zIndex = '5'; }
    const presets = row.querySelectorAll('.lib-preset');
    for (let i = 0; i < presets.length; i++) {
      const active = Number(presets[i].getAttribute('data-from')) === c.from && Number(presets[i].getAttribute('data-to')) === c.to;
      presets[i].classList.toggle('active', active);
      presets[i].setAttribute('aria-pressed', active ? 'true' : 'false');
    }
    updateCondLiveFit();
  }

  function condEntryOptionHtml(e, showLatest) {
    return '<button type="button" class="lib-entry-option" onclick="libCondApplyEntry(\'' + attr(e.id) + '\')">' +
      '<span class="lib-entry-option-top"><span class="lib-entry-option-date">' + esc(fmtDateTimeCap(e.at)) + '</span>' +
        (showLatest ? '<span class="lib-status-chip">' + icon('check', 'xs') + '<span>Последняя</span></span>' : '') +
      '</span>' +
      '<span class="lib-entry-option-note">' + esc(sliceText(flatText(e.note), 110) || 'Без заметки') + '</span>' +
      '<span class="lib-entry-values">' + entryValuesChips(e) + '</span>' +
    '</button>';
  }

  function conditionsScreenHtml() {
    const d = state.condDraft;
    const targetThought = d.targetId !== 'new' ? findThought(d.targetId) : null;
    const previewText = targetThought ? targetThought.text : state.draft.text;
    const previewLabel = targetThought ? 'Мысль' : 'Новая мысль';
    const latest = latestEntry();
    const context = previewText && previewText.trim()
      ? '<div class="card lib-context-card"><div class="lib-context-label">' + esc(previewLabel) + '</div><div class="lib-context-text">' + esc(sliceText(flatText(previewText), 145)) + '</div></div>'
      : '';
    return '<div class="screen lib-screen"><style>' + LIB_CSS + '</style>' +
      '<header class="topbar lib-topbar"><div class="lib-topbar-left">' +
        '<button type="button" class="icon lib-icon-btn" aria-label="Назад без сохранения" onclick="libCondCancel()">' + icon('arrow_back') + '</button>' +
        '<h1 class="lib-title">Условия</h1>' +
      '</div></header>' +
      '<main class="page lib-page lib-cond-page">' +
        '<p class="lib-page-intro">Мысль появится в подборе, когда совпадут все условия последней записи.</p>' +
        context +
        '<div id="lib-cond-content">' + conditionsContentHtml() + '</div>' +
        '<div class="lib-sticky-actions">' +
          '<button type="button" class="text-button lib-text-btn" onclick="libCondCancel()">Отмена</button>' +
          '<button type="button" id="lib-cond-save-btn" class="primary lib-primary-btn" onclick="libCondSave()">' + saveButtonLabel() + '</button>' +
        '</div>' +
      '</main><div id="lib-modal-root"></div></div>';
  }

  /* ------------------------------------------------------------------ */
  /* Library, search, trash screens                                      */
  /* ------------------------------------------------------------------ */

  function tabButtonHtml(tab, label, count) {
    const active = state.activeTab === tab;
    return '<button type="button" role="tab" id="lib-tab-' + tab + '" aria-selected="' + (active ? 'true' : 'false') + '" aria-controls="lib-list" class="lib-tab ' + (active ? 'active' : '') + '" onclick="libSetTab(\'' + tab + '\')">' +
      '<span>' + label + '</span><span class="lib-tab-count">' + count + '</span></button>';
  }

  function tabsHtml() {
    const assigned = activeThoughts().filter(function (t) { return t.conditions.length > 0; }).length;
    const unassigned = activeThoughts().filter(function (t) { return t.conditions.length === 0; }).length;
    return '<div class="lib-tabs" role="tablist" aria-label="Мысли с подсказкой и без">' +
      tabButtonHtml('assigned', 'С подсказкой', assigned) +
      tabButtonHtml('unassigned', 'Без подсказки', unassigned) +
    '</div>';
  }

  function emptyTabHtml() {
    const active = activeThoughts();
    if (!active.length) {
      return '<div class="lib-empty">' +
        '<div class="lib-empty-icon">' + icon('lightbulb_outline') + '</div>' +
        '<h2 class="lib-empty-title">Пока нет мыслей</h2>' +
        '<p class="lib-empty-text">Запиши то, что помогает тебе в трудный момент. Это можно сделать в пару строк — без заголовка и категорий.</p>' +
        '<div class="lib-empty-actions"><button type="button" class="primary lib-primary-btn" onclick="libNewFromLibrary()">' + icon('add') + '<span>Создать мысль</span></button></div>' +
      '</div>';
    }
    if (state.activeTab === 'assigned') {
      return '<div class="lib-empty">' +
        '<div class="lib-empty-icon">' + icon('tune') + '</div>' +
        '<h2 class="lib-empty-title">Нет мыслей с подсказкой</h2>' +
        '<p class="lib-empty-text">Добавь условия к мысли, чтобы она появлялась, когда последняя запись подходит по всем шкалам.</p>' +
        '<div class="lib-empty-actions">' +
          '<button type="button" class="lib-secondary-btn" onclick="libSetTab(\'unassigned\')">Перейти к мыслям без подсказки</button>' +
          '<button type="button" class="text-button lib-text-btn" onclick="libNewFromLibrary()">' + icon('add') + '<span>Создать мысль</span></button>' +
        '</div>' +
      '</div>';
    }
    return '<div class="lib-empty">' +
      '<div class="lib-empty-icon">' + icon('notes') + '</div>' +
      '<h2 class="lib-empty-title">Здесь пока пусто</h2>' +
      '<p class="lib-empty-text">Все мысли уже с условиями. Можно снять условия у мысли или создать новую без подсказки.</p>' +
      '<div class="lib-empty-actions">' +
        '<button type="button" class="lib-secondary-btn" onclick="libSetTab(\'assigned\')">К мыслям с подсказкой</button>' +
        '<button type="button" class="text-button lib-text-btn" onclick="libNewFromLibrary()">' + icon('add') + '<span>Создать мысль</span></button>' +
      '</div>' +
    '</div>';
  }

  function libraryListHtml() {
    const items = activeThoughts().filter(function (t) {
      return state.activeTab === 'assigned' ? t.conditions.length > 0 : t.conditions.length === 0;
    }).sort(byUpdatedDesc);
    if (!items.length) return emptyTabHtml();
    return items.map(function (t) {
      const html = insightCardHtml(t, { from: 'library' });
      return state.highlightId === t.id ? html.replace('class="card lib-thought-card"', 'class="card lib-thought-card lib-flash"') : html;
    }).join('');
  }

  function libraryScreenHtml() {
    const draftLabel = hasDraft() ? 'Продолжить' : 'Новая мысль';
    const newAria = hasDraft() ? ' aria-label="Продолжить черновик"' : '';
    const trashCount = trashedThoughts().length;
    return '<div class="screen lib-screen lib-root"><style>' + LIB_CSS + '</style>' +
      '<header class="topbar lib-topbar">' +
        '<div class="lib-topbar-left"><h1 class="lib-title">Личные инсайты</h1></div>' +
        '<div class="lib-topbar-actions">' +
          '<button type="button" class="icon lib-icon-btn" aria-label="Поиск по мыслям" onclick="libOpenSearch()">' + icon('search') + '</button>' +
          '<button type="button" class="icon lib-icon-btn lib-trash-btn" aria-label="Корзина' + (trashCount ? ', мыслей: ' + trashCount : '') + '" onclick="libOpenTrash()">' + icon('delete_outline') +
            (trashCount ? '<span class="lib-badge" aria-hidden="true">' + trashCount + '</span>' : '') +
          '</button>' +
        '</div>' +
      '</header>' +
      '<main class="page lib-page lib-library-page">' +
        '<div class="lib-header-actions">' +
          '<button type="button" class="primary lib-primary-btn" onclick="libNewFromLibrary()"' + newAria + '>' + icon(hasDraft() ? 'edit_note' : 'add') + '<span>' + draftLabel + '</span></button>' +
          '<button type="button" class="lib-matches-btn" onclick="go(\'matches\')">' + icon('lightbulb_outline') + '<span>Подборка</span></button>' +
        '</div>' +
        '<div id="lib-tabs-wrap">' + tabsHtml() + '</div>' +
        '<div id="lib-list" class="lib-list lib-swipe" role="tabpanel" aria-labelledby="lib-tab-' + attr(state.activeTab) + '" ' +
          'onpointerdown="libPointerDown(event)" onpointerup="libPointerUp(event)" onpointercancel="libPointerCancel(event)">' + libraryListHtml() + '</div>' +
      '</main><div id="lib-modal-root"></div></div>';
  }

  function searchResultsHtml() {
    const raw = state.searchQuery;
    const q = normText(raw);
    if (raw === '' || raw == null) {
      return '<div class="lib-empty lib-search-empty">' +
        '<div class="lib-empty-icon">' + icon('search') + '</div>' +
        '<h2 class="lib-empty-title">Поиск по мыслям</h2>' +
        '<p class="lib-empty-text">Найди фразу из любой мысли. Поиск смотрит обе вкладки, а удалённые мысли не показывает.</p>' +
        '<button type="button" class="lib-example-chip" onclick="libSearchExample(\'одно\')">Попробовать «одно»</button>' +
      '</div>';
    }
    if (!q) {
      return '<div class="lib-empty"><div class="lib-empty-icon">' + icon('search') + '</div>' +
        '<h2 class="lib-empty-title">Введи слово для поиска</h2>' +
        '<p class="lib-empty-text">Достаточно одного слова или короткой фразы из мысли.</p></div>';
    }
    const matches = activeThoughts().filter(function (t) { return normText(t.text).indexOf(q) >= 0; }).sort(byUpdatedDesc);
    if (!matches.length) {
      return '<div class="lib-empty">' +
        '<div class="lib-empty-icon">' + icon('search_off') + '</div>' +
        '<h2 class="lib-empty-title">Ничего не нашлось</h2>' +
        '<p class="lib-empty-text">Попробуй другое слово или более короткий фрагмент. Удалённые мысли в поиск не попадают.</p>' +
        '<div class="lib-empty-actions"><button type="button" class="primary lib-primary-btn" onclick="libClearSearch()">Очистить поиск</button></div>' +
      '</div>';
    }
    return '<div class="lib-search-count" role="status">Найдено: ' + matches.length + '</div>' +
      matches.map(function (t) { return insightCardHtml(t, { from: 'search', showStatus: true, query: q }); }).join('');
  }

  function searchScreenHtml() {
    return '<div class="screen lib-screen"><style>' + LIB_CSS + '</style>' +
      '<header class="topbar lib-topbar"><div class="lib-topbar-left">' +
        '<button type="button" class="icon lib-icon-btn" aria-label="Назад в библиотеку" onclick="libBack(\'library\')">' + icon('arrow_back') + '</button>' +
        '<h1 class="lib-title">Поиск</h1>' +
      '</div></header>' +
      '<main class="page lib-page lib-search-page">' +
        '<div class="lib-search-field">' + icon('search') +
          '<input id="lib-search-input" type="search" value="' + attr(state.searchQuery) + '" placeholder="Слово или фраза из мысли" aria-label="Поиск по мыслям" autocomplete="off" enterkeyhint="search" oninput="libSearchInput(this.value)">' +
          '<button type="button" id="lib-search-clear" class="icon lib-icon-btn lib-search-clear" aria-label="Очистить поиск" onclick="libClearSearch()" style="' + (state.searchQuery ? '' : 'visibility:hidden;') + '">' + icon('close') + '</button>' +
        '</div>' +
        '<div id="lib-search-results" class="lib-search-results" aria-live="polite">' + searchResultsHtml() + '</div>' +
      '</main><div id="lib-modal-root"></div></div>';
  }

  function trashScreenHtml() {
    const items = trashedThoughts().sort(function (a, b) { return new Date(b.trashedAt) - new Date(a.trashedAt); });
    let body;
    if (!items.length) {
      body = '<div class="lib-empty">' +
        '<div class="lib-empty-icon">' + icon('inbox') + '</div>' +
        '<h2 class="lib-empty-title">В корзине пусто</h2>' +
        '<p class="lib-empty-text">Сюда попадают удалённые мысли. Их можно восстановить вместе с условиями и историей «Мне помогло».</p>' +
        '<div class="lib-empty-actions"><button type="button" class="primary lib-primary-btn" onclick="go(\'library\')">В библиотеку</button></div>' +
      '</div>';
    } else {
      body = '<p class="lib-page-intro">Удалённые мысли не участвуют в подборе и поиске. Открой мысль, чтобы восстановить её.</p>' +
        '<div class="lib-list">' + items.map(trashCardHtml).join('') + '</div>';
    }
    return '<div class="screen lib-screen"><style>' + LIB_CSS + '</style>' +
      '<header class="topbar lib-topbar"><div class="lib-topbar-left">' +
        '<button type="button" class="icon lib-icon-btn" aria-label="Назад" onclick="libBack(\'settings\')">' + icon('arrow_back') + '</button>' +
        '<h1 class="lib-title">Корзина</h1>' +
      '</div></header>' +
      '<main class="page lib-page lib-trash-page">' + body + '</main>' +
      '<div id="lib-modal-root"></div></div>';
  }

  /* ------------------------------------------------------------------ */
  /* Route entry point                                                   */
  /* ------------------------------------------------------------------ */

  function library(route) {
    syncGlobalOnce();
    const parsed = parseRoute(route);
    state.currentRoute = parsed.raw;
    state.entryPickerTarget = null;
    const head = parsed.parts[0] || 'library';
    let html;
    if (head === 'library' || head === '') {
      if (parsed.params.tab === 'assigned' || parsed.params.tab === 'unassigned') state.activeTab = parsed.params.tab;
      html = libraryScreenHtml();
    } else if (head === 'new') {
      html = newScreenHtml();
    } else if (head === 'detail') {
      const id = parsed.parts[1] || '';
      const t = findThought(id);
      const from = cleanFrom(parsed.params.from);
      if (!t) {
        html = missingThoughtHtml();
      } else if (parsed.params.edit === '1' && !t.trashedAt) {
        if (!state.editDraft || state.editDraft.id !== t.id) {
          state.editDraft = { id: t.id, text: t.text, link: t.link || null };
        }
        html = editScreenHtml(t, from);
      } else {
        if (state.editDraft && state.editDraft.id === t.id) state.editDraft = null;
        html = thoughtDetailHtml(t, from);
      }
    } else if (head === 'conditions') {
      const targetId = parsed.parts[1] || 'new';
      const fromRaw = parsed.params.from || (targetId === 'new' ? 'new' : 'library');
      const from = (fromRaw === 'detail' || fromRaw === 'new' || fromRaw === 'search' || fromRaw === 'library') ? fromRaw : 'library';
      const back = cleanBack(parsed.params.back);
      if (targetId !== 'new' && !findThought(targetId)) {
        html = missingThoughtHtml();
      } else {
        const token = targetId + '|' + from + '|' + back;
        if (!state.condDraft || state.condDraft.token !== token) {
          const source = targetId === 'new' ? state.draft.conditions : findThought(targetId).conditions;
          state.condDraft = {
            token: token,
            targetId: targetId,
            from: from,
            back: back,
            working: cloneConds(source),
            original: cloneConds(source),
            previousBeforeSub: null,
            substitutedEntryId: null,
            skippedScales: [],
            scalePickerOpen: false
          };
        }
        html = conditionsScreenHtml();
      }
    } else if (head === 'search') {
      if (Object.prototype.hasOwnProperty.call(parsed.params, 'q')) state.searchQuery = parsed.params.q || '';
      html = searchScreenHtml();
    } else if (head === 'trash') {
      html = trashScreenHtml();
    } else {
      html = libraryScreenHtml();
    }
    scheduleAfterRender(parsed, head);
    return html;
  }

  function scheduleAfterRender(parsed, head) {
    if (state.renderTimer) clearTimeout(state.renderTimer);
    state.renderTimer = setTimeout(function () {
      state.renderTimer = null;
      const screen = document.querySelector('.lib-screen');
      if (!screen) return;
      // Textarea auto-size on form screens.
      const textarea = document.getElementById('lib-thought-text');
      if (textarea && (head === 'new' || (head === 'detail' && parsed.params.edit === '1'))) autoGrow(textarea);
      // Search focus when opened via the search icon.
      if (head === 'search' && state.focusSearch) {
        state.focusSearch = false;
        const input = document.getElementById('lib-search-input');
        if (input) { try { input.focus({ preventScroll: true }); } catch (_) { input.focus(); } }
      }
      // Restore library scroll after returning from a thought.
      if (head === 'library' && state.restoreScrollTop != null) {
        const page = screen.querySelector('.lib-page');
        if (page) page.scrollTop = state.restoreScrollTop;
        state.restoreScrollTop = null;
      }
      // Bring a restored/updated thought into view.
      if (head === 'library' && state.highlightId) {
        const card = screen.querySelector('[data-insight-id="' + state.highlightId.replace(/"/g, '\\"') + '"]');
        if (card && typeof card.scrollIntoView === 'function') {
          try { card.scrollIntoView({ block: 'center' }); } catch (_) { /* ignore */ }
        }
        state.highlightId = null;
      }
    }, 0);
  }

  /* ------------------------------------------------------------------ */
  /* Global handlers (inline onclick / oninput)                          */
  /* ------------------------------------------------------------------ */

  function libBack(fallback) {
    const prev = state.prevRoute || '';
    const root = rootRouteOf(prev);
    const allowed = { feed: 1, summary: 1, settings: 1, library: 1, matches: 1, search: 1, trash: 1, entry: 1 };
    if (prev && prev !== state.currentRoute && allowed[root]) {
      goRoute(prev);
      return;
    }
    goRoute(fallback || 'library');
  }

  function libDetailBack(from) {
    if (from === 'search') { goRoute('search'); return; }
    if (from === 'trash') { goRoute('trash'); return; }
    if (from === 'library') { goRoute('library'); return; }
    if (from === 'feed' || from === 'matches' || from === 'summary' || from === 'settings') { goRoute(from); return; }
    libBack('library');
  }

  function libSetTab(tab) {
    if (tab !== 'assigned' && tab !== 'unassigned') return;
    if (state.activeTab === tab) return;
    state.activeTab = tab;
    const tabs = document.getElementById('lib-tabs-wrap');
    if (tabs) tabs.innerHTML = tabsHtml();
    const list = document.getElementById('lib-list');
    if (list) {
      list.innerHTML = libraryListHtml();
      list.setAttribute('aria-labelledby', 'lib-tab-' + tab);
    }
  }

  function libPointerDown(event) {
    if (event.pointerType === 'mouse' && event.button !== 0) return;
    if (event.target && event.target.closest && event.target.closest('button')) {
      // Allow dragging from a card body; buttons handle their own taps.
      if (event.target.closest('.lib-card-main') == null) { state.swipe = null; return; }
    }
    state.swipe = { x: event.clientX, y: event.clientY, id: event.pointerId };
  }

  function libPointerUp(event) {
    const s = state.swipe;
    state.swipe = null;
    if (!s || s.id !== event.pointerId) return;
    const dx = event.clientX - s.x;
    const dy = event.clientY - s.y;
    if (Math.abs(dx) < 56 || Math.abs(dx) < Math.abs(dy) * 1.4) return;
    state.justSwiped = Date.now();
    if (dx < 0 && state.activeTab === 'assigned') libSetTab('unassigned');
    else if (dx > 0 && state.activeTab === 'unassigned') libSetTab('assigned');
  }

  function libPointerCancel() { state.swipe = null; }

  function libCardClick(event, route) {
    if (Date.now() - state.justSwiped < 400) {
      if (event) { event.preventDefault(); event.stopPropagation(); }
      return;
    }
    const page = document.querySelector('.lib-page');
    if (state.currentRoute === 'library' && page) state.restoreScrollTop = page.scrollTop;
    else state.restoreScrollTop = null;
    goRoute(route);
  }

  function libCardConditions(event, id, from) {
    if (event) { event.preventDefault(); event.stopPropagation(); }
    if (from === 'search') goRoute(condRoute(id, 'search', 'search'));
    else goRoute(condRoute(id, 'library', ''));
  }

  function libCardHelped(event, id) {
    if (event) { event.preventDefault(); event.stopPropagation(); }
    libAddHelped(id);
  }

  function libOpenSearch() {
    state.searchQuery = '';
    state.focusSearch = true;
    goRoute('search');
  }

  function libOpenTrash() { goRoute('trash'); }

  function libNewFromLibrary() {
    try { window.gmReturnRoute = 'library'; } catch (_) { /* ignore */ }
    goRoute('new');
  }

  function libNewReturn(consume) { return newReturnRoute(consume); }

  function libSearchInput(value) {
    const prev = state.searchQuery;
    state.searchQuery = value;
    const clear = document.getElementById('lib-search-clear');
    if (clear) clear.style.visibility = value ? 'visible' : 'hidden';
    if (value === '' && prev !== '') {
      state.searchQuery = '';
      goRoute('library');
      return;
    }
    const results = document.getElementById('lib-search-results');
    if (results) results.innerHTML = searchResultsHtml();
  }

  function libSearchExample(word) {
    state.searchQuery = word;
    const input = document.getElementById('lib-search-input');
    if (input) { input.value = word; try { input.focus({ preventScroll: true }); } catch (_) { input.focus(); } }
    const clear = document.getElementById('lib-search-clear');
    if (clear) clear.style.visibility = 'visible';
    const results = document.getElementById('lib-search-results');
    if (results) results.innerHTML = searchResultsHtml();
  }

  function libClearSearch() {
    state.searchQuery = '';
    goRoute('library');
  }

  /* ---- New thought ---- */

  function libDraftText(value) {
    state.draft.text = value;
    clearFormError('lib-form-error', 'lib-thought-text');
  }

  function libNewBack() {
    if (!draftDirty()) {
      const dest = libNewReturn(true);
      goRoute(dest);
      return;
    }
    showDialog(
      '<h2 class="lib-dialog-title">Продолжить ввод?</h2>' +
      '<p class="lib-dialog-text">Мысль ещё не сохранена. Вернись к вводу или отбрось черновик — тогда текст, условия и связь будут потеряны.</p>' +
      '<div class="lib-dialog-actions">' +
        '<button type="button" class="text-button lib-text-btn lib-danger-text" onclick="libDiscardNew()">Отбросить</button>' +
        '<button type="button" class="primary lib-primary-btn lib-primary-compact" data-autofocus onclick="libCloseModal()">Продолжить ввод</button>' +
      '</div>'
    );
  }

  function libDiscardNew() {
    state.draft = { text: '', conditions: [], link: null };
    state.condDraft = null;
    libCloseModal();
    const dest = libNewReturn(true);
    goRoute(dest);
  }

  function libSaveNew() {
    const d = state.draft;
    if (!d.text || !d.text.trim()) {
      showFormError('lib-form-error', 'lib-thought-text', 'Введи текст мысли. Одни пробелы и пустые строки не сохраняются.');
      return;
    }
    const now = new Date().toISOString();
    const id = 'i' + nextInsightId++;
    const t = {
      id: id,
      text: d.text,
      conditions: cloneConds(d.conditions),
      link: d.link || null,
      createdAt: now,
      updatedAt: now,
      trashedAt: null
    };
    INSIGHTS.unshift(t);
    state.draft = { text: '', conditions: [], link: null };
    state.condDraft = null;
    state.activeTab = t.conditions.length ? 'assigned' : 'unassigned';
    publishInsights();
    const dest = libNewReturn(true);
    goRoute(dest);
    showToast('Мысль сохранена', 'Открыть', function () { goRoute('detail/' + id); });
  }

  /* ---- Entry link picker ---- */

  function libOpenEntryPicker(target) {
    state.entryPickerTarget = target;
    showSheet(entryPickerSheetHtml(target));
  }

  function libPickEntry(entryId) {
    const target = state.entryPickerTarget;
    if (target === 'draft') state.draft.link = entryId;
    else if (target === 'edit' && state.editDraft) state.editDraft.link = entryId;
    libCloseModal();
    if (target) refreshLinkSection(target);
  }

  function libUnlink(target) {
    if (target === 'draft') state.draft.link = null;
    else if (target === 'edit' && state.editDraft) state.editDraft.link = null;
    libCloseModal();
    refreshLinkSection(target);
  }

  /* ---- Edit ---- */

  function libEditText(value) {
    if (state.editDraft) state.editDraft.text = value;
    clearFormError('lib-form-error', 'lib-thought-text');
  }

  function libEditBack(id, from) {
    const t = findThought(id);
    if (!t) { libCloseModal(); goRoute('library'); return; }
    if (!editDirty(t)) {
      state.editDraft = null;
      goRoute(detailRoute(id, from));
      return;
    }
    showDialog(
      '<h2 class="lib-dialog-title">Выйти без сохранения?</h2>' +
      '<p class="lib-dialog-text">Изменения текста и связи не сохранятся. Условия подсказки и история «Мне помогло» останутся прежними.</p>' +
      '<div class="lib-dialog-actions">' +
        '<button type="button" class="text-button lib-text-btn" onclick="libCloseModal()" data-autofocus>Остаться</button>' +
        '<button type="button" class="text-button lib-text-btn lib-danger-text" onclick="libDiscardEdit(\'' + attr(id) + '\', \'' + attr(from) + '\')">Выйти без сохранения</button>' +
      '</div>'
    );
  }

  function libDiscardEdit(id, from) {
    state.editDraft = null;
    libCloseModal();
    goRoute(detailRoute(id, from));
  }

  function libSaveEdit(id, from) {
    const t = findThought(id);
    if (!t || !state.editDraft) { goRoute('detail/' + id); return; }
    if (!state.editDraft.text || !state.editDraft.text.trim()) {
      showFormError('lib-form-error', 'lib-thought-text', 'Текст мысли не может быть пустым. Введи хотя бы несколько слов.');
      return;
    }
    t.text = state.editDraft.text;
    t.link = state.editDraft.link || null;
    t.updatedAt = new Date().toISOString();
    state.editDraft = null;
    publishInsights();
    goRoute(detailRoute(id, from));
    showToast('Изменения сохранены');
  }

  /* ---- Delete / restore / helped ---- */

  function libAskDelete(id, from) {
    const t = findThought(id);
    if (!t) return;
    showDialog(
      '<h2 class="lib-dialog-title">Переместить в корзину?</h2>' +
      '<p class="lib-dialog-text">Мысль можно будет восстановить. Условия, связанная запись и история «Мне помогло» сохранятся.</p>' +
      '<div class="lib-dialog-actions">' +
        '<button type="button" class="text-button lib-text-btn" onclick="libCloseModal()" data-autofocus>Отмена</button>' +
        '<button type="button" class="text-button lib-text-btn lib-danger-text" onclick="libConfirmDelete(\'' + attr(id) + '\', \'' + attr(from) + '\')">В корзину</button>' +
      '</div>'
    );
  }

  function libConfirmDelete(id) {
    const t = findThought(id);
    libCloseModal();
    if (!t || t.trashedAt) return;
    t.trashedAt = new Date().toISOString();
    state.activeTab = t.conditions.length ? 'assigned' : 'unassigned';
    state.highlightId = null;
    state.restoreScrollTop = null;
    publishInsights();
    goRoute('library');
    showToast('Мысль перемещена в корзину', 'Отменить', function () {
      const again = findThought(id);
      if (!again || !again.trashedAt) return;
      again.trashedAt = null;
      state.activeTab = again.conditions.length ? 'assigned' : 'unassigned';
      state.highlightId = id;
      publishInsights();
      goRoute('library');
      showToast('Мысль возвращена в библиотеку');
    });
  }

  function libRestore(id) {
    const t = findThought(id);
    if (!t || !t.trashedAt) return;
    t.trashedAt = null;
    state.activeTab = t.conditions.length ? 'assigned' : 'unassigned';
    state.highlightId = id;
    state.restoreScrollTop = null;
    publishInsights();
    goRoute('library');
    showToast('Мысль восстановлена', 'Открыть', function () { goRoute('detail/' + id); });
  }

  function libAddHelped(id, context) {
    const t = findThought(id);
    if (!t || t.trashedAt) return;
    const stamp = addHelpedEvent(id);
    refreshHelpedUI(id);
    showToast('Отмечено: мысль пригодилась', 'Отменить', function () {
      removeHelpedEvent(id, stamp);
      refreshHelpedUI(id);
    });
  }

  function libRemoveHelped(id, iso) {
    const t = findThought(id);
    if (!t || t.trashedAt) return;
    removeHelpedEvent(id, iso);
    refreshHelpedUI(id);
    showToast('Отметка убрана', 'Вернуть', function () {
      addHelpedEvent(id, iso);
      refreshHelpedUI(id);
    });
  }

  /* ---- Conditions editor ---- */

  function libCondCancel() {
    const d = state.condDraft;
    if (!d) { goRoute('library'); return; }
    const targetId = d.targetId, from = d.from, back = d.back;
    state.condDraft = null;
    libCloseModal();
    if (targetId === 'new') { goRoute('new'); return; }
    if (from === 'detail') { goRoute(detailRoute(targetId, back)); return; }
    if (from === 'search') { goRoute('search'); return; }
    goRoute('library');
  }

  function libCondSave() {
    const d = state.condDraft;
    if (!d) { goRoute('library'); return; }
    const targetId = d.targetId, from = d.from, back = d.back;
    const next = cloneConds(d.working);
    const wasEmpty = d.original.length === 0;
    state.condDraft = null;
    libCloseModal();
    if (targetId === 'new') {
      state.draft.conditions = next;
      goRoute('new');
      showToast('Условия сохранены');
      return;
    }
    const t = findThought(targetId);
    if (!t) { goRoute('library'); return; }
    t.conditions = next;
    t.updatedAt = new Date().toISOString();
    publishInsights();
    let message = 'Условия сохранены';
    if (!next.length) message = 'Мысль теперь без подсказки';
    else if (wasEmpty) message = 'Подсказка настроена';
    if (from === 'detail') {
      goRoute(detailRoute(targetId, back));
    } else if (from === 'search') {
      goRoute('search');
    } else {
      state.activeTab = next.length ? 'assigned' : 'unassigned';
      state.highlightId = targetId;
      state.restoreScrollTop = null;
      goRoute('library');
    }
    showToast(message);
  }

  function libCondToggleScalePicker() {
    if (!state.condDraft) return;
    state.condDraft.scalePickerOpen = !state.condDraft.scalePickerOpen;
    refreshCondContent();
  }

  function libCondAdd(scaleId) {
    const d = state.condDraft;
    if (!d || !SCALE_MAP[scaleId]) return;
    if (d.working.some(function (c) { return c.scale === scaleId; })) return;
    d.working.push({ scale: scaleId, from: 4, to: 6 });
    d.scalePickerOpen = false;
    refreshCondContent();
  }

  function libCondRemove(index) {
    const d = state.condDraft;
    if (!d || !d.working[index]) return;
    d.working.splice(index, 1);
    d.scalePickerOpen = false;
    refreshCondContent();
  }

  function libCondPreset(index, from, to) {
    const d = state.condDraft;
    if (!d || !d.working[index]) return;
    d.working[index].from = from;
    d.working[index].to = to;
    syncConditionRow(index);
  }

  function libCondRange(index, edge, value) {
    const d = state.condDraft;
    if (!d || !d.working[index]) return;
    const c = d.working[index];
    let v = parseInt(value, 10);
    if (isNaN(v)) return;
    v = Math.max(0, Math.min(10, v));
    if (edge === 'lo') {
      c.from = v;
      if (c.from > c.to) c.to = c.from;
    } else {
      c.to = v;
      if (c.to < c.from) c.from = c.to;
    }
    syncConditionRow(index);
  }

  function libCondApplyEntry(entryId) {
    const d = state.condDraft;
    const entry = entryById(entryId);
    if (!d || !entry) return;
    d.previousBeforeSub = cloneConds(d.working);
    const next = [];
    const skipped = [];
    SCALES.forEach(function (s) {
      const v = entry.values[s.id];
      if (v == null) { skipped.push(s.label); return; }
      next.push({ scale: s.id, from: Math.max(0, v - 1), to: Math.min(10, v + 1) });
    });
    d.working = next;
    d.skippedScales = skipped;
    d.substitutedEntryId = entry.id;
    d.scalePickerOpen = false;
    libCloseModal();
    refreshCondContent();
  }

  function libCondUndoSubstitute() {
    const d = state.condDraft;
    if (!d || d.previousBeforeSub == null) return;
    d.working = cloneConds(d.previousBeforeSub);
    d.previousBeforeSub = null;
    d.substitutedEntryId = null;
    d.skippedScales = [];
    refreshCondContent();
  }

  function libCondOpenEntryPicker() {
    const entries = ENTRIES.slice().sort(function (a, b) { return new Date(b.at) - new Date(a.at); });
    const latestId = entries.length ? entries[0].id : null;
    const rows = entries.map(function (e) { return condEntryOptionHtml(e, e.id === latestId); }).join('');
    showSheet(
      '<div class="lib-sheet-head"><h2 class="lib-sheet-title" id="lib-sheet-title">Выбрать запись</h2>' +
      '<button type="button" class="icon lib-icon-btn" aria-label="Закрыть" onclick="libCloseModal()">' + icon('close') + '</button></div>' +
      '<p class="lib-sheet-sub">Оценки записи с запасом ±1. Ссылка на мысль не изменится.</p>' +
      (entries.length ? '<div class="lib-sheet-list">' + rows + '</div>' : '<p class="lib-sheet-empty">Записей пока нет.</p>')
    );
  }

  function libCloseModal() { closeModal(); }

  function libBackdropClick(event) {
    if (event && event.target === event.currentTarget) closeModal();
  }

  function libAutoGrow(el) { autoGrow(el); }

  /* ------------------------------------------------------------------ */
  /* Event wiring and exports                                            */
  /* ------------------------------------------------------------------ */

  function routeFromUrl(url) {
    try {
      const hash = new URL(url, window.location.href).hash || '';
      return hash.replace(/^#\/?/, '');
    } catch (_) { return ''; }
  }

  window.addEventListener('hashchange', function (e) {
    const prev = routeFromUrl(e.oldURL || '');
    state.prevRoute = prev;
    const root = rootRouteOf(prev);
    const roots = { feed: 1, summary: 1, settings: 1, matches: 1, library: 1, search: 1, trash: 1 };
    if (roots[root]) state.lastRoot = prev;
  });

  document.addEventListener('keydown', function (e) {
    if (e.key === 'Escape') {
      const root = document.getElementById('lib-modal-root');
      if (root && root.children.length) { closeModal(); return; }
      if (state.condDraft && state.condDraft.scalePickerOpen) { state.condDraft.scalePickerOpen = false; refreshCondContent(); }
    }
  });

  // Seed synthetic application history for a fresh demo, then publish data for app.js.
  seedHelped();
  publishInsights();

  // Export route + inline handlers.
  window.library = library;
  window.libSetTab = libSetTab;
  window.libBack = libBack;
  window.libDetailBack = libDetailBack;
  window.libPointerDown = libPointerDown;
  window.libPointerUp = libPointerUp;
  window.libPointerCancel = libPointerCancel;
  window.libCardClick = libCardClick;
  window.libCardConditions = libCardConditions;
  window.libCardHelped = libCardHelped;
  window.libOpenSearch = libOpenSearch;
  window.libOpenTrash = libOpenTrash;
  window.libNewFromLibrary = libNewFromLibrary;
  window.libSearchInput = libSearchInput;
  window.libSearchExample = libSearchExample;
  window.libClearSearch = libClearSearch;
  window.libDraftText = libDraftText;
  window.libNewBack = libNewBack;
  window.libDiscardNew = libDiscardNew;
  window.libSaveNew = libSaveNew;
  window.libOpenEntryPicker = libOpenEntryPicker;
  window.libPickEntry = libPickEntry;
  window.libUnlink = libUnlink;
  window.libEditText = libEditText;
  window.libEditBack = libEditBack;
  window.libDiscardEdit = libDiscardEdit;
  window.libSaveEdit = libSaveEdit;
  window.libAskDelete = libAskDelete;
  window.libConfirmDelete = libConfirmDelete;
  window.libRestore = libRestore;
  window.libAddHelped = libAddHelped;
  window.libRemoveHelped = libRemoveHelped;
  window.libCondCancel = libCondCancel;
  window.libCondSave = libCondSave;
  window.libCondToggleScalePicker = libCondToggleScalePicker;
  window.libCondAdd = libCondAdd;
  window.libCondRemove = libCondRemove;
  window.libCondPreset = libCondPreset;
  window.libCondRange = libCondRange;
  window.libCondApplyEntry = libCondApplyEntry;
  window.libCondUndoSubstitute = libCondUndoSubstitute;
  window.libCondOpenEntryPicker = libCondOpenEntryPicker;
  window.libCloseModal = libCloseModal;
  window.libBackdropClick = libBackdropClick;
  window.libAutoGrow = libAutoGrow;
})();
