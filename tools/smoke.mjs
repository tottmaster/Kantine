/**
 * Durchgang ueber die echte Oberflaeche: Labels, Masken, Speichern, Lehnen,
 * Loeschen und alle SQL-Vorlagen. Meldungen der Konsole werden gesammelt.
 */
import { chromium } from 'playwright';

const BASE = process.env.UI_URL || 'http://127.0.0.1:8123';
const MARKENNAME = `SMOKE-${Date.now().toString().slice(-6)}`;

async function befehl(statement) {
  const res = await fetch(`${BASE}/api/sql`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ statement })
  });
  return res.json();
}

// Aufraeumen, damit ein frueher abgebrochener Durchgang nicht nachwirkt.
console.log('Vorbereitung:', JSON.stringify(
  await befehl(`DELETE FROM kategorie WHERE kategoriename LIKE 'SMOKE-%'`)));

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1500, height: 950 } });

const probleme = [];
let duldung = false;   // absichtlich abgelehnte Eingaben loesen Konsolenmeldungen aus
page.on('pageerror', (e) => probleme.push('pageerror: ' + e.message));
page.on('console', (m) => {
  if (m.type() !== 'error' && m.type() !== 'warning') return;
  const text = m.text();
  if (duldung && /Failed to load resource/.test(text)) return;
  probleme.push(`console(${m.type()}): ${text}`);
});
page.on('dialog', (d) => d.accept());

function sauber(tag) {
  console.log(probleme.length ? `  FELDER nach ${tag}:` : `  sauber nach ${tag}`);
  for (const t of probleme.splice(0).slice(0, 6)) console.log('   ', String(t).slice(0, 220));
}

async function klick(selektor) {
  await page.locator(selektor).first().click();
  await page.waitForTimeout(600);
}

await page.goto(BASE, { waitUntil: 'networkidle' });
await page.waitForTimeout(1200);
console.log('Verbindung:', await page.locator('#dbinfo').textContent());
if ((await page.locator('#dbinfo').getAttribute('class') || '').includes('err')) {
  probleme.push('Datenbank nicht erreichbar');
}
console.log('Uebersicht:', await page.locator('#counts').textContent());
console.log('Rasterzeilen:', await page.locator('#grid-body tr').count());
sauber('Start');

// ---- Labels aus der Create-Tabelle-Datei --------------------------------
const seitentext = await page.locator('#groups').innerText();
for (const erwartung of ['ANGESTELLTE', 'Zubereiten', 'BESTEHEN_AUS']) {
  if (!seitentext.includes(erwartung)) probleme.push(`Label fehlt: ${erwartung}`);
}
await page.fill('#filter', 'zubereit');
await page.waitForTimeout(500);
console.log('Gefundene Tabellen:', await page.locator('#groups .nav button').allInnerTexts());
await page.fill('#filter', '');
await page.waitForTimeout(500);
sauber('Sidebar-Labels');

// ---- Personalstamm: Raster, Maske, abhaengige Zeilen ---------------------
await klick('[data-table="angestellte"]');
console.log('Titel:', await page.locator('#table-title').textContent());
console.log('Kopfzeile:', (await page.locator('#grid-head th').allInnerTexts()).join(' | '));
console.log('Status:', await page.locator('#status-right').textContent());
await page.locator('#grid-body tr').first().click();
await page.waitForTimeout(1200);
console.log('Felder:', await page.locator('#sheet-body .field').count());
console.log('Hinweise (Auszug):', (await page.locator('#sheet-body .field .hint').allInnerTexts()).slice(0, 5));
console.log('Regelzeile:', (await page.locator('#sheet-body .kv').innerText()).slice(0, 220));
console.log('Abhaengige Zeilen:', (await page.locator('#sheet-body .child-block').innerText()).slice(0, 160));
await page.screenshot({ path: 'shot-10-person.png', fullPage: true });
sauber('Maske Personal');

// ---- eigene Zeile anlegen -----------------------------------------------
await klick('#sheet-close');
await klick('[data-table="kategorie"]');
await klick('#btn-new');
await page.fill('[name=kategoriename]', MARKENNAME);
await page.fill('[name=kategriebeschreibung]', 'nur zum Testen');
await page.screenshot({ path: 'shot-11-neu.png', fullPage: true });
await klick('#sheet-save');
console.log('Toast:', (await page.locator('.toast').allInnerTexts()).join(' // ').slice(0, 160));
await page.fill('#search', MARKENNAME);
await page.waitForTimeout(900);
console.log('Treffer nach Speichern:', await page.locator('#grid-body tr').count());
if (await page.locator('#grid-body tr').count() !== 1) probleme.push('neue Zeile nicht gefunden');
sauber('Speichern');

