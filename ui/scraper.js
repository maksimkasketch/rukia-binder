/*
 * Rukia Binder — сборщик актуальных данных.
 *
 * Скрипт внедряется в скрытое окно WebView2 при нажатии «Обновить информацию».
 * Он выполняется прямо на сайте-источнике, поэтому проходит защиту от ботов
 * вместе с обычным браузером и не упирается в CORS.
 *
 * Режим работы задаёт хост через window.__RB_MODE: 'items', 'weapons' или 'rules'.
 * Результат уходит обратно в приложение кусками через chrome.webview.postMessage.
 */
(function () {
  if (window.__rbScraperLoaded) return;
  window.__rbScraperLoaded = true;

  var MODE = window.__RB_MODE || 'items';
  var CHUNK = 96000;

  function post(payload) {
    try { window.chrome.webview.postMessage(JSON.stringify(payload)); } catch (e) { /* хост недоступен */ }
  }
  function progress(done, total, label) { post({ rb: 'progress', done: done, total: total, label: label }); }
  function fail(message) { post({ rb: 'error', message: String(message && message.message || message) }); }

  function send(text) {
    var parts = Math.max(1, Math.ceil(text.length / CHUNK));
    for (var i = 0; i < parts; i++) {
      post({ rb: 'chunk', index: i, parts: parts, mode: MODE, body: text.substr(i * CHUNK, CHUNK) });
    }
  }

  function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }

  function fetchText(url) {
    return fetch(url, { credentials: 'include', headers: { 'Accept': 'text/html,*/*' } })
      .then(function (r) {
        if (!r.ok) throw new Error(r.status + ' ' + url);
        return r.text();
      });
  }

  async function fetchRetry(url, attempts) {
    var last;
    for (var i = 0; i < (attempts || 3); i++) {
      try { return await fetchText(url); } catch (e) { last = e; await wait(900 * (i + 1)); }
    }
    throw last;
  }

  /* ---------------------------------------------------------- предметы --- */

  function flightFromHtml(html) {
    var re = /self\.__next_f\.push\(\[1,("(?:[^"\\]|\\.)*")\]\)/g;
    var out = '', m;
    while ((m = re.exec(html))) { try { out += JSON.parse(m[1]); } catch (e) { /* пропуск */ } }
    return out;
  }

  function flightFromWindow() {
    if (!Array.isArray(self.__next_f)) return '';
    return self.__next_f.map(function (row) { return row && typeof row[1] === 'string' ? row[1] : ''; }).join('');
  }

  // Ищем объекты {"item":{…}} (или {"weapon":{…}}) в RSC-потоке и балансируем фигурные скобки.
  function extractItems(flight, key) {
    var out = [], idx = 0, marker = '{"' + (key || 'item') + '":{';
    while ((idx = flight.indexOf(marker, idx)) !== -1) {
      var start = idx + marker.length - 1, depth = 0, inStr = false, esc = false, end = -1;
      for (var i = start; i < flight.length; i++) {
        var ch = flight[i];
        if (esc) { esc = false; continue; }
        if (ch === '\\') { esc = true; continue; }
        if (inStr) { if (ch === '"') inStr = false; continue; }
        if (ch === '"') { inStr = true; continue; }
        if (ch === '{') depth++;
        else if (ch === '}') { depth--; if (depth === 0) { end = i + 1; break; } }
      }
      if (end === -1) break;
      try { out.push(JSON.parse(flight.slice(start, end))); } catch (e) { /* пропуск */ }
      idx = end;
    }
    return out;
  }

  function compactMarket(market) {
    if (!market || !market.servers || !market.servers.length) return null;
    var servers = market.servers.filter(function (s) { return isFinite(s.avg); });
    if (!servers.length) return null;
    var avg = Math.round(servers.reduce(function (a, s) { return a + s.avg; }, 0) / servers.length);
    return {
      avg: avg,
      min: Math.min.apply(null, servers.map(function (s) { return s.min; }).filter(isFinite)),
      max: Math.max.apply(null, servers.map(function (s) { return s.max; }).filter(isFinite)),
      sold: servers.reduce(function (a, s) { return a + (s.sold || 0); }, 0)
    };
  }

  function slimItem(raw) {
    var name = (raw.name || '').trim();
    var desc = (raw.description || '').trim();
    return {
      id: raw.id,
      name: name,
      desc: desc && desc !== name ? desc : '',
      info: (raw.editorDescription || '').trim(),
      image: raw.imageUrl || (raw.image ? 'https://files.fletcher-wiki.com/' + raw.image : ''),
      cats: (raw.categories || []).map(function (c) { return c.title; }),
      sources: (raw.sources || []).map(function (s) { return s.label; }),
      weight: raw.weight == null ? null : raw.weight,
      w: raw.width == null ? null : raw.width,
      h: raw.height == null ? null : raw.height,
      usable: !!raw.usable,
      tool: !!raw.isTool,
      melee: !!raw.isMelee,
      fast: !!raw.fastSlot,
      serial: !!raw.hasSerial,
      drop: !!raw.dropOnDeath,
      market: compactMarket(raw.market)
    };
  }

  async function scrapeItems() {
    var base = location.origin + '/majestic/items';
    var first = flightFromWindow() || flightFromHtml(document.documentElement.outerHTML);
    var meta = first.match(/"currentPage":(\d+),"totalPages":(\d+),"totalItems":(\d+)/);
    var totalPages = meta ? Number(meta[2]) : 1;
    var catsMatch = first.match(/"categories":\[\{"id":"[^"]+","title":"[^"]+","count":\d+\}[^\]]*\]/);
    var categories = [];
    if (catsMatch) { try { categories = JSON.parse('{' + catsMatch[0] + '}').categories; } catch (e) { /* пропуск */ } }

    var byId = new Map();
    var soak = function (flight) {
      extractItems(flight).forEach(function (it) { if (typeof it.id === 'number') byId.set(it.id, it); });
    };
    soak(first);
    progress(1, totalPages, 'Предметы');

    for (var page = 2; page <= totalPages; page++) {
      var html = await fetchRetry(base + '?page=' + page);
      soak(flightFromHtml(html));
      progress(page, totalPages, 'Предметы');
      await wait(90);
    }

    var items = Array.from(byId.values()).map(slimItem).sort(function (a, b) { return a.id - b.id; });
    send(JSON.stringify({
      source: base,
      updated: new Date().toISOString(),
      total: items.length,
      categories: categories.map(function (c) { return { title: c.title, count: c.count }; }),
      items: items
    }));
  }

  /* ----------------------------------------------------------- правила --- */

  var HEAD = 'HEAD';

  function textOf(html) {
    var box = document.createElement('div');
    box.innerHTML = html;
    return (box.textContent || '').replace(/​/g, '').replace(/[ \t ]+/g, ' ').trim();
  }

  function toLines(bbHtml) {
    var h = bbHtml
      .replace(/<div[^>]*text-align:\s*center[^>]*>([\s\S]*?)<\/div>/gi, function (_, inner) {
        return '\n' + HEAD + inner.replace(/<br\s*\/?>/gi, ' ').replace(/[\r\n]+/g, ' ') + '\n';
      })
      .replace(/<br\s*\/?>/gi, '\n')
      .replace(/<\/(p|div|li|tr|h[1-6])>/gi, '\n')
      .replace(/<li\b[^>]*>/gi, '\n- ')
      .replace(/<img[^>]*>/gi, '');
    return h.split('\n').map(function (line) {
      return { heading: line.indexOf(HEAD) !== -1, text: textOf(line.split(HEAD).join('')) };
    }).filter(function (l) { return l.text !== ''; });
  }

  var NUM_RE = /^(\d+(?:\.\d+)*)\.?\s+(.+)$/;
  var PUNISH_RE = /(PermBan|HardBan|GunBan|Ban\b|Mute|Demorgan|Warn|Kick|Jail|Предупрежд|Блокиров|Снятие|Выговор|Устное)/i;

  function splitPunish(text) {
    var cut = text.indexOf('|');
    if (cut === -1) return { text: text, punish: '' };
    var tail = text.slice(cut + 1).trim();
    if (!tail || tail.length > 220 || !PUNISH_RE.test(tail)) return { text: text, punish: '' };
    return { text: text.slice(0, cut).trim(), punish: tail.replace(/\s+/g, ' ') };
  }

  function parseDoc(bbHtml) {
    var lines = toLines(bbHtml), sections = [], section = null, rule = null;
    function pushSection(title) { section = { title: title, rules: [] }; sections.push(section); rule = null; }
    function ensureSection() { if (!section) pushSection('Общие положения'); return section; }

    lines.forEach(function (line) {
      if (line.heading && line.text.length <= 160) { pushSection(line.text); return; }
      var m = line.text.match(NUM_RE);
      if (m && m[1].indexOf('.') !== -1) {
        ensureSection();
        var parts = splitPunish(m[2].trim());
        rule = { num: m[1], text: parts.text, punish: parts.punish, notes: [] };
        section.rules.push(rule);
        return;
      }
      if (m && m[1].indexOf('.') === -1 && line.text.length < 120 && !/[.!?]$/.test(line.text)) {
        pushSection(line.text);
        return;
      }
      if (rule) { rule.notes.push(line.text); return; }
      ensureSection();
      var solo = splitPunish(line.text);
      rule = { num: '', text: solo.text, punish: solo.punish, notes: [] };
      section.rules.push(rule);
    });
    return sections.filter(function (s) { return s.rules.length; });
  }

  function parseThreadList(html) {
    var doc = new DOMParser().parseFromString(html, 'text/html');
    var out = [], seen = {};
    doc.querySelectorAll('.structItem-title').forEach(function (node) {
      var link = node.querySelector('a[href*="/threads/"]');
      var href = link ? link.getAttribute('href') : node.getAttribute('uix-href');
      var title = (link ? link.textContent : '').trim();
      if (!href || !title || seen[href]) return;
      seen[href] = 1;
      out.push({ url: new URL(href, location.origin).href, title: title });
    });
    return out;
  }

  function firstPostHtml(html) {
    var doc = new DOMParser().parseFromString(html, 'text/html');
    var body = doc.querySelector('.message-body .bbWrapper') || doc.querySelector('.bbWrapper');
    var time = doc.querySelector('.message-lastEdit time') || doc.querySelector('time');
    return { html: body ? body.innerHTML : '', date: time ? time.getAttribute('datetime') || '' : '' };
  }

  async function scrapeRules() {
    var indexes = [
      { key: 'general', title: 'Общие правила', url: location.origin + '/forums/general-server-rules/' },
      { key: 'state', title: 'Государственные организации', url: location.origin + '/forums/rules-of-state-organizations/' },
      { key: 'criminal', title: 'Криминальные организации', url: location.origin + '/forums/rules-of-criminal-organizations/' }
    ];
    var threads = [], seen = {};
    for (var index = 0; index < indexes.length; index++) {
      var indexHtml = location.pathname === new URL(indexes[index].url).pathname
        ? document.documentElement.outerHTML
        : await fetchRetry(indexes[index].url);
      var groupThreads = parseThreadList(indexHtml);
      for (var threadIndex = 0; threadIndex < groupThreads.length; threadIndex++) {
        var thread = groupThreads[threadIndex];
        if (seen[thread.url]) continue;
        seen[thread.url] = 1;
        thread.group = indexes[index].key;
        thread.groupTitle = indexes[index].title;
        threads.push(thread);
      }
    }

    var docs = [];
    for (var i = 0; i < threads.length; i++) {
      progress(i + 1, threads.length, 'Правила');
      var html = await fetchRetry(threads[i].url);
      var post = firstPostHtml(html);
      var sections = parseDoc(post.html);
      if (!sections.length) continue;
      docs.push({
        id: (threads[i].url.match(/\.(\d+)\/?$/) || ['', ''])[1],
        title: threads[i].title,
        url: threads[i].url,
        date: post.date,
        group: threads[i].group,
        groupTitle: threads[i].groupTitle,
        sections: sections
      });
      await wait(180);
    }

    send(JSON.stringify({
      source: indexes[0].url,
      sources: indexes,
      updated: new Date().toISOString(),
      total: docs.reduce(function (a, d) {
        return a + d.sections.reduce(function (b, s) { return b + s.rules.length; }, 0);
      }, 0),
      docs: docs
    }));
  }

  /* ------------------------------------------------------------ оружие --- */

  // Все единицы оружия лежат на одной странице /majestic/weapons, без пагинации.
  function slimWeapon(raw) {
    var dmg = function (v) { return v === null || v === undefined || v === '' ? null : v; };
    return {
      id: raw.id,
      hash: raw.hash || '',
      name: (raw.name || '').trim(),
      image: raw.imageUrl || (raw.image ? 'https://files.fletcher-wiki.com/' + raw.image : ''),
      weight: typeof raw.weight === 'number' ? Math.round(raw.weight) / 1000 : null,
      w: raw.width == null ? null : raw.width,
      h: raw.height == null ? null : raw.height,
      body: dmg(raw.damage && raw.damage.body),
      head: dmg(raw.damage && raw.damage.head),
      clip: raw.clipSize == null ? null : raw.clipSize,
      rate: raw.fireRate == null ? null : raw.fireRate,
      ammo: raw.ammo ? { id: raw.ammo.id, name: raw.ammo.name || '', image: raw.ammo.imageUrl || '' } : null,
      mods: (raw.modifiers || []).map(function (m) { return m && m.title; }).filter(Boolean),
      origins: (raw.origins || []).filter(function (o) { return o && o.title && o.title !== '-'; })
        .map(function (o) { return { type: o.type || 'all', title: o.title }; })
    };
  }

  // Основной способ — запрос данных Next.js (заголовок RSC: 1): тем же запросом сайт
  // сам подгружает раздел, ответ — чистые данные без вёрстки. Запасные — разбор уже
  // открытой страницы и обычная загрузка HTML.
  // Если сайт ещё показывает проверку «не бот ли вы», ждём и пробуем снова.
  function weaponsFrom(flight) {
    var byId = new Map();
    extractItems(flight || '', 'weapon').forEach(function (w) { if (typeof w.id === 'number') byId.set(w.id, w); });
    return Array.from(byId.values());
  }

  function fetchRsc(url) {
    return fetch(url, { credentials: 'include', headers: { 'RSC': '1' } }).then(function (r) {
      if (!r.ok) throw new Error(r.status + ' ' + url);
      return r.text();
    });
  }

  async function scrapeWeapons() {
    var base = location.origin + '/majestic/weapons';
    var notes = [];
    var raw = [];
    for (var attempt = 1; attempt <= 4 && !raw.length; attempt++) {
      progress(attempt - 1, 4, 'Оружие');
      var sources = [
        ['rsc', function () { return fetchRsc(base); }],
        ['страница', function () { return Promise.resolve(flightFromHtml(document.documentElement.outerHTML) || flightFromWindow()); }],
        ['html', function () { return fetchText(base).then(flightFromHtml); }]
      ];
      for (var i = 0; i < sources.length && !raw.length; i++) {
        try {
          var flight = await sources[i][1]();
          raw = weaponsFrom(flight);
          if (!raw.length) notes.push(sources[i][0] + ':' + (flight ? flight.length : 0));
        } catch (e) {
          notes.push(sources[i][0] + ':' + String(e && e.message || e).slice(0, 40));
        }
      }
      if (!raw.length) await wait(2500 * attempt);
    }
    if (!raw.length) {
      throw new Error('На странице не нашлось данных об оружии (' + document.title.slice(0, 40) + '; ' + notes.slice(-3).join(', ') + ')');
    }
    var weapons = raw.map(slimWeapon).sort(function (a, b) { return a.name.localeCompare(b.name, 'ru'); });
    progress(4, 4, 'Оружие');
    send(JSON.stringify({ source: base, updated: new Date().toISOString(), total: weapons.length, weapons: weapons }));
  }

  /* -------------------------------------------------------------- старт --- */

  function isGuardPage() {
    var html = document.documentElement.innerHTML;
    return html.length < 12000 && /slowAES|vddosw3data|aes\.min\.js/.test(html);
  }

  function start() {
    // Страница-заглушка защиты уже выставила cookie — перезагружаемся сразу,
    // не дожидаясь её собственного пятисекундного таймера.
    if (isGuardPage()) { setTimeout(function () { location.reload(); }, 250); return; }
    var job = MODE === 'rules' ? scrapeRules : MODE === 'weapons' ? scrapeWeapons : scrapeItems;
    Promise.resolve().then(job).catch(fail);
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start);
  else start();
})();
