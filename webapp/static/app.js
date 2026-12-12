// Hauptlogik: Seitenaufbau, Tabellenliste, Raster, Sortierung, Suche,
// SQL-Konsole, Tastaturkurzbefehle.

var S = {
  tables: {},        // Name -> Metadaten
  order: [],         // Anzeigereihenfolge der Domaenen
  table: null,       // aktuell gewaehlte Tabelle
  rows: [],
  columns: [],
  total: 0,
  search: '',
  sortColumn: '',
  candidates: {},    // Cache fuer Fremdschluessel-Auswahllisten
  metaLine: ''
};

// ------------------------------------------------------------------ Start
async function boot() {
  try {
    const h = await api('/api/health');
    $('#dbinfo').textContent = `${h.database} · ${h.schema} · ${h.tables} Tabellen · ${h.connect}`;
    $('#dbinfo').classList.remove('err');
  } catch (err) {
    $('#dbinfo').textContent = `Datenbank nicht erreichbar: ${err.message}`;
    $('#dbinfo').classList.add('err');
    toast('Datenbank nicht erreichbar', dbErrorToText(err), 'bad');
    return;
  }
  await loadSchema();
}

async function loadSchema() {
  const res = await api('/api/tables');
  S.tables = {};
  for (const t of res.tables) S.tables[t.name] = t;
  window.S_TABLES = S.tables;
  S.candidates = {};
  renderGroups($('#filter').value);
  const first = DOMAINS[0].tables.find((t) => S.tables[t]) || res.tables[0].name;
  await selectTable(first);
}

function renderGroups(filter = '') {
  const box = $('#groups');
  box.textContent = '';
  const known = new Set();
  let shown = 0;
  const wort = filter.trim().toLowerCase();
  const passt = (name) => {
    known.add(name);
    if (!S.tables[name]) return false;
    if (!wort) return true;
    return name.toLowerCase().includes(wort)
      || tableLabel(name).toLowerCase().includes(wort);
  };

  const gruppen = DOMAINS.map((g) => ({ title: g.title, tables: g.tables.filter(passt) }));
  // Tabellen, die in keiner Domuene stehen, nicht unter den Tisch fallen lassen.
  gruppen.push({ title: 'Weitere Tabellen',
    tables: Object.keys(S.tables).filter((t) => !known.has(t) && passt(t)) });

  for (const group of gruppen) {
    if (!group.tables.length) continue;
    shown += group.tables.length;
    box.append(el('div', { class: 'group-title' }, group.title));
    const nav = el('div', { class: 'nav' });
    for (const name of group.tables) {
      const btn = el('button', {
        title: name,
        'data-table': name,
        onclick: () => selectTable(name)
      }, tableLabel(name), el('span', { class: 'n' }, String(S.tables[name].row_count)));
      if (name === S.table) btn.classList.add('active');
      nav.append(btn);
    }
    box.append(nav);
  }
  if (!shown) box.append(el('div', { class: 'empty' }, 'Keine Tabelle gefunden'));
  const total = Object.values(S.tables).reduce((s, t) => s + t.row_count, 0);
  $('#counts').textContent = `${Object.keys(S.tables).length} Tabellen · ${total} Zeilen`;
}

// ---------------------------------------------------------------- Tabellen
async function selectTable(name) {
  // Der Suchbegriff gilt je Tabelle. Mitnehmen in die naechste Tabelle wuerde
  // dort ein leeres Raster ergeben, was als 'keine Daten' missverstanden wird.
  if (S.table !== name) {
    $('#search').value = '';
    S.search = '';
  }
  S.table = name;
  document.querySelectorAll('.nav button').forEach((b) => {
    b.classList.toggle('active', b.dataset.table === name);
  });
  $('#table-title').textContent = tableLabel(name);
  $('#table-meta').textContent = TABLE_INFO[name] || '';
  await reloadGrid();
}

async function reloadGrid() {
  if (!S.table) return;
  const params = new URLSearchParams({
    table: S.table, search: S.search, limit: '1000'
  });
  if (S.sortColumn) params.set('order', S.sortColumn);
  let data;
  try { data = await api(`/api/rows?${params}`); }
  catch (err) {
    toast('laden fehlgeschlagen', dbErrorToText(err), 'bad');
    return;
  }
  S.rows = data.rows;
  S.columns = data.columns;
  S.total = data.total;
  S.metaLine = data.meta_line;
  renderGrid();
}