// ---- absichtliche Doppelung: die Datenbank muss ablehnen ------------------
duldung = true;
await klick('#btn-new');
await page.fill('[name=kategoriename]', MARKENNAME);
await page.fill('[name=kategriebeschreibung]', 'zum zweiten Mal');
await klick('#sheet-save');
const ablage = await page.locator('#sheet-body .alert').first().innerText().catch(() => '');
console.log('Abgelehnt weil:', (ablage || '(keine Meldung)').slice(0, 240));
if (!/gibt es schon/i.test(ablage)) probleme.push('Doppelung ohne Fachtext');
await page.screenshot({ path: 'shot-12-abgelehnt.png', fullPage: true });
duldung = false;
sauber('Doppelung');

// ---- Regelverstoss direkt in der Maske ----------------------------------
await page.locator('#sheet-close').click();
await klick('[data-table="angestellte"]');
await page.waitForTimeout(1500);
console.log('Diagnose Raster:', JSON.stringify({
  titel: await page.locator('#table-title').textContent(),
  suchfeld: await page.locator('#search').inputValue(),
  leer: (await page.locator('#empty').isVisible())
    ? await page.locator('#empty').textContent() : 'Raster gefuellt',
  status: await page.locator('#status-left').textContent(),
  meldungen: (await page.locator('.toast').allInnerTexts()).join(' // '),
}));
await page.screenshot({ path: 'shot-12b-raster.png', fullPage: true });
await page.locator('#grid-body tr').first().click();
await page.waitForTimeout(900);
console.log('Feldbeschriftungen:', (await page.locator('#sheet-body .field label').allInnerTexts()).join(' | '));
await page.fill('[name=entlassungsdatum]', '2000-01-01');
duldung = true;
await klick('#sheet-save');
const checkMeldung = await page.locator('#sheet-body .alert').first().innerText().catch(() => '');
console.log('Regel meldet:', (checkMeldung || '(keine Meldung)').slice(0, 240));
if (!/Entlassungsdatum darf nicht vor dem Einstellungsdatum/.test(checkMeldung)) {
  probleme.push('CHECK ohne Fachtext');
}
await page.locator('#sheet-reset').click();
await page.waitForTimeout(400);
duldung = true;
await page.locator('#sheet-close').click();
sauber('Regelverstoss');

// ---- Zeile wieder loeschen ------------------------------------------------
await klick('[data-table="kategorie"]');
await page.fill('#search', MARKENNAME);
await page.waitForTimeout(900);
await page.locator('#grid-body tr').first().click();
await page.waitForTimeout(900);
await klick('#sheet-delete');
await page.waitForTimeout(900);
console.log('Treffer nach Loeschen:', await page.locator('#grid-body tr').count());
if (await page.locator('#grid-body tr').count() !== 0) probleme.push('Zeile nicht geloescht');
await page.fill('#search', '');
await page.waitForTimeout(600);
sauber('Loeschen');

// ---- SQL-Konsole: jede Vorlage ausfuehren ---------------------------------
await klick('#btn-console');
const vorlagen = await page.locator('#sql-presets option').evaluateAll(
  (os) => os.map((o) => o.value).filter(Boolean));
console.log('Vorlagen:', vorlagen.join(', '));
for (const vorlage of vorlagen) {
  await page.selectOption('#sql-presets', vorlage);
  await page.waitForTimeout(300);
  await page.locator('#sql-input').focus();
  await page.keyboard.press('Control+Enter');
  await page.waitForTimeout(1200);
  const zeilen = await page.locator('#console-result table tr').count();
  const meldung = await page.locator('#console-result .alert').first().innerText().catch(() => '');
  console.log(`Vorlage ${vorlage}: ${zeilen} Zeile(n)`
    + (meldung ? ' | Meldung: ' + meldung.slice(0, 150) : ''));
  if (meldung) probleme.push(`Vorlage ${vorlage}`);
}
await page.screenshot({ path: 'shot-13-konsole.png', fullPage: true });
sauber('SQL-Vorlagen');

await page.screenshot({ path: 'shot-14-ende.png', fullPage: true });
await browser.close();
console.log('\nRestliche Probleme:', probleme.length ? probleme : 'keine');
console.log('Testkategorie noch vorhanden:', JSON.stringify(await befehl(
  `SELECT kategoriename FROM kategorie WHERE kategoriename LIKE 'SMOKE-%'`)));
