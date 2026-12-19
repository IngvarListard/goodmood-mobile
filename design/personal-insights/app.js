/* GoodMood — personal insights prototype (app shell, feed, menu, matches, summary, settings, entry form)
   Classic script. Depends on library.js (window.library) and exposes globals used by inline handlers. */
(function () {
  'use strict';

  /* ============================================================
     Storage
     ============================================================ */

  const KEYS = {
    entries: 'gm_entries_v1',
    hidden: 'gm_hidden_v1',
    helped: 'gm_helped_v1',
    theme: 'gm_theme_v1',
    diaryTrash: 'gm_diary_trash_v1'
  };

  const LS = {
    get(key, fallback) {
      try {
        const raw = localStorage.getItem(key);
        return raw == null ? fallback : JSON.parse(raw);
      } catch (e) { return fallback; }
    },
    set(key, value) {
      try { localStorage.setItem(key, JSON.stringify(value)); } catch (e) { /* storage unavailable */ }
    },
    remove(key) {
      try { localStorage.removeItem(key); } catch (e) { /* ignore */ }
    }
  };

  const app = document.getElementById('app');
  const sheetLayer = document.getElementById('sheet-layer');
  const toastLayer = document.getElementById('toast-layer');

  /* ============================================================
     Small helpers
     ============================================================ */

  const pad = n => String(n).padStart(2, '0');
  const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const startOfDay = d => new Date(d.getFullYear(), d.getMonth(), d.getDate());
  const addDays = (d, n) => { const x = new Date(d); x.setDate(x.getDate() + n); return x; };
  const dayKey = d => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
  const isoAt = (d, h, m) => { const x = new Date(d); x.setHours(h, m, 0, 0); return x.toISOString(); };

  const MONTHS_GEN = ['января', 'февраля', 'марта', 'апреля', 'мая', 'июня', 'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря'];
  const WEEKDAYS_SHORT = ['вс', 'пн', 'вт', 'ср', 'чт', 'пт', 'сб'];

  const plural = (n, forms) => {
    const a = Math.abs(n) % 100;
    const b = a % 10;
    if (a > 10 && a < 20) return forms[2];
    if (b > 1 && b < 5) return forms[1];
    if (b === 1) return forms[0];
    return forms[2];
  };

  const MONTHS_NOM = ['Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь', 'Июль', 'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь'];
  const fmtDateLong = d => `${d.getDate()} ${MONTHS_GEN[d.getMonth()]}`;
  const fmtDateShort = d => `${d.getDate()} ${MONTHS_GEN[d.getMonth()]}`;
  const fmtDateYear = d => {
    const y = d.getFullYear() !== new Date().getFullYear() ? ' ' + d.getFullYear() : '';
    return fmtDateLong(d) + y;
  };
  const fmtTime = d => `${pad(d.getHours())}:${pad(d.getMinutes())}`;
  const fmtAvg = v => v == null ? '—' : v.toFixed(1).replace('.', ',');

  function fmtDayLabel(d, from) {
    const base = startOfDay(from || new Date());
    const target = startOfDay(d);
    const diff = Math.round((base - target) / 86400000);
    if (diff === 0) return 'Сегодня';
    if (diff === 1) return 'Вчера';
    if (diff === 2) return 'Позавчера';
    return fmtDateLong(d);
  }

  function dayOfYear(d) {
    return Math.floor((startOfDay(d) - new Date(d.getFullYear(), 0, 0)) / 86400000);
  }

  function todayKey() { return dayKey(new Date()); }

  function todayPill() {
    const s = new Date().toLocaleDateString('ru-RU', { weekday: 'short', day: 'numeric', month: 'short' })
      .replace(/\./g, '');
    return s.charAt(0).toUpperCase() + s.slice(1);
  }

  /* ============================================================
     Icons (inline SVG, 24x24, stroke = currentColor)
     ============================================================ */

  const ICONS = {
    add: '<path d="M12 5v14M5 12h14"/>',
    close: '<path d="M6 6l12 12M18 6L6 18"/>',
    menu: '<path d="M4 7h16M4 12h16M4 17h16"/>',
    home: '<path d="M3.5 11.2 12 4l8.5 7.2"/><path d="M5.6 9.8V20h12.8V9.8"/><path d="M10 20v-5.5h4V20"/>',
    lightbulb: '<path d="M9 18h6M10 21h4M12 3a6 6 0 0 0-3.8 10.6c.6.5 1 1.2 1 2V16h5.6v-.4c0-.8.4-1.5 1-2A6 6 0 0 0 12 3Z"/>',
    settings: '<circle cx="12" cy="12" r="3.2"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.9l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.9-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.9.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.9 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.9l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.9.3h.1a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.9-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.9v.1a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1Z"/>',
    bar_chart: '<path d="M5 20V11M12 20V4M19 20v-7"/><path d="M3.5 20h17"/>',
    edit_note: '<path d="M4 6h9M4 11h7M4 16h5"/><path d="M13.2 19.6 20 12.8l2 2-6.8 6.8-2.6.6.6-2.6Z"/>',
    description: '<path d="M6 3h8l4 4v14H6z"/><path d="M14 3v4h4M9 12h6M9 16h6"/>',
    edit: '<path d="M4 20l4.2-1 10.6-10.6-3.2-3.2L5 15.8 4 20Z"/><path d="M13.8 7l3.2 3.2"/>',
    delete: '<path d="M4 7h16M9 7V4h6v3M6.5 7l.9 13h9.2l.9-13M10 11v5.5M14 11v5.5"/>',
    check: '<path d="M5 12.5 9.8 17 19 7"/>',
    arrow_back: '<path d="M19 12H5M11 6l-6 6 6 6"/>',
    arrow_forward: '<path d="M5 12h14M13 6l6 6-6 6"/>',
    chevron_right: '<path d="M9 5.5 15.5 12 9 18.5"/>',
    expand_more: '<path d="M5.5 9 12 15.5 18.5 9"/>',
    expand_less: '<path d="M5.5 15 12 8.5 18.5 15"/>',
    search: '<circle cx="10.8" cy="10.8" r="6.3"/><path d="M15.5 15.5 20.5 20.5"/>',
    search_off: '<circle cx="10.8" cy="10.8" r="6.3"/><path d="M15.5 15.5 20.5 20.5M4 4l16 16"/>',
    tune: '<path d="M4 7h10M18 7h2M4 17h2M10 17h10"/><circle cx="16" cy="7" r="2.2"/><circle cx="8" cy="17" r="2.2"/>',
    heart: '<path d="M12 20.5 4.7 13.4a4.6 4.6 0 0 1 6.5-6.5l.8.8.8-.8a4.6 4.6 0 0 1 6.5 6.5L12 20.5Z"/>',
    thumb_up: '<path d="M7.5 10.5 11 4.5a2 2 0 0 1 2.8 2.2L13 10h4.6a2 2 0 0 1 2 2.4l-1.2 5.4a2.3 2.3 0 0 1-2.2 1.7H7.5M7.5 10.5v9M7.5 10.5H4v9h3.5"/>',
    thumb_up_off_alt: '<path d="M7.5 10.5 11 4.5a2 2 0 0 1 2.8 2.2L13 10h4.6a2 2 0 0 1 2 2.4l-1.2 5.4a2.3 2.3 0 0 1-2.2 1.7H7.5M7.5 10.5v9M7.5 10.5H4v9h3.5"/>',
    undo: '<path d="M8 5 4 9l4 4"/><path d="M4 9h9.5a5.5 5.5 0 0 1 0 11H9"/>',
    refresh: '<path d="M19.5 12a7.5 7.5 0 1 1-2.2-5.3"/><path d="M19.5 4v4.5H15"/>',
    info: '<circle cx="12" cy="12" r="8.5"/><path d="M12 11v5.5M12 7.7v.2"/>',
    lock: '<rect x="5" y="10.5" width="14" height="10" rx="2.5"/><path d="M8.2 10.5V8a3.8 3.8 0 0 1 7.6 0v2.5"/>',
    cloud_upload: '<path d="M7 18.5a4.3 4.3 0 0 1-.6-8.5 6 6 0 0 1 11.4 1.5A3.6 3.6 0 0 1 17.5 18.5"/><path d="M12 19v-8M9 14l3-3 3 3"/>',
    cloud_download: '<path d="M7 18.5a4.3 4.3 0 0 1-.6-8.5 6 6 0 0 1 11.4 1.5A3.6 3.6 0 0 1 17.5 18.5"/><path d="M12 11v8M9 16l3 3 3-3"/>',
    archive: '<rect x="3.5" y="4.5" width="17" height="4.5" rx="1.5"/><path d="M5.5 9v9.5A1.5 1.5 0 0 0 7 20h10a1.5 1.5 0 0 0 1.5-1.5V9M10 13h4"/>',
    inventory_2: '<path d="M4 8.5 12 4l8 4.5v7L12 20l-8-4.5z"/><path d="M4 8.5 12 13l8-4.5M12 13v7"/>',
    inbox: '<path d="M4 13.5 6.5 5h11L20 13.5V19H4z"/><path d="M4 13.5h4.5l1 2.5h5l1-2.5H20"/>',
    language: '<circle cx="12" cy="12" r="8.5"/><path d="M3.5 12h17M12 3.5c2.6 2.3 3.9 5.2 3.9 8.5s-1.3 6.2-3.9 8.5c-2.6-2.3-3.9-5.2-3.9-8.5S9.4 5.8 12 3.5Z"/>',
    light_mode: '<circle cx="12" cy="12" r="4"/><path d="M12 2.5v2.3M12 19.2v2.3M4.9 4.9l1.6 1.6M17.5 17.5l1.6 1.6M2.5 12h2.3M19.2 12h2.3M4.9 19.1l1.6-1.6M17.5 6.5l1.6-1.6"/>',
    dark_mode: '<path d="M20 14.2A8.2 8.2 0 0 1 9.8 4 8.4 8.4 0 1 0 20 14.2Z"/>',
    calendar: '<rect x="4" y="5.5" width="16" height="15" rx="2.5"/><path d="M4 10h16M8 3.5v4M16 3.5v4"/>',
    schedule: '<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/>',
    visibility: '<path d="M2.5 12S6 5.8 12 5.8 21.5 12 21.5 12 18 18.2 12 18.2 2.5 12 2.5 12Z"/><circle cx="12" cy="12" r="2.8"/>',
    visibility_off: '<path d="M4 4l16 16"/><path d="M9.9 6.2A9.6 9.6 0 0 1 12 5.8c6 0 9.5 6.2 9.5 6.2a16.4 16.4 0 0 1-2.7 3.6M6.3 7.5A16.7 16.7 0 0 0 2.5 12S6 18.2 12 18.2c1.3 0 2.5-.3 3.6-.7"/><path d="M9.9 9.9a3 3 0 0 0 4.2 4.2"/>',
    warning: '<path d="M12 4 2.8 19.5h18.4L12 4Z"/><path d="M12 9.5v4.5M12 17v.2"/>',
    auto_awesome: '<path d="M11 4.5 12.8 9l4.5 1.8-4.5 1.8L11 17l-1.8-4.4L4.7 10.8 9.2 9 11 4.5Z"/><path d="M18.5 14.5l.8 2 2 .8-2 .8-.8 2-.8-2-2-.8 2-.8.8-2Z"/>',
    bolt: '<path d="M13.2 3 5.5 13.4h5.2L10 21l7.8-10.4h-5.3L13.2 3Z"/>',
    bedtime: '<path d="M19.5 14.2A7.8 7.8 0 0 1 9.8 4.5a8 8 0 1 0 9.7 9.7Z"/><path d="M16.6 4.6h3.6l-3.6 3.6h3.6"/>',
    sentiment_satisfied: '<circle cx="12" cy="12" r="8.5"/><path d="M8.5 14.2a4.2 4.2 0 0 0 7 0M9.2 9.6v.2M14.8 9.6v.2"/>',
    more_horiz: '<circle cx="5.5" cy="12" r="1.2" fill="currentColor" stroke="none"/><circle cx="12" cy="12" r="1.2" fill="currentColor" stroke="none"/><circle cx="18.5" cy="12" r="1.2" fill="currentColor" stroke="none"/>',
    more_vert: '<circle cx="12" cy="5.5" r="1.2" fill="currentColor" stroke="none"/><circle cx="12" cy="12" r="1.2" fill="currentColor" stroke="none"/><circle cx="12" cy="18.5" r="1.2" fill="currentColor" stroke="none"/>',
    history: '<path d="M4 12a8 8 0 1 0 2.4-5.7"/><path d="M4 5v4h4M12 8v4.3l2.8 1.7"/>',
    link: '<path d="M10 14a4.2 4.2 0 0 0 6 .4l2.5-2.5a4.2 4.2 0 0 0-6-6L11.2 7.2"/><path d="M14 10a4.2 4.2 0 0 0-6-.4L5.5 12a4.2 4.2 0 0 0 6 6l1.3-1.3"/>',
    bookmark: '<path d="M6.5 4h11v16.5L12 16.8l-5.5 3.7V4Z"/>',
    restore: '<path d="M4 7h16M9 7V4h6v3M6.5 7l.9 13h9.2l.9-13"/><path d="M12 17v-5M9.4 14.4 12 11.8l2.6 2.6"/>',
    save: '<path d="M5 4h11l3.5 3.5V20h-15V4Z"/><path d="M8 4v5h7V4M8 20v-6h8v6"/>',
    remove_circle_outline: '<circle cx="12" cy="12" r="8.5"/><path d="M8.5 12h7"/>',
    add_circle_outline: '<circle cx="12" cy="12" r="8.5"/><path d="M12 8.5v7M8.5 12h7"/>'
  };
  /* Material aliases */
  ICONS.restore_from_trash = ICONS.restore;
  ICONS.delete_outline = ICONS.delete;
  ICONS.lightbulb_outline = ICONS.lightbulb;
  ICONS.notes = ICONS.description;
  ICONS.note = ICONS.description;
  ICONS.favorite = ICONS.heart;
  ICONS.favorite_border = ICONS.heart;

  function icon(name, size) {
    const paths = ICONS[name] || ICONS.info;
    const cls = 'ic' + (size ? ' ' + size : '');
    return `<svg class="${cls}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false">${paths}</svg>`;
  }

  /* ============================================================
     Seed data (synthetic, Russian)
     ============================================================ */

  function seedEntries() {
    const t = startOfDay(new Date());
    const mk = (id, off, h, m, mood, energy, anxiety, focus, aggression, sleepH, sleepM, note) => {
      const d = addDays(t, -off);
      const at = isoAt(d, h, m);
      const createdAt = new Date(new Date(at).getTime() + 3 * 60000).toISOString();
      return { id, at, createdAt, mood, energy, anxiety, focus, aggression, sleepH, sleepM, note };
    };
    /* Latest entry matches the library basis: mood 6, energy 4, anxiety 7, focus 3, today 09:40. */
    return [
      mk('e1', 0, 9, 40, 6, 4, 7, 3, null, 6, 30, 'Спала мало, но с утра нашла силы начать с главного дела. Тревога ещё фоном, но уже не громче меня.'),
      mk('e2', 1, 21, 40, 5, 4, 6, 5, 2, 7, 15, 'День был плотным. Вечером стало чуть легче, когда выключила уведомления и просто поужинала без телефона.'),
      mk('e3', 2, 20, 15, 6, 5, 5, 6, null, 7, 0, 'Гуляла после работы. Заметила, что тревога отступает, когда иду пешком без наушников.'),
      mk('e4', 3, 19, 30, 7, 6, 4, 7, 1, 6, 30, 'Хороший день. Сделала главное дело утром, пока была энергия, и не стала добирать остальное.'),
      mk('e5', 5, 21, 5, 7, 7, 3, null, null, 8, 0, 'Выспалась. Многое успела без спешки и почти не тревожилась.'),
      mk('e6', 6, 20, 50, 6, 6, 4, 6, null, 7, 0, 'Спокойный вечер. Перечитала старые записи — оказывается, это уже было, и тогда тоже прошло.')
    ];
  }

  function loadEntries() {
    const stored = LS.get(KEYS.entries, null);
    if (Array.isArray(stored) && stored.length) {
      return stored.slice().sort((a, b) => new Date(b.at) - new Date(a.at));
    }
    return seedEntries();
  }

  let entries = loadEntries();

  /* Insights: authored thoughts. Library.js publishes window.INSIGHTS (active items);
     we keep the same shape in window.GM_INSIGHTS and sync texts on first run. */
  const FALLBACK_INSIGHTS = [
    { id: 'i1', text: 'Когда день переполнен делами, я записываю на завтра самый важный пункт. Остальное может подождать до утра.', exact: true, near: false, kind: 'assigned', conditions: [{ scale: 'mood', label: 'Настроение', from: 5, to: 7 }, { scale: 'anxiety', label: 'Тревога', from: 6, to: 10 }] },
    { id: 'i2', text: 'Если сил почти нет, я не пытаюсь доделать начатое. Закрываю ноутбук, наливаю чай и полчаса просто сижу у окна. Потом решаю, хватит ли сил ещё на что-то.', exact: true, near: false, kind: 'assigned', conditions: [{ scale: 'energy', label: 'Энергия', from: 0, to: 4 }] },
    { id: 'i4', text: 'В шумные дни мне помогает убрать лишние звуки: выключаю уведомления, закрываю лишние вкладки и оставляю только текущую задачу. Так проще заметить, что я устал, и остановиться.', exact: true, near: false, kind: 'assigned', conditions: [{ scale: 'energy', label: 'Энергия', from: 0, to: 4 }, { scale: 'focus', label: 'Фокус', from: 0, to: 4 }] },
    { id: 'i3', text: 'В тихие дни я записываю, что помогло. Потом в шумные дни просто читаю этот список и выбираю одно.', exact: false, near: true, kind: 'assigned', conditions: [{ scale: 'mood', label: 'Настроение', from: 5, to: 7 }, { scale: 'energy', label: 'Энергия', from: 5, to: 7 }] },
    { id: 'i5', text: 'Я стараюсь не ставить важные разговоры на утро после короткого сна. Если перенести встречу нельзя, предупреждаю заранее, что могу быть не в лучшей форме.', exact: false, near: true, kind: 'assigned', conditions: [{ scale: 'energy', label: 'Энергия', from: 5, to: 8 }] },
    { id: 'i6', text: 'Иногда достаточно написать одно предложение о том, что происходит. Не чтобы решить, а чтобы увидеть.', exact: false, near: false, kind: 'unassigned', conditions: [] }
  ];

  if (!Array.isArray(window.GM_INSIGHTS)) window.GM_INSIGHTS = FALLBACK_INSIGHTS;

  function activeInsights() {
    if (Array.isArray(window.GM_INSIGHTS) && window.GM_INSIGHTS.length) return window.GM_INSIGHTS;
    if (Array.isArray(window.INSIGHTS) && window.INSIGHTS.length) return window.INSIGHTS;
    window.GM_INSIGHTS = FALLBACK_INSIGHTS;
    return window.GM_INSIGHTS;
  }

  function syncInsights() {
    const list = activeInsights();
    const e = entries[0];
    if (e) {
      list.forEach(i => {
        if (!i) return;
        const d = insightDistance(i, e);
        i.sourceAt = (d != null && d <= 1) ? e.at : null;
      });
    }
    return list;
  }
  syncInsights();

  function latest() { return entries[0] || null; }

  const SCALE_NAMES = { mood: 'Настроение', energy: 'Энергия', anxiety: 'Тревога', focus: 'Фокус', aggression: 'Агрессия' };

  /* Each condition checked against the latest entry: ok / out (with distance) / missing. */
  function condItems(ins, entry) {
    if (!ins || !entry || !Array.isArray(ins.conditions)) return [];
    return ins.conditions.map(c => {
      const a = Math.min(c.from, c.to);
      const b = Math.max(c.from, c.to);
      const v = entry[c.scale];
      let state = 'ok';
      let delta = 0;
      if (v == null) state = 'missing';
      else if (v < a) { state = 'out'; delta = a - v; }
      else if (v > b) { state = 'out'; delta = v - b; }
      return { scale: c.scale, name: c.label || SCALE_NAMES[c.scale] || c.scale, value: v, from: a, to: b, range: a + '–' + b, state, delta };
    });
  }

  /* Card reason: only the matched scale values and ranges, e.g. «Настроение 6 в 5–7 · Тревога 7 в 6–10». */
  function reasonText(ins, entry) {
    const items = condItems(ins, entry);
    if (!items.length) return '';
    return items.map(it => it.state === 'ok'
      ? `${it.name} ${it.value} (${it.range})`
      : (it.state === 'out'
        ? `${it.name} ${it.value} вне ${it.range} · на ${it.delta}`
        : `${it.name} — нет оценки`)).join(' · ');
  }

  function condChipsHtml(ins, entry) {
    const items = condItems(ins, entry);
    if (!items.length) return '';
    return `<div class="cond-row">${items.map(it => {
      if (it.state === 'ok') return `<span class="cond-chip ok">${icon('check', 'xs')}<span>${esc(it.name)} <b>${it.value}</b> (${it.range})</span></span>`;
      if (it.state === 'out') return `<span class="cond-chip out">${icon('info', 'xs')}<span>${esc(it.name)} <b>${it.value}</b> вне ${it.range} · на ${it.delta}</span></span>`;
      return `<span class="cond-chip missing">${icon('info', 'xs')}<span>${esc(it.name)} — нет оценки</span></span>`;
    }).join('')}</div>`;
  }

  function insightDistance(ins, entry) {
    if (!ins || !entry || !Array.isArray(ins.conditions) || !ins.conditions.length) return null;
    let max = 0;
    for (const c of ins.conditions) {
      const v = entry[c.scale];
      if (v == null) return null;
      const a = Math.min(c.from, c.to);
      const b = Math.max(c.from, c.to);
      const d = v < a ? a - v : (v > b ? v - b : 0);
      if (d > max) max = d;
    }
    return max;
  }

  /* Exact = every condition holds for the current latest entry.
     Near = every scale has a value and the worst miss is exactly 1 point.
     Missing scales never match (no substitution). */
  function exactInsights() {
    const e = latest();
    return syncInsights().filter(i => {
      if (!i || i.kind === 'unassigned' || i.trashed) return false;
      if (!Array.isArray(i.conditions) || !i.conditions.length) return false;
      return insightDistance(i, e) === 0;
    });
  }

  function nearInsights() {
    const e = latest();
    return syncInsights().filter(i => {
      if (!i || i.kind === 'unassigned' || i.trashed) return false;
      if (!Array.isArray(i.conditions) || !i.conditions.length) return false;
      const d = insightDistance(i, e);
      return d != null && d > 0 && d <= 1;
    });
  }

  /* ============================================================
     Hidden carousel state (per local day) & helped store
     ============================================================ */

  function getHidden() {
    const today = todayKey();
    const h = LS.get(KEYS.hidden, null);
    if (!h || h.date !== today) return { date: today, cards: {}, block: false };
    return { date: today, cards: (h.cards && typeof h.cards === 'object') ? h.cards : {}, block: !!h.block };
  }
  function saveHidden(h) { LS.set(KEYS.hidden, h); }

  function helpedMap() {
    const m = LS.get(KEYS.helped, {});
    return (m && typeof m === 'object' && !Array.isArray(m)) ? m : {};
  }
  function helpedList(id) {
    const arr = helpedMap()[id];
    return Array.isArray(arr) ? arr.slice() : [];
  }
  function addHelped(id, iso) {
    const m = helpedMap();
    const arr = Array.isArray(m[id]) ? m[id].slice() : [];
    arr.push(iso || new Date().toISOString());
    m[id] = arr;
    LS.set(KEYS.helped, m);
    return arr.slice();
  }
  function removeHelped(id, iso) {
    const m = helpedMap();
    let arr = Array.isArray(m[id]) ? m[id].slice() : [];
    if (iso != null) {
      const at = arr.lastIndexOf(iso);
      if (at !== -1) arr.splice(at, 1);
    } else if (arr.length) {
      arr.pop();
    }
    if (arr.length) m[id] = arr; else delete m[id];
    LS.set(KEYS.helped, m);
    return arr.slice();
  }
  function toggleHelped(id) {
    const arr = helpedList(id);
    let added;
    if (arr.length) { removeHelped(id); added = false; }
    else { addHelped(id); added = true; }
    const left = helpedList(id).length;
    return { added, count: left, array: helpedList(id) };
  }
  const HELP_LABEL = 'Мне помогло';

  /* ============================================================
     Theme
     ============================================================ */

  function getTheme() {
    const t = LS.get(KEYS.theme, 'system');
    return (t === 'light' || t === 'dark' || t === 'system') ? t : 'system';
  }
  function applyTheme() {
    const pref = getTheme();
    const prefersDark = !!(window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches);
    const dark = pref === 'dark' || (pref === 'system' && prefersDark);
    document.documentElement.dataset.theme = dark ? 'dark' : 'light';
    document.documentElement.dataset.themeMode = pref;
    const meta = document.querySelector('meta[name="theme-color"]');
    if (meta) meta.setAttribute('content', dark ? '#171C18' : '#FAF7F2');
  }
  function setTheme(value) {
    LS.set(KEYS.theme, value);
    applyTheme();
    const r = parseRoute();
    if (r.split('?')[0] === 'settings') render(r);
  }

  /* ============================================================
     Toast, dialog, routing state
     ============================================================ */

  let toastTimer = null;
  function toast(text, actionLabel, action) {
    if (!toastLayer) return;
    toastLayer.innerHTML = `<div class="toast" role="status"><span>${esc(text)}</span>${actionLabel ? `<button type="button" data-toast-action>${esc(actionLabel)}</button>` : ''}</div>`;
    const btn = toastLayer.querySelector('[data-toast-action]');
    if (btn) {
      btn.addEventListener('click', () => {
        clearTimeout(toastTimer);
        toastLayer.innerHTML = '';
        if (typeof action === 'function') action();
      });
    }
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { if (toastLayer) toastLayer.innerHTML = ''; }, actionLabel ? 5200 : 2800);
  }

  function closeDialog() { if (sheetLayer) sheetLayer.innerHTML = ''; }

  function confirmDialog(opts) {
    if (!sheetLayer) return;
    sheetLayer.innerHTML = `<div class="dialog-layer">
      <div class="dialog-scrim" onclick="gmCloseDialog()"></div>
      <div class="dialog" role="dialog" aria-modal="true" aria-labelledby="dlg-title" aria-describedby="dlg-text">
        <h2 id="dlg-title">${esc(opts.title)}</h2>
        <p id="dlg-text">${esc(opts.text || '')}</p>
        <div class="dialog-actions">
          <button type="button" class="btn-primary btn-block" id="dlg-keep">${esc(opts.confirmLabel || 'Продолжить')}</button>
          <button type="button" class="btn-ghost btn-block" id="dlg-drop">${esc(opts.cancelLabel || 'Отмена')}</button>
        </div>
      </div>
    </div>`;
    const keep = document.getElementById('dlg-keep');
    const drop = document.getElementById('dlg-drop');
    if (keep) {
      keep.addEventListener('click', () => { closeDialog(); if (typeof opts.onKeep === 'function') opts.onKeep(); });
      keep.focus({ preventScroll: true });
    }
    if (drop) {
      drop.addEventListener('click', () => { closeDialog(); if (typeof opts.onDrop === 'function') opts.onDrop(); });
    }
  }

  const ROOTS = ['feed', 'summary', 'library', 'settings'];
  const LIBRARY_PATHS = ['library', 'new', 'detail', 'conditions', 'search', 'trash'];

  let currentRoute = null;
  let lastRoot = 'feed';
  let lastNonMenu = 'feed';
  let menuOrigin = null;

  function normalizeRoute(route) {
    let r = String(route == null ? '' : route).trim();
    r = r.replace(/^#/, '').replace(/^\/+/, '');
    return r || 'feed';
  }

  function parseRoute() {
    let h = location.hash || '';
    if (h.indexOf('#/') === 0) h = h.slice(2);
    else if (h.indexOf('#') === 0) h = h.slice(1);
    h = h.replace(/^\/+/, '');
    return h || 'feed';
  }

  function go(route) {
    route = normalizeRoute(route);
    if (route === 'menu') { openMenu(); return; }
    const hash = '#/' + route;
    if (location.hash === hash) render(route);
    else location.hash = hash;
  }

  function replaceRoute(route) {
    route = normalizeRoute(route);
    if (location.hash !== '#/' + route) {
      try { history.replaceState(null, '', '#/' + route); } catch (e) { location.hash = '#/' + route; }
    }
    render(route);
  }

  function backTo(route) { replaceRoute(route || lastRoot || 'feed'); }

  /* ---------- menu ---------- */

  function openMenu() {
    if (currentRoute && currentRoute !== 'menu') menuOrigin = currentRoute;
    if (!menuOrigin || menuOrigin === 'menu') menuOrigin = lastNonMenu || 'feed';
    try { history.replaceState(null, '', '#/menu'); } catch (e) { location.hash = '#/menu'; }
    render('menu');
  }

  function closeMenu() {
    const back = (menuOrigin && menuOrigin !== 'menu') ? menuOrigin : (lastRoot || 'feed');
    menuOrigin = null;
    replaceRoute(back);
  }

  function toggleMenu() {
    if (parseRoute() === 'menu') closeMenu();
    else openMenu();
  }

  function chooseCreate(route) {
    const origin = (menuOrigin && menuOrigin !== 'menu') ? menuOrigin : (lastRoot || 'feed');
    menuOrigin = null;
    window.gmReturnRoute = origin.split('?')[0];
    go(route);
  }

  /* ---------- scroll memory ---------- */

  const scrollMap = new Map();

  function saveScrollFromDom() {
    if (!app) return;
    const nodes = app.querySelectorAll('[data-scroll-route]');
    Array.prototype.forEach.call(nodes, node => {
      const r = node.getAttribute('data-scroll-route');
      if (r) scrollMap.set(r, node.scrollTop);
    });
  }

  function restoreScroll(route) {
    const saved = scrollMap.get(route) || 0;
    const apply = () => {
      const node = app.querySelector(`[data-scroll-route="${route.replace(/"/g, '\\"')}"]`);
      if (node) node.scrollTop = saved;
    };
    requestAnimationFrame(apply);
  }

  /* ============================================================
     Icon-button helpers & bottom navigation
     ============================================================ */

  function bottomNav(active) {
    const item = (route, label, ic, key) => {
      const on = active === key;
      return `<button type="button" class="nav-item${on ? ' active' : ''}" onclick="go('${route}')"${on ? ' aria-current="page"' : ''}>
        <span class="nav-ic">${icon(ic)}</span><span class="nav-label">${label}</span>
      </button>`;
    };
    return `<nav class="nav" aria-label="Разделы">
      ${item('feed', 'Лента', 'home', 'feed')}
      ${item('summary', 'Сводка', 'bar_chart', 'summary')}
      <button type="button" class="nav-plus" onclick="toggleMenu()" aria-label="Создать запись или инсайт" aria-haspopup="dialog" aria-expanded="${currentRoute === 'menu'}">${icon('add')}</button>
      ${item('library', 'Инсайты', 'lightbulb_outline', 'library')}
      ${item('settings', 'Настройки', 'settings', 'settings')}
    </nav>`;
  }

  function feedTopbar() {
    return `<header class="topbar feed-top">
      <div class="brandrow">
        <span class="brand">${icon('auto_awesome', 'xs')}<span>GoodMood</span></span>
        <button type="button" class="text-button trash-link" onclick="go('diary-trash')">${icon('delete_outline', 'sm')}Корзина</button>
      </div>
      <h1>Дневник</h1>
      <p class="sub">Твои записи — в твоём ритме</p>
    </header>`;
  }

  function rootTopbar(title, sub) {
    return `<header class="topbar">
      <div class="brandrow">
        <span class="brand">${icon('auto_awesome', 'xs')}<span>GoodMood</span></span>
        <span class="date-pill">${esc(todayPill())}</span>
      </div>
      <h1>${esc(title)}</h1>
      ${sub ? `<p class="sub">${esc(sub)}</p>` : ''}
    </header>`;
  }

  function nestedTopbar(title, backRoute, eyebrow) {
    return `<header class="topbar nested">
      <div class="nested-row">
        <button type="button" class="icon-btn" aria-label="Назад" onclick="backTo('${esc(backRoute)}')">${icon('arrow_back')}</button>
        <div class="nested-titles">
          <span class="eyebrow">${esc(eyebrow || 'GoodMood')}</span>
          <h1 class="nested-title">${esc(title)}</h1>
        </div>
      </div>
    </header>`;
  }

  function screenHtml(route, topbar, body, navKey) {
    return `<section class="screen${navKey ? ' has-nav' : ''}">
      ${topbar}
      <main class="content" data-scroll-route="${esc(route)}">${body}</main>
      ${navKey ? bottomNav(navKey) : ''}
    </section>`;
  }

  function errorScreen(title, text) {
    return `<section class="screen">
      <header class="topbar nested">
        <div class="nested-row">
          <button type="button" class="icon-btn" aria-label="Назад" onclick="go('feed')">${icon('arrow_back')}</button>
          <div class="nested-titles"><span class="eyebrow">GoodMood</span><h1 class="nested-title">${esc(title)}</h1></div>
        </div>
      </header>
      <main class="content" data-scroll-route="missing">
        <div class="card empty">
          <div class="empty-ic">${icon('info')}</div>
          <h3>Здесь пока пусто</h3>
          <p class="muted">${esc(text)}</p>
          <button type="button" class="btn-primary" onclick="go('feed')">${icon('arrow_back', 'sm')}Вернуться в ленту</button>
        </div>
      </main>
    </section>`;
  }

  /* ============================================================
     Shared content pieces
     ============================================================ */

  function helpButton(id, helped) {
    const count = helpedList(id).length;
    const on = helped == null ? count > 0 : !!helped;
    return `<button type="button" class="help-btn${on ? ' on' : ''}" aria-pressed="${on ? 'true' : 'false'}" aria-label="Мне помогло${count ? ', отметок: ' + count : ''}" onclick="event.stopPropagation(); toggleHelpedUi(this,'${esc(id)}')">${icon('thumb_up', 'sm')}<span class="help-label">${HELP_LABEL}</span>${count ? `<span class="help-count">${count}</span>` : ''}</button>`;
  }

  function scaleChip(key, label, value) {
    return `<span class="scale-chip sc-${key}">${label} <b>${value == null ? '—' : value}</b></span>`;
  }

  function toggleHelpedUi(btn, id) {
    const res = toggleHelped(id);
    if (btn) {
      btn.classList.toggle('on', res.count > 0);
      btn.setAttribute('aria-pressed', res.count > 0 ? 'true' : 'false');
      btn.setAttribute('aria-label', HELP_LABEL + (res.count ? ', отметок: ' + res.count : ''));
      let badge = btn.querySelector('.help-count');
      if (res.count > 0) {
        if (!badge) {
          badge = document.createElement('span');
          badge.className = 'help-count';
          btn.appendChild(badge);
        }
        badge.textContent = String(res.count);
      } else if (badge) {
        badge.remove();
      }
    }
    toast(res.added ? 'Отмечено: мысль помогла' : 'Отметка отменена');
  }

  function gmCardKey(e, route) {
    if (e.target !== e.currentTarget) return;
    if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); go(route); }
  }

  /* ============================================================
     Feed
     ============================================================ */

  function orderedExact() {
    const list = exactInsights();
    if (!list.length) return [];
    const shift = dayOfYear(new Date()) % list.length;
    return list.slice(shift).concat(list.slice(0, shift));
  }

  function insightCard(i, e) {
    const reason = reasonText(i, e);
    return `<article class="insight-card" tabindex="0" role="button" onclick="go('detail/${esc(i.id)}')" onkeydown="gmCardKey(event,'detail/${esc(i.id)}')" aria-label="Открыть мысль">
      <div class="card-top">
        <span class="reason">${esc(reason)}</span>
        <button type="button" class="icon-btn hide-card" aria-label="Скрыть мысль на сегодня" onclick="event.stopPropagation(); hideInsight('${esc(i.id)}')">${icon('close', 'sm')}</button>
      </div>
      <p class="insight-text">${esc(i.text)}</p>
      <div class="insight-foot">
        ${helpButton(i.id)}
        <span class="read-more">Читать ${icon('chevron_right', 'xs')}</span>
      </div>
    </article>`;
  }

  function carouselSection(list, e) {
    const when = `${fmtDayLabel(new Date(e.at)).toLowerCase()}, ${fmtTime(new Date(e.at))}`;
    return `<section class="section carousel-section" aria-labelledby="sec-help">
      <div class="section-head">
        <div>
          <h2 id="sec-help">Сейчас может помочь</h2>
          <p class="section-sub">Основа — последняя запись: ${esc(when)}</p>
        </div>
      </div>
      <div class="carousel" id="carousel" onscroll="gmCarouselScroll(this)" aria-label="Точные совпадения с последней записью">
        ${list.map(i => insightCard(i, e)).join('')}
      </div>
      <div class="carousel-foot">
        <div class="dots" id="carousel-dots" aria-hidden="true">${list.map((_, k) => `<span class="dot${k === 0 ? ' active' : ''}"></span>`).join('')}</div>
        <div class="foot-actions">
          <button type="button" class="text-button compact" onclick="go('matches')">Все совпадения ${icon('chevron_right', 'xs')}</button>
          <button type="button" class="text-button compact subtle" onclick="hideInsightBlock()">${icon('visibility_off', 'xs')}Скрыть блок</button>
        </div>
      </div>
    </section>`;
  }

  function gmCarouselScroll(el) {
    const card = el.querySelector('.insight-card');
    if (!card) return;
    const step = card.getBoundingClientRect().width + 12;
    if (step <= 0) return;
    const idx = Math.max(0, Math.round(el.scrollLeft / step));
    const dots = document.getElementById('carousel-dots');
    if (!dots) return;
    Array.prototype.forEach.call(dots.children, (d, k) => d.classList.toggle('active', k === Math.min(idx, dots.children.length - 1)));
  }

  function rerenderIf(paths) {
    const r = parseRoute();
    const p = r.split('?')[0];
    if (paths.indexOf(p) !== -1) render(p);
  }

  function hideInsight(id) {
    const h = getHidden();
    h.cards[id] = true;
    saveHidden(h);
    rerenderIf(['feed']);
    toast('Мысль скрыта до завтра', 'Отменить', () => {
      const x = getHidden();
      delete x.cards[id];
      saveHidden(x);
      rerenderIf(['feed']);
    });
  }

  function hideInsightBlock() {
    const h = getHidden();
    h.block = true;
    saveHidden(h);
    rerenderIf(['feed']);
    toast('Блок скрыт до завтра', 'Отменить', () => {
      const x = getHidden();
      x.block = false;
      saveHidden(x);
      rerenderIf(['feed']);
    });
  }

  /* ---------- chart ---------- */

  function latestValue(key) {
    for (let k = 0; k < entries.length; k++) {
      if (entries[k] && entries[k][key] != null) return entries[k][key];
    }
    return null;
  }

  function chartSvg(tall) {
    const W = 288;
    const H = tall ? 156 : 136;
    const top = 12;
    const bottom = tall ? 118 : 100;
    const left = 18;
    const right = 280;
    const base = startOfDay(new Date());
    const days = [];
    for (let k = 0; k < 7; k++) days.push(addDays(base, k - 6));
    const X = k => left + (right - left) * (k / 6);
    const Y = v => bottom - (bottom - top) * (Math.max(0, Math.min(10, v)) / 10);

    const byDay = days.map(d => {
      const k = dayKey(d);
      const list = entries.filter(e => dayKey(new Date(e.at)) === k)
        .sort((a, b) => new Date(a.at) - new Date(b.at));
      return list.length ? list[list.length - 1] : null;
    });

    let out = '';
    /* today's band */
    out += `<rect x="${(X(6) - 15).toFixed(1)}" y="${top - 5}" width="30" height="${bottom - top + 10}" rx="11" fill="var(--soft)" opacity=".65"/>`;
    /* grid */
    [0, 5, 10].forEach(v => {
      out += `<line x1="${left - 4}" x2="${right + 5}" y1="${Y(v).toFixed(1)}" y2="${Y(v).toFixed(1)}" stroke="var(--line)" stroke-width="1"${v === 5 ? ' stroke-dasharray="3 5"' : ''}/>`;
    });

    const defs = [
      ['anxiety', 'var(--c-anxiety)'],
      ['energy', 'var(--c-energy)'],
      ['mood', 'var(--c-mood)']
    ];
    defs.forEach(([key, col]) => {
      const pts = [];
      byDay.forEach((e, k) => { if (e && e[key] != null) pts.push([X(k), Y(e[key]), k]); });
      if (pts.length > 1) {
        out += `<polyline points="${pts.map(p => p[0].toFixed(1) + ',' + p[1].toFixed(1)).join(' ')}" fill="none" stroke="${col}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>`;
      }
      pts.forEach(p => {
        const today = p[2] === 6;
        out += `<circle cx="${p[0].toFixed(1)}" cy="${p[1].toFixed(1)}" r="${today ? 4.1 : 3.1}" fill="var(--surface)" stroke="${col}" stroke-width="2.1"/>`;
      });
    });

    /* x labels */
    days.forEach((d, k) => {
      out += `<text x="${X(k).toFixed(1)}" y="${H - 7}" text-anchor="middle"${k === 6 ? ' class="today"' : ''}>${WEEKDAYS_SHORT[d.getDay()]}</text>`;
    });

    return `<svg class="chart-svg" viewBox="0 0 ${W} ${H}" role="img" aria-label="График настроения, энергии и тревоги за последние 7 дней">${out}</svg>`;
  }

  function legendHtml() {
    const items = [
      ['mood', 'Настроение', 'var(--c-mood)'],
      ['energy', 'Энергия', 'var(--c-energy)'],
      ['anxiety', 'Тревога', 'var(--c-anxiety)']
    ];
    return items.map(([k, label, col]) => {
      const v = latestValue(k);
      return `<span class="legend-item"><span class="legend-dot" style="background:${col}"></span><span>${label}</span><b>${v == null ? '—' : v}</b></span>`;
    }).join('');
  }

  function chartSection() {
    return `<section class="section" aria-labelledby="sec-chart">
      <div class="section-head">
        <h2 id="sec-chart">Динамика</h2>
        <span class="count-chip">7 дней</span>
      </div>
      <div class="card chart-card">
        ${chartSvg(true)}
        <div class="legend-head"><span class="muted small">Последняя запись за день</span></div>
        <div class="legend">${legendHtml()}</div>
      </div>
    </section>`;
  }

  /* Compact 7-day mood line for the feed; the full chart lives in «Сводка». */
  function compactChartSvg() {
    const W = 288;
    const H = 44;
    const top = 6;
    const bottom = 34;
    const left = 10;
    const right = 278;
    const base = startOfDay(new Date());
    const days = [];
    for (let k = 0; k < 7; k++) days.push(addDays(base, k - 6));
    const X = k => left + (right - left) * (k / 6);
    const Y = v => bottom - (bottom - top) * (Math.max(0, Math.min(10, v)) / 10);
    const pts = [];
    days.forEach((d, k) => {
      const key = dayKey(d);
      const list = entries.filter(e => dayKey(new Date(e.at)) === key).sort((a, b) => new Date(a.at) - new Date(b.at));
      const e = list[list.length - 1];
      if (e && e.mood != null) pts.push([X(k), Y(e.mood), k]);
    });
    let out = `<line x1="${left}" x2="${right}" y1="${Y(0)}" y2="${Y(0)}" stroke="var(--line)" stroke-width="1"/>`;
    if (pts.length > 1) {
      out += `<polyline points="${pts.map(p => p[0].toFixed(1) + ',' + p[1].toFixed(1)).join(' ')}" fill="none" stroke="var(--c-mood)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>`;
    }
    pts.forEach(p => {
      const last = p[2] === 6;
      out += `<circle cx="${p[0].toFixed(1)}" cy="${p[1].toFixed(1)}" r="${last ? 3.8 : 2.5}" fill="${last ? 'var(--c-mood)' : 'var(--surface)'}" stroke="var(--c-mood)" stroke-width="2"/>`;
    });
    return `<svg class="compact-chart" viewBox="0 0 ${W} ${H}" role="img" aria-label="Настроение за последние 7 дней">${out}</svg>`;
  }

  function summaryPreviewCard() {
    return `<section class="section" aria-label="Сводка за 7 дней">
      <button type="button" class="card summary-preview" onclick="go('summary')" aria-label="Открыть сводку за 7 дней">
        <span class="preview-head"><span class="preview-title">Сводка</span><span class="preview-open">7 дней ${icon('chevron_right', 'xs')}</span></span>
        ${compactChartSvg()}
      </button>
    </section>`;
  }

  /* ---------- entries list ---------- */

  function entryCardHtml(e) {
    const d = new Date(e.at);
    const wd = WEEKDAYS_SHORT[d.getDay()];
    const when = `${fmtDayLabel(d)}, ${fmtTime(d)}`;
    const sleepTxt = e.sleepH == null ? '—' : `${e.sleepH} ч ${pad(e.sleepM == null ? 0 : e.sleepM)} мин`;
    const opt = v => v == null ? '—' : String(v);
    const noteHtml = e.note
      ? `<p class="entry-note clamp2">${esc(e.note)}</p>`
      : '';
    const fullNote = e.note
      ? `<p class="note-full">${esc(e.note)}</p>`
      : '<p class="note-full muted">Без заметки</p>';
    return `<article class="card entry" id="entry-${esc(e.id)}">
      <div class="entry-head" role="button" tabindex="0" aria-expanded="false" aria-controls="entry-more-${esc(e.id)}" onclick="toggleEntry('${esc(e.id)}')" onkeydown="gmEntryKey(event,'${esc(e.id)}')">
        <div class="date-band" aria-hidden="true"><span class="d">${d.getDate()}</span><span class="w">${esc(wd)}</span></div>
        <div class="entry-main">
          <div class="entry-meta"><span class="entry-when">${esc(when)}</span><span class="entry-chev">${icon('expand_more', 'sm')}</span></div>
          <div class="scale-row">
            ${scaleChip('mood', 'Настроение', e.mood)}
            ${scaleChip('energy', 'Энергия', e.energy)}
            ${scaleChip('anxiety', 'Тревога', e.anxiety)}
          </div>
          ${noteHtml}
        </div>
      </div>
      <div class="entry-more" id="entry-more-${esc(e.id)}" hidden>
        ${fullNote}
        <dl class="facts">
          <div><dt>Сон</dt><dd>${esc(sleepTxt)}</dd></div>
          <div><dt>Фокус</dt><dd>${opt(e.focus)}</dd></div>
          <div><dt>Агрессия</dt><dd>${opt(e.aggression)}</dd></div>
        </dl>
        <div class="entry-foot">
          <span class="added muted">Добавлено ${esc(fmtDateYear(new Date(e.createdAt || e.at)))}, ${esc(fmtTime(new Date(e.createdAt || e.at)))}</span>
          <button type="button" class="text-button compact danger" onclick="event.stopPropagation(); askTrashEntry('${esc(e.id)}')">${icon('delete_outline', 'xs')}В корзину</button>
        </div>
      </div>
    </article>`;
  }

  function toggleEntry(id) {
    const card = document.getElementById('entry-' + id);
    if (!card) return;
    const open = !card.classList.contains('open');
    card.classList.toggle('open', open);
    const more = card.querySelector('.entry-more');
    if (more) more.hidden = !open;
    const head = card.querySelector('.entry-head');
    if (head) head.setAttribute('aria-expanded', open ? 'true' : 'false');
  }

  function gmEntryKey(e, id) {
    if (e.target !== e.currentTarget) return;
    if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); toggleEntry(id); }
  }

  function entriesSection() {
    if (!entries.length) {
      return `<section class="section" aria-label="Записи">
        <div class="card empty">
          <div class="empty-ic">${icon('edit_note')}</div>
          <h3>Пока нет записей</h3>
          <p class="muted">Отметьте, как вы себя чувствуете. Это займёт меньше минуты.</p>
          <button type="button" class="btn-primary" onclick="go('entry')">${icon('add', 'sm')}Новая запись</button>
        </div>
      </section>`;
    }
    return `<section class="section" aria-labelledby="sec-entries">
      <div class="section-head">
        <h2 id="sec-entries">Записи</h2>
        <span class="count-chip">${entries.length}</span>
      </div>
      <div class="entry-list">${entries.map(entryCardHtml).join('')}</div>
    </section>`;
  }

  function feedBody() {
    const hidden = getHidden();
    const e = latest();
    const allExact = e ? orderedExact() : [];
    const list = allExact.filter(i => !hidden.cards[i.id]);
    const showCarousel = !!e && !hidden.block && list.length > 0;
    return `<div class="feed-cta">
        <button type="button" class="btn-primary new-entry" onclick="go('entry')">${icon('add', 'sm')}<span>Новая запись</span></button>
      </div>
      ${showCarousel ? carouselSection(list, e) : ''}
      ${summaryPreviewCard()}
      ${entriesSection()}`;
  }

  /* ============================================================
     Matches (vertical list: exact first, then near)
     ============================================================ */

  function matchCard(i, e, kind) {
    return `<article class="card match-card" tabindex="0" role="button" onclick="go('detail/${esc(i.id)}')" onkeydown="gmCardKey(event,'detail/${esc(i.id)}')" aria-label="Открыть мысль">
      ${condChipsHtml(i, e)}
      <p class="match-text">${esc(i.text)}</p>
      <div class="insight-foot">
        ${helpButton(i.id)}
        <span class="read-more">Читать ${icon('chevron_right', 'xs')}</span>
      </div>
    </article>`;
  }

  function matchesBody() {
    const e = latest();
    if (!e) {
      return `<div class="section first"><div class="card empty">
        <div class="empty-ic">${icon('edit_note')}</div>
        <h3>Пока не из чего выбирать</h3>
        <p class="muted">Подборка опирается на последнюю запись. Создайте её — и здесь появятся подходящие мысли.</p>
        <button type="button" class="btn-primary" onclick="go('entry')">${icon('add', 'sm')}Новая запись</button>
      </div></div>`;
    }
    /* Same daily order as the feed carousel so the first card and the first exact match agree. */
    const exact = orderedExact();
    const near = nearInsights();
    const d = new Date(e.at);
    const when = `${fmtDayLabel(d).toLowerCase()}, ${fmtTime(d)}`;
    return `<div class="card basis-card">
        <div class="basis-head">
          <span class="list-ic soft">${icon('edit_note')}</span>
          <div class="list-txt">
            <div class="list-title">Основа подбора</div>
            <div class="list-sub">Последняя запись · ${esc(when)}</div>
          </div>
        </div>
        <div class="scale-row">
          ${scaleChip('mood', 'Настроение', e.mood)}
          ${scaleChip('energy', 'Энергия', e.energy)}
          ${scaleChip('anxiety', 'Тревога', e.anxiety)}
          ${e.focus != null ? scaleChip('focus', 'Фокус', e.focus) : ''}
        </div>
        <p class="basis-note muted">${icon('info', 'xs')}<span>Точные — все шкалы внутри диапазонов. У похожих одна или несколько оценок выходят за границы на один балл. Нужны все выбранные шкалы.</span></p>
      </div>
      <section class="section" aria-labelledby="sec-exact">
        <div class="section-head"><h2 id="sec-exact">Точные совпадения</h2><span class="count-chip">${exact.length}</span></div>
        ${exact.length
          ? exact.map(i => matchCard(i, e, 'exact')).join('')
          : '<div class="card empty small"><p class="muted">Сегодня точных совпадений нет.</p></div>'}
      </section>
      <section class="section" aria-labelledby="sec-near">
        <div class="section-head"><h2 id="sec-near">Похожие</h2><span class="count-chip">${near.length}</span></div>
        <p class="section-sub near-sub">Одна или несколько оценок выходят за границы на один балл. Показываются только здесь — по запросу.</p>
        ${near.length
          ? near.map(i => matchCard(i, e, 'near')).join('')
          : '<div class="card empty small"><p class="muted">Похожих мыслей сегодня нет.</p></div>'}
      </section>
      <p class="foot-note muted center">Мысли, которым не хватает данных для подбора, остаются в библиотеке.</p>`;
  }

  /* ============================================================
     Summary
     ============================================================ */

  function summaryBody() {
    const base = startOfDay(new Date());
    const week = entries.filter(e => {
      const diff = Math.round((base - startOfDay(new Date(e.at))) / 86400000);
      return diff >= 0 && diff <= 6;
    });
    const avg = key => {
      const vals = week.filter(e => e[key] != null).map(e => e[key]);
      return vals.length ? vals.reduce((a, b) => a + b, 0) / vals.length : null;
    };
    const mood = avg('mood');
    const energy = avg('energy');
    const anxiety = avg('anxiety');

    const sleepEntries = week.filter(e => e.sleepH != null);
    const sleepMin = sleepEntries.length
      ? sleepEntries.reduce((a, e) => a + e.sleepH * 60 + (e.sleepM || 0), 0) / sleepEntries.length
      : null;
    const sleepTxt = sleepMin == null ? null : `${Math.floor(sleepMin / 60)} ч ${pad(Math.round(sleepMin % 60))} мин`;

    const stat = (label, val, key, col) => `<div class="stat" style="--sc:${col}">
      <div class="stat-label"><span class="legend-dot" style="background:${col}"></span>${label}</div>
      <div class="stat-value">${fmtAvg(val)}<span>/10</span></div>
      <div class="stat-bar"><span style="width:${val == null ? 0 : Math.max(4, val * 10)}%"></span></div>
    </div>`;

    return `<section class="section first" aria-labelledby="sec-avg">
        <div class="card avg-card">
          <div class="card-head">
            <h2 id="sec-avg">Средние за 7 дней</h2>
            <span class="count-chip">${week.length} ${plural(week.length, ['запись', 'записи', 'записей'])}</span>
          </div>
          <div class="stat-grid">
            ${stat('Настроение', mood, 'mood', 'var(--c-mood)')}
            ${stat('Энергия', energy, 'energy', 'var(--c-energy)')}
            ${stat('Тревога', anxiety, 'anxiety', 'var(--c-anxiety)')}
          </div>
          <p class="avg-note muted">Средние помогают заметить ритм, но не оценивают день.</p>
        </div>
      </section>
      ${chartSection()}
      ${sleepTxt ? `<section class="section">
        <div class="card sleep-card">
          <span class="list-ic soft">${icon('bedtime')}</span>
          <div class="list-txt">
            <div class="list-title">Сон</div>
            <div class="list-sub">В среднем ${sleepTxt} · ${sleepEntries.length} ${plural(sleepEntries.length, ['ночь', 'ночи', 'ночей'])}</div>
          </div>
        </div>
      </section>` : ''}`;
  }

  /* ============================================================
     Settings
     ============================================================ */

  function settingsBody() {
    const theme = getTheme();
    const segBtn = (val, label) => `<button type="button" class="${theme === val ? 'on' : ''}" aria-pressed="${theme === val}" onclick="setTheme('${val}')">${label}</button>`;
    const themeSub = theme === 'system' ? 'Как в системе' : (theme === 'dark' ? 'Тёмная' : 'Светлая');

    return `<section class="section first">
        <h2 class="section-label">Оформление</h2>
        <div class="card list-card">
          <div class="list-block">
            <div class="list-row static">
              <span class="list-ic">${icon(theme === 'dark' ? 'dark_mode' : 'light_mode')}</span>
              <div class="list-txt"><div class="list-title">Тема</div><div class="list-sub">${themeSub}</div></div>
            </div>
            <div class="seg" role="group" aria-label="Тема оформления">
              ${segBtn('system', 'Система')}${segBtn('light', 'Светлая')}${segBtn('dark', 'Тёмная')}
            </div>
          </div>
          <div class="list-row static">
            <span class="list-ic">${icon('language')}</span>
            <div class="list-txt">
              <div class="list-title">Язык интерфейса</div>
              <div class="list-sub">Русский · в прототипе только RU</div>
            </div>
            <span class="chip">RU</span>
          </div>
        </div>
      </section>
      <section class="section">
        <h2 class="section-label">Как работает подбор</h2>
        <div class="card info-card">
          <p><b>Точное совпадение.</b> Все оценки последней записи попали в диапазоны мысли. Только такие мысли попадают в ленту.</p>
          <p><b>Похожие.</b> Одна или несколько оценок выходят за границы на один балл. Нужны все выбранные шкалы. Они видны только в подборке по запросу.</p>
          <p><b>Без догадок.</b> Пропущенные шкалы не заменяются, средние не используются, порядок карточек не зависит от того, что вы открывали.</p>
        </div>
      </section>
      <section class="section">
        <h2 class="section-label">Прототип</h2>
        <div class="card list-card">
          <button type="button" class="list-row" onclick="resetDemo()">
            <span class="list-ic">${icon('refresh')}</span>
            <div class="list-txt"><div class="list-title">Сбросить демо-данные</div><div class="list-sub">Вернуть исходные записи, скрытия и отметки «Помогло»</div></div>
          </button>
        </div>
        <p class="foot-note muted">GoodMood · офлайн-прототип. Данные остаются в этом браузере.</p>
      </section>`;
  }

  function snapshotDemo() {
    const snap = {};
    Object.keys(KEYS).forEach(k => {
      if (k === 'theme') return;
      try { snap[KEYS[k]] = localStorage.getItem(KEYS[k]); } catch (e) { snap[KEYS[k]] = null; }
    });
    return snap;
  }

  function restoreDemo(snap) {
    Object.keys(snap).forEach(key => {
      try {
        if (snap[key] == null) localStorage.removeItem(key);
        else localStorage.setItem(key, snap[key]);
      } catch (e) { /* ignore */ }
    });
    entries = loadEntries();
    diaryTrash = loadDiaryTrash();
    syncInsights();
    const r = parseRoute();
    render(r);
  }

  function resetDemo() {
    const snap = snapshotDemo();
    LS.remove(KEYS.entries);
    LS.remove(KEYS.hidden);
    LS.remove(KEYS.helped);
    LS.remove(KEYS.diaryTrash);
    entries = seedEntries();
    diaryTrash = seedDiaryTrash();
    syncInsights();
    const r = parseRoute();
    render(r);
    toast('Демо-данные сброшены', 'Отменить', () => restoreDemo(snap));
  }

  /* ============================================================
     Diary trash (entries, separate from insight trash)
     ============================================================ */

  function seedDiaryTrash() {
    const base = startOfDay(new Date());
    const day = addDays(base, -4);
    const at = isoAt(day, 20, 10);
    return [{
      id: 'e0',
      at,
      createdAt: at,
      trashedAt: new Date(new Date(at).getTime() + 3600000).toISOString(),
      mood: 5, energy: 5, anxiety: 5,
      focus: null, aggression: null,
      sleepH: 7, sleepM: 0,
      note: 'Спокойный вечер: закрыла ноутбук пораньше и дочитала книгу.'
    }];
  }

  function loadDiaryTrash() {
    const stored = LS.get(KEYS.diaryTrash, null);
    return Array.isArray(stored) ? stored.slice() : seedDiaryTrash();
  }

  let diaryTrash = loadDiaryTrash();

  function askTrashEntry(id) {
    const e = entries.find(x => x.id === id);
    if (!e) return;
    confirmDialog({
      title: 'Переместить запись в корзину?',
      text: 'Запись можно будет восстановить в «Корзине записей». В подборе она участвовать перестанет.',
      confirmLabel: 'Оставить в дневнике',
      cancelLabel: 'В корзину',
      onDrop: () => {
        entries = entries.filter(x => x.id !== id);
        diaryTrash.unshift(Object.assign({}, e, { trashedAt: new Date().toISOString() }));
        LS.set(KEYS.entries, entries);
        LS.set(KEYS.diaryTrash, diaryTrash);
        syncInsights();
        render('feed');
        toast('Запись перемещена в корзину', 'Открыть', () => go('diary-trash'));
      }
    });
  }

  function restoreTrashEntry(id, ev) {
    if (ev && ev.stopPropagation) ev.stopPropagation();
    const idx = diaryTrash.findIndex(x => x.id === id);
    if (idx === -1) return;
    const item = diaryTrash.splice(idx, 1)[0];
    delete item.trashedAt;
    entries.push(item);
    entries.sort((a, b) => new Date(b.at) - new Date(a.at));
    LS.set(KEYS.entries, entries);
    LS.set(KEYS.diaryTrash, diaryTrash);
    syncInsights();
    const r = parseRoute();
    render(r.split('?')[0] === 'diary-trash' ? 'diary-trash' : r);
    toast('Запись восстановлена');
  }

  function diaryTrashBody() {
    if (!diaryTrash.length) {
      return `<div class="section first"><div class="card empty">
        <div class="empty-ic">${icon('delete_outline')}</div>
        <h3>В корзине пусто</h3>
        <p class="muted">Перемещённые сюда записи можно вернуть в дневник.</p>
        <button type="button" class="btn-primary" onclick="go('feed')">${icon('arrow_back', 'sm')}К дневнику</button>
      </div></div>`;
    }
    return `<p class="lead">Эти записи убраны из дневника и не участвуют в подборе. Любую можно вернуть.</p>
      <div class="trash-list">${diaryTrash.map(e => {
        const d = new Date(e.at);
        const trashed = e.trashedAt ? new Date(e.trashedAt) : null;
        return `<article class="card trash-entry">
          <div class="trash-head">
            <div class="date-band" aria-hidden="true"><span class="d">${d.getDate()}</span><span class="w">${esc(WEEKDAYS_SHORT[d.getDay()])}</span></div>
            <div class="entry-main">
              <div class="entry-when">${esc(fmtDayLabel(d))}, ${esc(fmtTime(d))}</div>
              ${trashed ? `<div class="muted small">Перемещена ${esc(fmtDateShort(trashed))}, ${esc(fmtTime(trashed))}</div>` : ''}
            </div>
          </div>
          <div class="scale-row trash-scales">
            ${scaleChip('mood', 'Настроение', e.mood)}
            ${scaleChip('energy', 'Энергия', e.energy)}
            ${scaleChip('anxiety', 'Тревога', e.anxiety)}
          </div>
          ${e.note ? `<p class="note-full trash-note">${esc(e.note)}</p>` : ''}
          <button type="button" class="btn-secondary restore-btn" onclick="restoreTrashEntry('${esc(e.id)}', event)">${icon('restore', 'sm')}Восстановить в дневник</button>
        </article>`;
      }).join('')}</div>`;
  }

  /* ============================================================
     Entry form
     ============================================================ */

  const SCALES = [
    { key: 'mood', label: 'Настроение', color: 'var(--c-mood)', soft: 'var(--soft)' },
    { key: 'energy', label: 'Энергия', color: 'var(--c-energy)', soft: 'var(--soft-peach)' },
    { key: 'anxiety', label: 'Тревога', color: 'var(--c-anxiety)', soft: 'var(--soft-lilac)' }
  ];

  function freshDraft() {
    const now = new Date();
    return {
      date: todayKey(),
      timeH: now.getHours(),
      timeM: now.getMinutes(),
      mood: null,
      energy: null,
      anxiety: null,
      focus: null,
      aggression: null,
      sleepH: null,
      sleepM: null,
      note: '',
      extraOpen: false,
      keypad: null
    };
  }

  let entryDraft = freshDraft();

  /* ---------- event date & time (readable Russian, D16) ---------- */

  let pickerMonth = null;

  function parseDraftDate() {
    const p = String(entryDraft.date || '').split('-').map(Number);
    if (p.length === 3 && p[0] && p[1] && p[2]) return new Date(p[0], p[1] - 1, p[2]);
    return startOfDay(new Date());
  }

  function draftDateLabel() {
    const d = parseDraftDate();
    const diff = Math.round((startOfDay(new Date()) - startOfDay(d)) / 86400000);
    const full = fmtDateYear(d);
    if (diff === 0) return `Сегодня, ${full}`;
    if (diff === 1) return `Вчера, ${full}`;
    if (diff === 2) return `Позавчера, ${full}`;
    return full;
  }

  function hourOptions24() {
    let h = '';
    for (let i = 0; i < 24; i++) h += `<option value="${i}"${entryDraft.timeH === i ? ' selected' : ''}>${pad(i)}</option>`;
    return h;
  }

  function minuteOptions60() {
    let h = '';
    for (let i = 0; i < 60; i++) h += `<option value="${i}"${entryDraft.timeM === i ? ' selected' : ''}>${pad(i)}</option>`;
    return h;
  }

  function entrySetTime(part, raw) {
    const v = Number(raw);
    if (isNaN(v)) return;
    if (part === 'h') entryDraft.timeH = Math.max(0, Math.min(23, Math.round(v)));
    else entryDraft.timeM = Math.max(0, Math.min(59, Math.round(v)));
  }

  function updateDateFieldDom() {
    const label = document.getElementById('entry-date-label');
    if (label) label.textContent = draftDateLabel();
    const btn = document.getElementById('entry-date-btn');
    if (btn) btn.setAttribute('aria-label', 'Изменить дату записи: ' + draftDateLabel());
  }

  function closeDatePicker() {
    pickerMonth = null;
    if (sheetLayer) sheetLayer.innerHTML = '';
  }

  function renderDatePicker() {
    if (!sheetLayer || !pickerMonth) return;
    const y = pickerMonth.getFullYear();
    const m = pickerMonth.getMonth();
    const today = startOfDay(new Date());
    const selK = entryDraft.date || todayKey();
    const first = new Date(y, m, 1);
    const offset = (first.getDay() + 6) % 7; /* Monday first */
    const daysIn = new Date(y, m + 1, 0).getDate();
    const canNext = y < today.getFullYear() || (y === today.getFullYear() && m < today.getMonth());
    const cells = [];
    for (let i = 0; i < offset; i++) cells.push('<span class="cal-cell is-empty" aria-hidden="true"></span>');
    for (let day = 1; day <= daysIn; day++) {
      const d = new Date(y, m, day);
      const k = dayKey(d);
      const future = d > today;
      const isSel = k === selK;
      const isToday = k === dayKey(today);
      cells.push(`<button type="button" class="cal-day${isSel ? ' is-sel' : ''}${isToday ? ' is-today' : ''}"${future ? ' disabled' : ''} aria-pressed="${isSel}" aria-label="${esc(fmtDateYear(d))}${future ? ', недоступно' : ''}" onclick="gmPickDay(${day})">${day}</button>`);
    }
    const yest = addDays(today, -1);
    sheetLayer.innerHTML = `<div class="menu-layer picker-layer">
      <div class="menu-scrim" onclick="closeDatePicker()"></div>
      <div class="menu-sheet date-sheet" role="dialog" aria-modal="true" aria-labelledby="cal-title" tabindex="-1">
        <div class="sheet-handle" aria-hidden="true"></div>
        <div class="cal-head">
          <button type="button" class="icon-btn cal-prev" aria-label="Предыдущий месяц" onclick="gmPickerShift(-1)">${icon('chevron_right')}</button>
          <h2 id="cal-title">${MONTHS_NOM[m]} ${y}</h2>
          <button type="button" class="icon-btn" aria-label="Следующий месяц"${canNext ? '' : ' disabled'} onclick="gmPickerShift(1)">${icon('chevron_right')}</button>
        </div>
        <div class="cal-quick">
          <button type="button" class="chip-btn${selK === dayKey(today) ? ' active' : ''}" onclick="gmPickDateKey('${dayKey(today)}')">Сегодня</button>
          <button type="button" class="chip-btn${selK === dayKey(yest) ? ' active' : ''}" onclick="gmPickDateKey('${dayKey(yest)}')">Вчера</button>
        </div>
        <div class="cal-week" aria-hidden="true"><span>Пн</span><span>Вт</span><span>Ср</span><span>Чт</span><span>Пт</span><span>Сб</span><span>Вс</span></div>
        <div class="cal-grid" role="group" aria-label="Дни месяца">${cells.join('')}</div>
        <button type="button" class="sheet-cancel" onclick="closeDatePicker()">Отмена</button>
      </div>
    </div>`;
    requestAnimationFrame(() => {
      const sheet = sheetLayer.querySelector('.date-sheet');
      if (sheet) sheet.focus({ preventScroll: true });
    });
  }

  function openDatePicker() {
    const d = parseDraftDate();
    pickerMonth = new Date(d.getFullYear(), d.getMonth(), 1);
    renderDatePicker();
  }

  function gmPickerShift(delta) {
    if (!pickerMonth) return;
    const next = new Date(pickerMonth.getFullYear(), pickerMonth.getMonth() + delta, 1);
    const now = new Date();
    if (next.getTime() > new Date(now.getFullYear(), now.getMonth(), 1).getTime()) return;
    pickerMonth = next;
    renderDatePicker();
  }

  function gmPickDay(day) {
    if (!pickerMonth) return;
    const d = new Date(pickerMonth.getFullYear(), pickerMonth.getMonth(), day);
    if (d > startOfDay(new Date())) return;
    entryDraft.date = dayKey(d);
    closeDatePicker();
    updateDateFieldDom();
  }

  function gmPickDateKey(key) {
    entryDraft.date = key;
    closeDatePicker();
    updateDateFieldDom();
  }

  function hoursOptions() {
    let h = '<option value="">—</option>';
    for (let i = 0; i <= 12; i++) h += `<option value="${i}"${entryDraft.sleepH === i ? ' selected' : ''}>${i}</option>`;
    return h;
  }

  function minuteOptions() {
    let h = '<option value="">—</option>';
    for (let i = 0; i < 60; i += 5) {
      h += `<option value="${i}"${entryDraft.sleepM === i ? ' selected' : ''}>${pad(i)}</option>`;
    }
    return h;
  }

  function optionalOptions(key) {
    let h = '<option value="">— не выбрано</option>';
    for (let i = 0; i <= 10; i++) h += `<option value="${i}"${entryDraft[key] === i ? ' selected' : ''}>${i}</option>`;
    return h;
  }

  function scaleFieldHtml(s) {
    const v = entryDraft[s.key];
    const pct = v == null ? 50 : v * 10;
    const open = entryDraft.keypad === s.key;
    const keys = [];
    for (let i = 0; i <= 10; i++) {
      keys.push(`<button type="button" class="key-btn${v === i ? ' sel' : ''}" onclick="entrySetScale('${s.key}', ${i}, 'keypad')">${i}</button>`);
    }
    return `<div class="card scale-field${v != null ? ' set' : ''}" data-scale="${s.key}" style="--sc:${s.color};--sc-soft:${s.soft};--p:${pct}">
      <div class="scale-head">
        <div>
          <div class="scale-name" id="lbl-${s.key}">${s.label}</div>
          <div class="scale-state" id="state-${s.key}">${v == null ? 'Не выбрано · 0–10' : 'Выбрано · 0–10'}</div>
        </div>
        <button type="button" class="scale-value-btn${v == null ? ' unset' : ''}" id="val-${s.key}" aria-label="Точное значение: ${s.label}" aria-describedby="lbl-${s.key}" aria-expanded="${open}" onclick="entryKeypad('${s.key}')">${v == null ? '—' : v}</button>
      </div>
      <input type="range" class="slider${v == null ? ' unset' : ''}" id="rng-${s.key}" min="0" max="10" step="1" value="${v == null ? 5 : v}" aria-label="${s.label}, от 0 до 10" oninput="entrySetScale('${s.key}', this.value, 'slider')">
      <div class="keypad" id="pad-${s.key}" ${open ? '' : 'hidden'} role="group" aria-label="${s.label}: выберите значение от 0 до 10">${keys.join('')}</div>
    </div>`;
  }

  function entryBody() {
    return `<p class="lead">Отметьте три шкалы — этого достаточно. Остальное можно добавить, если хочется.</p>
      <div class="card form-card">
        <div class="field-label">${icon('calendar', 'sm')}Когда это было</div>
        <button type="button" class="date-field" id="entry-date-btn" onclick="openDatePicker()" aria-label="Изменить дату записи: ${esc(draftDateLabel())}" aria-haspopup="dialog">
          <span class="date-txt">
            <span class="date-main" id="entry-date-label">${esc(draftDateLabel())}</span>
            <span class="date-sub">Дата события · не позже сегодня</span>
          </span>
          <span class="chev">${icon('expand_more', 'sm')}</span>
        </button>
        <div class="time-row">
          <span class="sub-label time-label">Время события</span>
          <div class="time-selects">
            <span class="select-wrap time-select"><select class="select" data-time="h" aria-label="Часы события" onchange="entrySetTime('h', this.value)">${hourOptions24()}</select></span>
            <span class="time-colon" aria-hidden="true">:</span>
            <span class="select-wrap time-select"><select class="select" data-time="m" aria-label="Минуты события" onchange="entrySetTime('m', this.value)">${minuteOptions60()}</select></span>
          </div>
        </div>
      </div>
      <div id="entry-error" class="form-error" role="alert"></div>
      ${SCALES.map(scaleFieldHtml).join('')}
      <div class="card form-card">
        <div class="field-label">${icon('bedtime', 'sm')}Сон<span class="optional-tag">необязательно</span></div>
        <div class="sleep-row">
          <label class="field"><span class="sub-label">Часы</span><span class="select-wrap"><select class="select" data-sleep="h" aria-label="Часы сна" onchange="entrySetSleep('h', this.value)">${hoursOptions()}</select></span></label>
          <label class="field"><span class="sub-label">Минуты</span><span class="select-wrap"><select class="select" data-sleep="m" aria-label="Минуты сна" onchange="entrySetSleep('m', this.value)">${minuteOptions()}</select></span></label>
        </div>
      </div>
      <div class="card form-card optional-card">
        <button type="button" class="disclosure" id="extra-toggle" aria-expanded="${entryDraft.extraOpen ? 'true' : 'false'}" aria-controls="extra-fields" onclick="entryToggleExtra()">
          <span class="disclosure-title">${icon('tune', 'sm')}Дополнительно<span class="optional-tag">необязательно</span></span>
          <span class="entry-chev">${icon('expand_more', 'sm')}</span>
        </button>
        <div id="extra-fields" class="extra-fields" ${entryDraft.extraOpen ? '' : 'hidden'}>
          <label class="field"><span class="sub-label">Фокус</span><span class="select-wrap"><select class="select" aria-label="Фокус" onchange="entrySetOptional('focus', this.value)">${optionalOptions('focus')}</select></span></label>
          <label class="field"><span class="sub-label">Агрессия</span><span class="select-wrap"><select class="select" aria-label="Агрессия" onchange="entrySetOptional('aggression', this.value)">${optionalOptions('aggression')}</select></span></label>
          <p class="hint muted">«—» значит «не выбрано». Ноль — это отдельное значение.</p>
        </div>
      </div>
      <div class="card form-card">
        <label class="field-label" for="entry-note">${icon('description', 'sm')}Заметка<span class="optional-tag">необязательно</span></label>
        <textarea id="entry-note" class="textarea" rows="4" placeholder="Что произошло, что помогло, о чём думали…" oninput="entrySetNote(this.value)">${esc(entryDraft.note)}</textarea>
      </div>
      <div class="form-actions">
        <button type="button" class="btn-primary btn-block" onclick="entrySave()">${icon('check', 'sm')}Сохранить запись</button>
        <p class="form-foot muted">Запись останется на этом устройстве.</p>
      </div>`;
  }

  function entryScreenHtml() {
    return `<section class="screen">
      <header class="topbar nested">
        <div class="nested-row">
          <button type="button" class="icon-btn" aria-label="Назад" onclick="entryBack()">${icon('arrow_back')}</button>
          <div class="nested-titles">
            <span class="eyebrow">Дневник</span>
            <h1 class="nested-title">Новая запись</h1>
          </div>
        </div>
      </header>
      <main class="content" data-scroll-route="entry">${entryBody()}</main>
    </section>`;
  }

  function entryScaleField(key) {
    return app.querySelector(`.scale-field[data-scale="${key}"]`);
  }

  function entryKeypad(key) {
    const was = entryDraft.keypad === key;
    entryDraft.keypad = was ? null : key;
    const fields = app.querySelectorAll('.scale-field');
    Array.prototype.forEach.call(fields, field => {
      const k = field.getAttribute('data-scale');
      const pad = field.querySelector('.keypad');
      if (pad) pad.hidden = !(entryDraft.keypad === k);
      const btn = field.querySelector('.scale-value-btn');
      if (btn) btn.setAttribute('aria-expanded', entryDraft.keypad === k ? 'true' : 'false');
    });
    if (!was) {
      const field = entryScaleField(key);
      const pad = field && field.querySelector('.keypad');
      if (pad) {
        Array.prototype.forEach.call(pad.querySelectorAll('.key-btn'), b => b.classList.toggle('sel', entryDraft[key] != null && b.textContent === String(entryDraft[key])));
        if (pad.scrollIntoView) {
          try { pad.scrollIntoView({ block: 'nearest', behavior: 'smooth' }); } catch (e) { pad.scrollIntoView(); }
        }
      }
    }
  }

  function entrySetScale(key, raw, source) {
    const v = Math.round(Number(raw));
    if (isNaN(v) || v < 0 || v > 10) return;
    entryDraft[key] = v;
    entryDraft.keypad = null;
    const field = entryScaleField(key);
    if (!field) return;
    field.classList.add('set');
    field.classList.remove('missing');
    field.style.setProperty('--p', String(v * 10));
    const rng = field.querySelector('.slider');
    if (rng) { rng.value = String(v); rng.classList.remove('unset'); }
    const valBtn = field.querySelector('.scale-value-btn');
    if (valBtn) { valBtn.textContent = String(v); valBtn.classList.remove('unset'); valBtn.setAttribute('aria-expanded', 'false'); }
    const state = field.querySelector('.scale-state');
    if (state) state.textContent = 'Выбрано · 0–10';
    const pad = field.querySelector('.keypad');
    if (pad) {
      pad.hidden = true;
      Array.prototype.forEach.call(pad.querySelectorAll('.key-btn'), b => b.classList.toggle('sel', b.textContent === String(v)));
    }
    const err = app.querySelector('#entry-error');
    if (err) err.classList.remove('show');
  }

  function entrySetSleep(part, raw) {
    const v = raw === '' ? null : Number(raw);
    if (part === 'h') {
      entryDraft.sleepH = v;
      if (v == null) {
        entryDraft.sleepM = null;
        const mSel = app.querySelector('select[data-sleep="m"]');
        if (mSel) mSel.value = '';
      }
    } else {
      entryDraft.sleepM = v;
      if (v != null && entryDraft.sleepH == null) {
        entryDraft.sleepH = 0;
        const hSel = app.querySelector('select[data-sleep="h"]');
        if (hSel) hSel.value = '0';
      }
    }
  }

  function entrySetOptional(key, raw) {
    entryDraft[key] = raw === '' ? null : Number(raw);
  }

  function entrySetNote(value) {
    entryDraft.note = value;
  }

  function entryToggleExtra() {
    entryDraft.extraOpen = !entryDraft.extraOpen;
    const panel = app.querySelector('#extra-fields');
    const btn = app.querySelector('#extra-toggle');
    if (panel) panel.hidden = !entryDraft.extraOpen;
    if (btn) btn.setAttribute('aria-expanded', entryDraft.extraOpen ? 'true' : 'false');
  }

  function entryIsDirty() {
    return entryDraft.mood != null || entryDraft.energy != null || entryDraft.anxiety != null ||
      entryDraft.focus != null || entryDraft.aggression != null ||
      entryDraft.sleepH != null || entryDraft.sleepM != null ||
      String(entryDraft.note || '').trim() !== '';
  }

  function entryBack() {
    if (!entryIsDirty()) {
      entryDraft = freshDraft();
      backTo(lastRoot || 'feed');
      return;
    }
    confirmDialog({
      title: 'Выйти без сохранения?',
      text: 'Введённые значения не сохранятся. Можно вернуться и продолжить ввод.',
      confirmLabel: 'Продолжить ввод',
      cancelLabel: 'Отбросить',
      onKeep: () => {
        const note = app.querySelector('#entry-note');
        if (note) note.focus({ preventScroll: true });
      },
      onDrop: () => {
        entryDraft = freshDraft();
        backTo(lastRoot || 'feed');
      }
    });
  }

  function entrySave() {
    const missing = SCALES.filter(s => entryDraft[s.key] == null);
    const err = app.querySelector('#entry-error');
    if (missing.length) {
      missing.forEach(s => {
        const f = entryScaleField(s.key);
        if (f) f.classList.add('missing');
      });
      if (err) {
        err.textContent = 'Отметьте настроение, энергию и тревогу. Сдвиньте ползунок или нажмите на число и выберите значение точно.';
        err.classList.add('show');
      }
      const first = entryScaleField(missing[0].key);
      if (first && first.scrollIntoView) {
        try { first.scrollIntoView({ block: 'center', behavior: 'smooth' }); } catch (e) { first.scrollIntoView(); }
      }
      return;
    }

    const chosen = parseDraftDate();
    const now = new Date();
    const at = new Date(chosen.getFullYear(), chosen.getMonth(), chosen.getDate(), entryDraft.timeH, entryDraft.timeM, 0, 0);
    if (at.getTime() > now.getTime()) at.setTime(now.getTime());

    const sleepH = entryDraft.sleepH == null ? null : entryDraft.sleepH;
    const sleepM = sleepH == null ? null : (entryDraft.sleepM == null ? 0 : entryDraft.sleepM);

    const entry = {
      id: 'e' + Date.now().toString(36),
      at: at.toISOString(),
      createdAt: new Date().toISOString(),
      mood: entryDraft.mood,
      energy: entryDraft.energy,
      anxiety: entryDraft.anxiety,
      focus: entryDraft.focus,
      aggression: entryDraft.aggression,
      sleepH,
      sleepM,
      note: String(entryDraft.note || '').trim()
    };

    entries.push(entry);
    entries.sort((a, b) => new Date(b.at) - new Date(a.at));
    LS.set(KEYS.entries, entries);
    syncInsights();
    entryDraft = freshDraft();
    replaceRoute('feed');
    toast('Запись сохранена');
  }

  /* ============================================================
     Screen builders
     ============================================================ */

  function buildScreen(route) {
    const path = route.split('?')[0];
    if (path === 'feed') {
      return { html: screenHtml('feed', feedTopbar(), feedBody(), 'feed'), nav: true };
    }
    if (path === 'diary-trash') {
      return { html: screenHtml('diary-trash', nestedTopbar('Корзина записей', 'feed', 'Дневник'), diaryTrashBody(), null), nav: false };
    }
    if (path === 'summary') {
      return { html: screenHtml('summary', rootTopbar('Сводка', 'Спокойный взгляд на неделю — без оценок'), summaryBody(), 'summary'), nav: true };
    }
    if (path === 'settings') {
      return { html: screenHtml('settings', rootTopbar('Настройки', 'Тихо, локально, по-вашему'), settingsBody(), 'settings'), nav: true };
    }
    if (path === 'matches') {
      return { html: screenHtml('matches', nestedTopbar('Подборка', lastRoot || 'feed', 'По запросу'), matchesBody(), null), nav: false };
    }
    if (path === 'entry') {
      return { html: entryScreenHtml(), nav: false };
    }
    if (LIBRARY_PATHS.indexOf(path.split('/')[0]) !== -1) {
      let out = '';
      if (typeof window.library === 'function') {
        try { out = window.library(route); } catch (err) {
          if (window.console && console.error) console.error('library(route) failed:', err);
          out = '';
        }
      }
      if (!out) out = errorScreen('Не удалось открыть раздел', 'Вернитесь в ленту и попробуйте ещё раз.');
      return { html: out, nav: path === 'library' };
    }
    return { html: errorScreen('Экран не найден', 'Такого раздела пока нет. Можно вернуться в ленту.'), nav: false };
  }

  function focusSheet() {
    requestAnimationFrame(() => {
      const sheet = app.querySelector('.menu-sheet');
      if (sheet) sheet.focus({ preventScroll: true });
    });
  }

  function menuLayerHtml() {
    return `<div class="menu-layer">
      <div class="menu-scrim" onclick="closeMenu()"></div>
      <div class="menu-sheet" role="dialog" aria-modal="true" aria-labelledby="menu-title" tabindex="-1">
        <div class="sheet-handle" aria-hidden="true"></div>
        <div class="sheet-head">
          <div>
            <h2 id="menu-title">Что добавить?</h2>
            <p class="muted small">Выберите, с чего начать. Ввод можно отменить.</p>
          </div>
          <button type="button" class="icon-btn" aria-label="Закрыть меню" onclick="closeMenu()">${icon('close')}</button>
        </div>
        <button type="button" class="menu-option" onclick="chooseCreate('entry')">
          <span class="menu-ic soft">${icon('edit_note')}</span>
          <span class="menu-txt"><span class="menu-title">Запись</span><span class="menu-sub">Отметить настроение, энергию и тревогу</span></span>
          ${icon('chevron_right', 'sm')}
        </button>
        <button type="button" class="menu-option" onclick="chooseCreate('new')">
          <span class="menu-ic peach">${icon('lightbulb_outline')}</span>
          <span class="menu-txt"><span class="menu-title">Инсайт</span><span class="menu-sub">Сохранить мысль, которая поможет позже</span></span>
          ${icon('chevron_right', 'sm')}
        </button>
        <button type="button" class="sheet-cancel" onclick="closeMenu()">Отмена</button>
      </div>
    </div>`;
  }

  /* ============================================================
     Render
     ============================================================ */

  function setScrollAttr(route) {
    const node = app.querySelector('.content, .page');
    if (node && !node.hasAttribute('data-scroll-route')) node.setAttribute('data-scroll-route', route);
  }

  function render(route) {
    route = normalizeRoute(route);
    saveScrollFromDom();
    closeDialog();
    const path = route.split('?')[0];

    if (path === 'menu') {
      if (currentRoute && currentRoute !== 'menu') menuOrigin = currentRoute;
      if (!menuOrigin || menuOrigin === 'menu') menuOrigin = lastNonMenu || 'feed';
      const base = buildScreen(menuOrigin);
      app.innerHTML = base.html + menuLayerHtml();
      app.classList.add('menu-open');
      setScrollAttr(menuOrigin);
      document.body.dataset.nav = base.nav ? '1' : '0';
      restoreScroll(menuOrigin);
      currentRoute = 'menu';
      focusSheet();
      return;
    }

    menuOrigin = null;
    app.classList.remove('menu-open');

    const out = buildScreen(route);
    app.innerHTML = out.html;

    let nav = out.nav;

    if (path === 'library') {
      const screen = app.querySelector('.screen');
      if (screen && !screen.querySelector('.nav')) {
        screen.insertAdjacentHTML('beforeend', bottomNav('library'));
        screen.classList.add('has-nav');
        nav = true;
      }
    }

    setScrollAttr(route);
    document.body.dataset.nav = nav ? '1' : '0';
    restoreScroll(route);

    currentRoute = route;
    lastNonMenu = route;
    if (ROOTS.indexOf(path) !== -1) lastRoot = route;
  }

  /* ============================================================
     Global wiring
     ============================================================ */

  window.go = go;
  window.backTo = backTo;
  window.icon = icon;
  window.toast = toast;
  window.helpedList = helpedList;
  window.toggleHelped = toggleHelped;
  window.addHelped = addHelped;
  window.removeHelped = removeHelped;
  window.toggleHelpedUi = toggleHelpedUi;
  window.todayKey = todayKey;
  window.gmCloseDialog = closeDialog;
  window.toggleMenu = toggleMenu;
  window.closeMenu = closeMenu;
  window.openMenu = openMenu;
  window.chooseCreate = chooseCreate;
  window.gmCarouselScroll = gmCarouselScroll;
  window.hideInsight = hideInsight;
  window.hideInsightBlock = hideInsightBlock;
  window.gmCardKey = gmCardKey;
  window.toggleEntry = toggleEntry;
  window.gmEntryKey = gmEntryKey;
  window.setTheme = setTheme;
  window.resetDemo = resetDemo;
  window.entryBack = entryBack;
  window.entryKeypad = entryKeypad;
  window.entrySetScale = entrySetScale;
  window.entrySetTime = entrySetTime;
  window.openDatePicker = openDatePicker;
  window.closeDatePicker = closeDatePicker;
  window.gmPickerShift = gmPickerShift;
  window.gmPickDay = gmPickDay;
  window.gmPickDateKey = gmPickDateKey;
  window.askTrashEntry = askTrashEntry;
  window.restoreTrashEntry = restoreTrashEntry;
  window.entrySetSleep = entrySetSleep;
  window.entrySetOptional = entrySetOptional;
  window.entrySetNote = entrySetNote;
  window.entryToggleExtra = entryToggleExtra;
  window.entrySave = entrySave;
  window.gmInsights = function () { return syncInsights().slice(); };

  window.addEventListener('hashchange', () => { render(parseRoute()); });

  document.addEventListener('keydown', e => {
    if (e.key !== 'Escape') return;
    if (sheetLayer && sheetLayer.firstChild) { closeDialog(); return; }
    if (parseRoute().split('?')[0] === 'menu') closeMenu();
  });

  if (window.matchMedia) {
    const mq = window.matchMedia('(prefers-color-scheme: dark)');
    const onChange = () => {
      if (getTheme() !== 'system') return;
      applyTheme();
      const r = parseRoute();
      if (r.split('?')[0] === 'settings') render(r);
    };
    if (mq.addEventListener) mq.addEventListener('change', onChange);
    else if (mq.addListener) mq.addListener(onChange);
  }

  /* ============================================================
     Boot
     ============================================================ */

  applyTheme();
  if (!location.hash || location.hash === '#' || location.hash === '#/') {
    try { history.replaceState(null, '', '#/feed'); } catch (e) { /* ignore */ }
  }
  render(parseRoute());
})();
