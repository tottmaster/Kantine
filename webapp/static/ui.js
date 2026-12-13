// Kleine Hilfsfunktionen: HTTP, Toasts, formatierte Anzeige, Feldtypen.

const $ = (sel) => document.querySelector(sel);

function el(tag, attrs = {}, ...kids) {
  const node = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (k === 'class') node.className = v;
    else if (k.startsWith('on') && typeof v === 'function') node.addEventListener(k.slice(2), v);
    else if (v !== null && v !== undefined && v !== false) node.setAttribute(k, v);
  }
  for (const kid of kids) {
    if (kid === null || kid === undefined || kid === false) continue;
    node.append(kid.nodeType ? kid : document.createTextNode(String(kid)));
  }
  return node;
}

async function api(path, options = {}) {
  const res = await fetch(path, options);
  let body = null;
  try { body = await res.json(); } catch (e) { body = null; }
  if (!res.ok || !body || body.ok === false) {
    const err = (body && body.error) || {};
    const e = new Error(err.message || `HTTP ${res.status}`);
    e.code = err.code || String(res.status);
    e.constraint = err.constraint || '';
    e.detail = err.detail || '';
    e.hint = err.hint || '';
    throw e;
  }
  return body;
}

function post(path, data) {
  return api(path, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(data)
  });
}

function toast(title, text, kind = '') {
  const box = el('div', { class: `toast ${kind}` }, el('b', {}, title), text || '');
  $('#toasts').append(box);
  setTimeout(() => box.remove(), kind === 'bad' ? 9000 : 3800);
}

// Toast mit Knopf, z. B. um ein Versehen rueckgaengig zu machen.
function toastAktion(title, text, knopfText, aktion, kind = '') {
  const box = el('div', { class: `toast aktion ${kind}` }, el('b', {}, title), text || '');
  box.append(el('button', { onclick: () => { box.remove(); aktion(); } }, knopfText));
  $('#toasts').append(box);
  setTimeout(() => box.remove(), 15000);
  return box;
}

function dbErrorToText(err) {
  const parts = [err.message];
  if (err.hint) parts.push(err.hint);
  if (err.constraint) parts.push(`Regel: ${err.constraint}`);
  if (err.code) parts.push(`SQLSTATE ${err.code}`);
  if (err.detail) parts.push(err.detail);
  return parts.join(' — ');
}

// ---------------------------------------------------------------- Bezeichner
// PostgreSQL legt die Tabellen des Projekts klein ab (SPEISE -> speise). Der
// Backend-Leser holt die Originalschreibweise aus der Create-Tabelle-Datei und
// liefert sie als label mit. Fuer Eigenbeschriftungen ohne label wird grob
// auf Grossbuchstaben gesetzt.
function tableLabel(name, tables = window.S_TABLES || {}) {
  const meta = tables[name] || tables[String(name).toLowerCase()] || {};
  return meta.label || String(name).toUpperCase();
}

function colLabel(meta, name) {
  if (!meta) return name;
  const direct = (meta.column_labels || {})[name];
  if (direct) return direct;
  const col = (meta.columns || []).find((c) => c.name === name);
  return (col && col.label) || name;
}

// ---------------------------------------------------------------- Anzeige
const NUMERIC_TYPES = ['integer', 'bigint', 'smallint', 'numeric', 'real',
  'double precision', 'money', 'decimal'];

function isNumeric(type = '') {
  return NUMERIC_TYPES.some((t) => type.toLowerCase().startsWith(t));
}
function isDate(type = '') {
  const t = type.toLowerCase();
  return t.startsWith('date') || t.startsWith('timestamp');
}
function isBool(type = '') { return type.toLowerCase() === 'boolean'; }

function fmt(value, type = '') {
  if (value === null || value === undefined || value === '') return null;
  const t = type.toLowerCase();
  if (typeof value === 'number' && (t.startsWith('double') || t.startsWith('numeric')
      || t.startsWith('real') || t.startsWith('money'))) {
    return value.toFixed(2);
  }
  if (typeof value === 'boolean') return value ? 'ja' : 'nein';
  if (value instanceof Date) return value.toISOString().slice(0, 10);
  const s = String(value);
  if (t.startsWith('timestamp') && s.includes('T')) return s.slice(0, 16).replace('T', ' ');
  if (t === 'date' && s.length > 10) return s.slice(0, 10);
  return s;
}

// Eingabewert fuer ein Formularfeld (Immer String, NULL = leeres Feld)
function inputValue(value, type = '') {
  if (value === null || value === undefined) return '';
  if (typeof value === 'boolean') return value ? 'true' : 'false';
  const s = String(value);
  const t = type.toLowerCase();
  if ((t === 'date' || t.startsWith('date')) && s.length >= 10) return s.slice(0, 10);
  if (t.startsWith('timestamp') && s.includes('T')) return s.slice(0, 19).replace('T', ' ');
  return s;
}

function shortType(type = '') {
  const t = type.toLowerCase();
  if (t.startsWith('character varying')) return 'text';
  if (t.startsWith('character(')) return 'char';
  if (t === 'text') return 'text';
  if (t === 'double precision' || t === 'real') return 'zahl';
  if (t.startsWith('numeric')) return 'zahl';
  if (t.includes('int')) return 'ganzzahl';
  if (t === 'date') return 'datum';
  if (t.startsWith('timestamp')) return 'zeit';
  if (t === 'boolean') return 'boolesch';
  return t;
}

// Menschliche Bezeichnung einer Zeile (fuer Fremdschluessel-Auswahllisten)
function rowLabel(row, keyColumns) {
  const keys = keyColumns.map((c) => row[c]).filter((v) => v !== null && v !== undefined);
  const texts = Object.entries(row)
    .filter(([k, v]) => !keyColumns.includes(k) && typeof v === 'string' && v.length > 1)
    .map(([, v]) => v);
  const key = keys.length ? keys.join(' / ') : '(ohne Schluessel)';
  return texts.length ? `${key} — ${texts.slice(0, 2).join(', ')}` : key;
}