function renderGrid() {
  const meta = S.tables[S.table];
  const head = $('#grid-head');
  head.textContent = '';
  const hrow = el('tr');
  for (const col of S.columns) {
    const info = (meta.columns || []).find((c) => c.name === col) || {};
    const th = el('th', {
      title: `${info.type || ''}${info.nullable ? '' : ' NOT NULL'} · ${col}`
    }, colLabel(meta, col));
    th.addEventListener('click', () => {
      S.sortColumn = (S.sortColumn === col ? '' : col);
      reloadGrid();
    });
    if ((meta.primary_key || []).includes(col)) th.append(el('span', { class: 'key' }, 'PK'));
    if (meta.foreign_keys.some((f) => f.columns.includes(col))) th.append(el('span', { class: 'key' }, 'FK'));
    if (S.sortColumn === col) th.append(el('span', { class: 'key' }, '↑'));
    th.append(el('span', { class: 'typ' }, shortType(info.type || '')));
    hrow.append(th);
  }
  head.append(hrow);

  const body = $('#grid-body');
  body.textContent = '';
  for (const row of S.rows) {
    const tr = el('tr', { onclick: () => openSheet(row) });
    for (const col of S.columns) {
      const info = (meta.columns || []).find((c) => c.name === col) || {};
      const shown = fmt(row[col], info.type);
      const td = el('td', {}, shown === null ? '–' : shown);
      if (shown === null) td.classList.add('null');
      if (isNumeric(info.type)) td.classList.add('num');
      if (shown !== null && String(shown).length > 34) {
        td.classList.add('long');
        td.title = String(shown);
      }
      tr.append(td);
    }
    body.append(tr);
  }
  $('#empty').classList.toggle('hidden', S.rows.length > 0);
  $('#empty').textContent = S.search
    ? `Keine Zeile passt zu „${S.search}“`
    : 'Tabelle ist leer – mit „Neu“ ersten Datensatz anlegen';
  $('#status-left').textContent =
    `${S.rows.length} von ${S.total} Zeilen` + (S.search ? ` · Suche „${S.search}“` : '');
  $('#status-right').textContent =
    (meta.primary_key.length
      ? 'Primärschlüssel: ' + meta.primary_key.map((c) => colLabel(meta, c)).join(', ')
      : 'ohne Primärschlüssel');
}

// ---------------------------------------------------------------- Sheet
async function createNew() {
  const meta = S.tables[S.table];
  if (!meta.primary_key.length) {
    toast('Neuer Datensatz', 'Diese Tabelle hat keinen Primärschlüssel – bitte SQL-Konsole nutzen');
    return;
  }
  await openSheet(null);
}

// ---------------------------------------------------------------- Konsole
function toggleConsole(show) {
  const box = $('#console');
  const open = show === undefined ? box.classList.contains('hidden') : show;
  box.classList.toggle('hidden', !open);
  $('#btn-console').classList.toggle('hidden', open);
  if (open) $('#sql-input').focus();
}

async function runSql() {
  const statement = $('#sql-input').value.trim();
  if (!statement) return;
  const out = $('#console-result');
  out.textContent = '';
  let res;
  try { res = await post('/api/sql', { statement }); }
  catch (err) {
    out.append(el('div', { class: 'alert' }, dbErrorToText(err)));
    return;
  }
  if (!res.columns.length) {
    out.append(el('div', { class: 'alert ok' }, `${res.rowcount} Zeile(n) geändert`));
    await refreshCounts();
    await reloadGrid();
    return;
  }
  const table = el('table', { class: 'mini' });
  table.append(el('tr', {}, ...res.columns.map((c) => el('th', {}, c))));
  for (const row of res.rows) table.append(el('tr', {}, ...res.columns.map((c) => el('td', {}, row[c] ?? '–'))));
  out.append(el('div', { class: 'muted' }, `${res.rows.length} Zeile(n)`), table);
}

async function refreshCounts() {
  const res = await api('/api/tables');
  for (const t of res.tables) {
    if (S.tables[t.name]) S.tables[t.name].row_count = t.row_count;
  }
  renderGroups($('#filter').value);
}

// ---------------------------------------------------------------- Handler
$('#btn-new').addEventListener('click', createNew);
$('#btn-refresh').addEventListener('click', async () => {
  await refreshCounts();
  await reloadGrid();
});
$('#btn-reconnect').addEventListener('click', async () => {
  try {
    await post('/api/reconnect', {});
    toast('Verbindung', 'Schema neu geladen', 'good');
    await boot();
  } catch (err) { toast('Neu verbinden', dbErrorToText(err), 'bad'); }
});
$('#btn-console').addEventListener('click', () => toggleConsole(true));
$('#console-close').addEventListener('click', () => toggleConsole(false));
$('#sql-presets').addEventListener('change', (ev) => {
  const key = ev.target.value;
  if (key && SQL_PRESETS[key]) $('#sql-input').value = SQL_PRESETS[key];
});
$('#sheet-close').addEventListener('click', closeSheet);
$('#sheet-save').addEventListener('click', saveSheet);
$('#sheet-delete').addEventListener('click', deleteSheet);
$('#sheet-reset').addEventListener('click', () => openSheet(sheetState.row));
$('#search').addEventListener('input', (ev) => {
  S.search = ev.target.value.trim();
  clearTimeout(S.timer);
  S.timer = setTimeout(reloadGrid, 250);
});
$('#filter').addEventListener('input', (ev) => renderGroups(ev.target.value));

document.addEventListener('keydown', (ev) => {
  const meta = ev.metaKey || ev.ctrlKey;
  if (ev.key === 'Escape') { closeSheet(); toggleConsole(false); }
  if (meta && ev.key === 's') { ev.preventDefault(); if (!$('#sheet').classList.contains('hidden')) saveSheet(); }
  if (meta && ev.key === 'Enter' && !$('#console').classList.contains('hidden')) { ev.preventDefault(); runSql(); }
  if (ev.key === '/' && !/input|textarea|select/i.test(document.activeElement.tagName)) {
    ev.preventDefault();
    $('#search').focus();
  }
  if (meta && ev.key === 'k') { ev.preventDefault(); toggleConsole(); }
});

boot();
