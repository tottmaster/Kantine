// Detail-Maske (Sheet) rechts: ein Datensatz, alle Spalten, Fremdschluessel
// als Auswahllisten, Hinweise zu NOT NULL / CHECK / FK, Kinder-Zeilen.

var sheetState = { table: null, row: null, isNew: false, fields: {} };

function fksFor(tableName, column) {
  const meta = S.tables[tableName];
  return (meta.foreign_keys || []).filter((f) => f.columns.includes(column));
}

// Fuer eine Spalte wird die "eigene" Beziehung gewaehlt: mehrspaltige
// Beziehungen haben Vorrang, damit zusammengehoerende Schluessel immer
// gemeinsam geaendert werden.
function fkFor(tableName, column) {
  const list = fksFor(tableName, column);
  if (!list.length) return null;
  const composite = list.find((f) => f.columns.length > 1);
  if (composite) return composite;
  return list[0];
}

function checksFor(tableName, column) {
  const meta = S.tables[tableName];
  return (meta.checks || []).filter((c) => (c.columns || []).includes(column));
}

async function loadCandidates(tableName, column) {
  const key = `${tableName}.${column}`;
  if (S.candidates[key]) return S.candidates[key];
  try {
    const res = await api(`/api/candidates?table=${encodeURIComponent(tableName)}`
      + `&column=${encodeURIComponent(column)}`);
    S.candidates[key] = res.candidates;
    return res.candidates;
  } catch (err) {
    toast('Auswahlliste nicht geladen', dbErrorToText(err), 'bad');
    return [];
  }
}

// Der Backend-Reader liefert pro Fremdschluessel eine eigene Gruppe
// ({constraint, ref_table, ref_columns, rows}). Gewaehlt wird die Gruppe, die zu
// der Beziehung gehoert, fuer die das Feld gerade gebaut wird.
function candidateRows(groups, fk) {
  if (!Array.isArray(groups) || !groups.length) return [];
  const hit = groups.find((g) => g.constraint === fk.name)
    || groups.find((g) => g.ref_table === fk.ref_table);
  return (hit && hit.rows) || [];
}

async function openSheet(row) {
  const tableName = S.table;
  const meta = S.tables[tableName];
  sheetState = { table: tableName, row: row || null, isNew: !row, fields: {} };
  // Position der Zeile im Raster merken, damit Alt + hoch/runter weiterblaettert.
  const schluessel = meta.primary_key || [];
  S.rowIndex = (row && schluessel.length)
    ? S.rows.findIndex((r) => schluessel.every((c) => String(r[c]) === String(row[c])))
    : -1;

  $('#sheet-table').textContent = tableLabel(tableName);
  $('#sheet-title').textContent = sheetState.isNew
    ? 'Neuer Eintrag'
    : (meta.primary_key.length
      ? meta.primary_key.map((c) => `${colLabel(meta, c)} = ${fmt(row[c], colType(tableName, c))}`).join('  ·  ')
      : 'Datensatz');
  $('#sheet-delete').classList.toggle('hidden', sheetState.isNew);

  const body = $('#sheet-body');
  body.textContent = '';
  body.append(el('p', { class: 'hint' }, TABLE_INFO[tableName] || ''));
  if (RING_HINWEISE[tableName]) body.append(el('p', { class: 'hinweis' }, RING_HINWEISE[tableName]));

  for (const col of meta.columns) {
    const value = sheetState.isNew ? '' : inputValue(row[col.name], col.type);
    const isPk = meta.primary_key.includes(col.name);
    const fk = fkFor(tableName, col.name);
    const composite = fk && fk.columns.length > 1;
    const isMember = composite && fk.columns.indexOf(col.name) > 0;
    const isLeader = composite && fk.columns[0] === col.name;
    let control;

    if (isMember) {
      // Teil einer mehrspaltigen Fremdschluessel-Beziehung: wird ueber die
      // erste Spalte der Beziehung gesetzt.
      control = el('input', { name: col.name, type: 'text', disabled: 'disabled' });
      control.value = value;
    } else if (fk) {
      const current = composite
        ? (sheetState.isNew ? '' : fk.columns.map((c) => String(row[c] ?? '')).join('¦'))
        : String(value);
      control = el('select', { name: col.name });
      control.append(el('option', { value: '' }, col.nullable ? '— ohne —' : '— bitte wählen —'));
      const groups = await loadCandidates(tableName, col.name);
      const options = candidateRows(groups, fk);
      for (const opt of options) {
        const v = fk.ref_columns.map((c) => opt[c]).join('¦');
        const node = el('option', { value: v }, rowLabel(opt, fk.ref_columns));
        if (v === current) node.selected = true;
        control.append(node);
      }
      if (current && !options.some((o) => fk.ref_columns.map((c) => o[c]).join('¦') === current)) {
        control.append(new Option(`${current} (steht nicht zur Wahl)`, current, false, true));
      }
      if (composite) {
        control.addEventListener('change', () => {
          const parts = control.value === '' ? [] : control.value.split('¦');
          fk.columns.forEach((c, i) => {
            const f = sheetState.fields[c];
            if (f && f.control !== control) f.control.value = parts[i] ?? '';
          });
        });
      }
    } else if (window.FELDAUSWAHL && FELDAUSWAHL[`${tableName}.${col.name}`]) {
      // Vorgebbare Werte (z. B. das Geschlecht) als Auswahlliste, damit die
      // CHECK-Regel der Tabelle gar nicht erst verletzt werden kann.
      control = el('select', { name: col.name });
      if (col.nullable) control.append(el('option', { value: '' }, '— ohne —'));
      for (const [wert, text] of FELDAUSWAHL[`${tableName}.${col.name}`]) {
        const node = el('option', { value: wert }, text);
        if (wert === value) node.selected = true;
        control.append(node);
      }
    } else if (col.name.includes('beschreibung') || col.name.includes('grund')) {
      control = el('textarea', { name: col.name }, value);
      control.value = value;
    } else if (isBool(col.type)) {
      control = el('select', { name: col.name });
      [['—', ''], ['ja', 'true'], ['nein', 'false']].forEach(([t, v]) => {
        const node = el('option', { value: v }, t);
        if (v === value) node.selected = true;
        control.append(node);
      });
    } else {
      const type = isNumeric(col.type) ? 'number' : (isDate(col.type) ? 'date' : 'text');
      control = el('input', { name: col.name, type, step: type === 'number' ? 'any' : null });
      control.value = value;
    }
    if (isPk && !sheetState.isNew) control.disabled = true;

    const hints = [];
    if (isPk) hints.push('Teil des Primary Key' + (sheetState.isNew ? '' : ' – nicht änderbar'));
    if (!col.nullable) hints.push('darf nicht leer sein');
    if (col.default) hints.push(`Standardwert: ${col.default}`);
    for (const rel of fksFor(tableName, col.name)) {
      hints.push(`Fremdschlüssel${rel.columns.length > 1 ? ' (mehrspaltig)' : ''} auf `
        + `${rel.ref_label || tableLabel(rel.ref_table)} (${rel.ref_columns.join(', ')})`
        + (rel.on_delete === 'c' ? ' – ON DELETE CASCADE' : ''));
    }
    if (isMember) hints.push(`wird über „${colLabel(meta, fk.columns[0])}“ mitgesetzt`);
    for (const c of checksFor(tableName, col.name)) {
      hints.push(c.text || c.definition.replace(/^CHECK \(/, '').replace(/\)$/, ''));
    }
    if (col.comment) hints.push(col.comment);

    const field = el('div', { class: 'field' },
      el('label', {}, colLabel(meta, col.name), !col.nullable ? el('span', { class: 'req' }, ' *') : ''),
      control,
      hints.length ? el('div', { class: 'hint' }, hints.join(' · ')) : null);
    sheetState.fields[col.name] = {
      control, col, isMember,
      composite: isLeader ? fk.columns : null
    };
    body.append(field);
  }

  body.append(el('div', { class: 'section' }, 'Regeln der Tabelle'));
  body.append(el('div', { class: 'kv' }, el('code', {}, S.metaLine || '—')));

  if (!sheetState.isNew) {
    const box = el('div', { class: 'section' }, 'Wird verwendet in');
    const list = el('div', { class: 'child-block' }, el('div', { class: 'muted' }, 'lädt …'));
    body.append(box, list);
    loadChildren(tableName, row).then((blocks) => {
      list.textContent = '';
      if (!blocks.length) { list.append(el('div', { class: 'muted' }, 'keine abhängigen Zeilen')); return; }
      for (const b of blocks) list.append(b);
    });
  }
  $('#sheet').classList.remove('hidden');
  const first = $('#sheet-body').querySelector('input, select, textarea');
  if (first) first.focus();
}

function colType(tableName, column) {
  const col = (S.tables[tableName].columns || []).find((c) => c.name === column);
  return col ? col.type : '';
}

async function loadChildren(tableName, row) {
  const pk = {};
  for (const c of S.tables[tableName].primary_key) pk[c] = row[c];
  let res;
  try { res = await post('/api/children', { table: tableName, pk }); }
  catch (err) { return [el('div', { class: 'muted' }, dbErrorToText(err))]; }
  return res.children.map((child) => {
    const childMeta = S.tables[child.table] || {};
    const keys = child.columns && child.columns.length ? child.columns : Object.keys(child.rows[0]);
    const table = el('table', { class: 'mini' });
    table.append(el('tr', {}, ...keys.map((k) => el('th', {}, colLabel(childMeta, k)))));
    for (const r of child.rows.slice(0, 8)) {
      table.append(el('tr', {}, ...keys.map((k) => el('td', {}, r[k] ?? '—'))));
    }
    return el('div', {},
      el('h4', {}, `${child.label || tableLabel(child.table)} – ${child.count} Zeile(n)`
        + (child.on_delete === 'c' ? ' (ON DELETE CASCADE)' : '')),
      table);
  });
}

function closeSheet() {
  $('#sheet').classList.add('hidden');
  sheetState = { table: null, row: null, isNew: false, fields: {} };
}

function collectValues() {
  const values = {};
  for (const [name, f] of Object.entries(sheetState.fields)) {
    if (f.isMember) continue;          // wird von der Fuehrungsspalte mitgesetzt
    if (f.composite) {
      const parts = f.control.value === '' ? [] : f.control.value.split('¦');
      f.composite.forEach((c, i) => { values[c] = parts[i] === undefined ? null : parts[i]; });
      continue;
    }
    let raw = f.control.value;
    if (raw === '' || raw === null) {
      values[name] = null;
    } else if (isNumeric(f.col.type)) {
      // Deutsche Eingabe erlauben: 1.234,5 -> 1234.5 (PostgreSQL kennt nur den Punkt)
      raw = String(raw).trim().replace(/\s|_/g, '');
      if (raw.includes(',')) raw = raw.replace(/\./g, '').replace(',', '.');
      values[name] = raw;
    } else {
      values[name] = raw;
    }
  }
  return values;
}

// Vor dem Absenden selbst nachsehen: Pflichtfelder, Zahlenform, Ganzahligkeit.
// Das erspart den Umweg ueber die Datenbankmeldung und zeigt den Fehler am Feld.
function pruefeWerte() {
  const probleme = [];
  const felder = [];
  for (const [name, f] of Object.entries(sheetState.fields)) {
    const gruppe = f.control.closest('.field');
    if (gruppe) {
      gruppe.classList.remove('invalid');
      const weg = gruppe.querySelector('.fehler');
      if (weg) weg.remove();
    }
    if (f.isMember) continue;
    const roh = f.control.value;
    const leer = roh === '' || roh === null;
    const meldungen = [];
    if (leer) {
      if (!f.col.nullable) meldungen.push('darf nicht leer sein');
    } else if (isNumeric(f.col.type)) {
      const zahl = String(roh).trim().replace(/\s|_/g, '');
      const sauber = zahl.includes(',') ? zahl.replace(/\./g, '').replace(',', '.') : zahl;
      if (!/^[+-]?\d*\.?\d*$/.test(sauber) || sauber === '' || sauber === '.') {
        meldungen.push('bitte eine Zahl eingeben (Komma als Dezimalzeichen erlaubt)');
      } else if (/integer|int2|int4|int8|serial/i.test(f.col.type) && sauber.includes('.')) {
        meldungen.push('diese Spalte nimmt nur ganze Zahlen');
      }
    }
    if (meldungen.length) {
      probleme.push(`${colLabel(S.tables[sheetState.table], name)}: ${meldungen.join(', ')}`);
      if (gruppe) {
        gruppe.classList.add('invalid');
        gruppe.append(el('div', { class: 'fehler' }, meldungen.join(' · ')));
      }
      felder.push(f.control);
    }
  }
  return { probleme, felder };
}

function zeigeEingabefehler(dieFehler) {
  const alte = $('#sheet-body').querySelector('.alert');
  if (alte) alte.remove();
  const box = el('div', { class: 'alert' },
    'Speichern abgebrochen – bitte eingeben: ' + dieFehler.probleme.join('; '));
  $('#sheet-body').prepend(box);
  box.scrollIntoView({ block: 'nearest' });
  if (dieFehler.felder.length) dieFehler.felder[0].focus();
  toast('Eingabe prüfen', dieFehler.probleme.join('; '), 'bad');
}

async function saveSheet() {
  const tableName = sheetState.table;
  const fehler = pruefeWerte();
  if (fehler.probleme.length) {
    zeigeEingabefehler(fehler);
    return;
  }
  const pk = {};
  for (const c of S.tables[tableName].primary_key) pk[c] = sheetState.row
    ? sheetState.row[c] : null;
  try {
    if (sheetState.isNew) {
      const res = await post('/api/insert', { table: tableName, values: collectValues() });
      toast('Gespeichert', `${tableName}: Zeile eingefügt`, 'good');
      await reloadGrid();
      const found = S.rows.find((r) => JSON.stringify(pickKeys(r, S.tables[tableName].primary_key))
        === JSON.stringify(pickKeys(res.row, S.tables[tableName].primary_key)));
      openSheet(found || res.row);
    } else {
      await post('/api/update', { table: tableName, pk, values: collectValues() });
      toast('Gespeichert', `${tableName}: Zeile aktualisiert`, 'good');
      await reloadGrid();
      const updated = S.rows.find((r) => JSON.stringify(pickKeys(r, S.tables[tableName].primary_key))
        === JSON.stringify(pickKeys(sheetState.row, S.tables[tableName].primary_key)));
      if (updated) openSheet(updated);
    }
  } catch (err) {
    showSheetError(err);
  }
}

function pickKeys(row, keys) {
  const out = {};
  for (const k of keys) out[k] = row[k];
  return out;
}

function showSheetError(err) {
  const old = $('#sheet-body').querySelector('.alert');
  if (old) old.remove();
  const box = el('div', { class: 'alert' }, dbErrorToText(err));
  $('#sheet-body').prepend(box);
  box.scrollIntoView({ block: 'nearest' });
  toast('Datenbank lehnt die Änderung ab', dbErrorToText(err), 'bad');
}

async function deleteSheet() {
  const tableName = sheetState.table;
  const pk = pickKeys(sheetState.row, S.tables[tableName].primary_key);
  const vorher = { ...sheetState.row };
  const label = Object.entries(pk).map(([k, v]) => `${k} = ${v}`).join(' · ');
  if (!confirm(`Zeile aus ${tableLabel(tableName)} löschen?\n${label}\n\n`
    + 'Abhängige Zeilen werden von der Datenbank blockiert (oder mitgelöscht, '
    + 'wenn ON DELETE CASCADE gesetzt ist). Über „rückgängig machen“ im Toast '
    + 'ist die Zeile kurz danach wieder da – mitgelöschte Kinder aber nicht.')) return;
  try {
    await post('/api/delete', { table: tableName, pk });
    closeSheet();
    await refreshCounts();
    await reloadGrid();
    toastAktion('Gelöscht', `${tableLabel(tableName)}: ${label}`, 'rückgängig machen',
      async () => {
        try {
          await post('/api/insert', { table: tableName, values: vorher });
          toast('Wiederhergestellt', `${tableLabel(tableName)}: ${label}`, 'good');
          await refreshCounts();
          await reloadGrid();
        } catch (err) {
          toast('Wiederherstellen fehlgeschlagen', dbErrorToText(err), 'bad');
        }
      }, 'good');
  } catch (err) {
    showSheetError(err);
  }
}
