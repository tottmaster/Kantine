/**
 * Durchgang ueber die echte Oberflaeche: Labels, Masken, Speichern, Lehnen,
 * Loeschen und alle SQL-Vorlagen. Meldungen der Konsole werden gesammelt.
 */
import { chromium } from 'playwright';
import { readFileSync } from 'node:fs';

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

// ---- Zeile loeschen und rueckgaengig machen ---------------------------------
await klick('[data-table="kategorie"]');
await page.fill('#search', MARKENNAME);
await page.waitForTimeout(900);
await page.locator('#grid-body tr').first().click();
await page.waitForTimeout(900);
await klick('#sheet-delete');
await page.waitForTimeout(900);
console.log('Treffer nach Loeschen:', await page.locator('#grid-body tr').count());
if (await page.locator('#grid-body tr').count() !== 0) probleme.push('Zeile nicht geloescht');
const rueckholKnopf = page.locator('.toast.aktion button');
console.log('Ruehol-Knopf im Toast sichtbar:',
  await rueckholKnopf.first().isVisible().catch(() => false));
await rueckholKnopf.first().click();
await page.waitForTimeout(1500);
const wieder = await befehl(
  `SELECT kategoriename FROM kategorie WHERE kategoriename = '${MARKENNAME}'`);
console.log('Nach Zurueckholen wieder da:', JSON.stringify(wieder.rows));
if (wieder.rows.length !== 1) probleme.push('Zurueckholen ohne Wirkung');
await page.screenshot({ path: 'shot-14-rueckgeholt.png', fullPage: true });
sauber('Loeschen und Zurueckholen');

// ---- Ende aufraeumen: dieselbe Zeile nochmal loeschen -----------------------
await page.locator('#grid-body tr').first().click();
await page.waitForTimeout(900);
await klick('#sheet-delete');
await page.waitForTimeout(900);
if ((await befehl(`SELECT kategoriename FROM kategorie WHERE kategoriename = '${MARKENNAME}'`))
  .rows.length !== 0) probleme.push('endgueltiges Loeschen ohne Wirkung');
await page.fill('#search', '');
await page.waitForTimeout(600);
sauber('endgueltig loeschen');

// ---- Anzeigegrenze, "mehr laden", CSV-Datei ---------------------------------
// Genuegend Zeilen zum Fuellen der Anzeige anlegen (werden hinterher geloescht).
await befehl(`DELETE FROM kategorie WHERE kategoriename LIKE 'SMOKE-G%'`);
const fuellen = await befehl(`INSERT INTO kategorie (kategoriename, kategriebeschreibung)
  SELECT 'SMOKE-G' || i, 'fuellt die Anzeige' FROM generate_series(1, 60) i`);
console.log('Zusaetzliche Kategorien:', JSON.stringify(fuellen.rowcount));
await klick('[data-table="kategorie"]');
await page.waitForTimeout(1200);
const bestand = Number((await befehl('SELECT count(*) AS n FROM kategorie')).rows[0].n);
console.log('Kategorien insgesamt:', bestand);
await page.selectOption('#limit', '50');
await page.waitForTimeout(1500);
const gezigt = await page.locator('#grid-body tr').count();
const knopfMehr = await page.locator('#btn-more').isVisible();
console.log('Bei Grenze 50:', gezigt, 'Zeilen | "mehr laden" sichtbar:', knopfMehr,
  '|', await page.locator('#status-left').textContent());
if (gezigt > 50) probleme.push('Anzeigegrenze wirkt nicht');
if (bestand > 50 && !knopfMehr) probleme.push('"mehr laden" fehlt');
await klick('#btn-more');
await page.waitForTimeout(1500);
const danach = await page.locator('#grid-body tr').count();
console.log('Nach "mehr laden":', danach, 'Zeilen |', await page.locator('#status-left').textContent());
if (danach <= gezigt) probleme.push('"mehr laden" ohne Wirkung');
await page.selectOption('#limit', '250');
await page.waitForTimeout(1200);

const [download] = await Promise.all([
  page.waitForEvent('download', { timeout: 15000 }),
  page.click('#btn-csv'),
]);
const datei = await download.path();
const inhalts = readFileSync(datei, 'utf8').replace(/^\uFEFF/, '').trim().split(/\r?\n/);
console.log('CSV-Datei:', download.suggestedFilename(), '| Kopf:', inhalts[0].slice(0, 90),
  '| Zeilen:', inhalts.length);
if (!download.suggestedFilename().endsWith('.csv')) probleme.push('CSV-Dateiname fehlt');
if (inhalts.length !== bestand + 1) probleme.push('CSV hat nicht alle Zeilen');
await page.screenshot({ path: 'shot-15-csv.png', fullPage: true });
await befehl(`DELETE FROM kategorie WHERE kategoriename LIKE 'SMOKE-G%'`);
await klick('#btn-refresh');
sauber('Anzeigegrenze und CSV');

// ---- Eingabepruefung vor dem Absenden ---------------------------------------
await klick('[data-table="kategorie"]');
await klick('#btn-new');
await page.waitForSelector('#sheet-body .field');
await klick('#sheet-save');
const fehlend = await page.locator('#sheet-body .alert').first().innerText().catch(() => '');
const markiert = await page.locator('#sheet-body .field.invalid').count();
console.log('Pflichtfeldpruefung:', (fehlend || '(keine Meldung)').slice(0, 170),
  '| markierte Felder:', markiert);
if (!/Speichern abgebrochen/.test(fehlend)) probleme.push('Pflichtfeld ohne Vorpruefung');
if (!markiert) probleme.push('Fehlerfeld nicht markiert');
await page.screenshot({ path: 'shot-16-eingabe.png', fullPage: true });
await klick('#sheet-close');

await klick('[data-table="angestellte"]');
await klick('#btn-new');
await page.waitForSelector('#sheet-body .field');
await page.fill('[name=persnr]', '1030.5');
await page.fill('[name=name]', 'Testperson');
await page.fill('[name=vorname]', 'Ganz');
await page.fill('[name=einstellungsdatum]', '2024-03-01');
await page.selectOption('[name=abteilungskennung]', '1');
await klick('#sheet-save');
const ganzzahl = await page.locator('#sheet-body .alert').first().innerText().catch(() => '');
console.log('Ganzzahligkeit:', (ganzzahl || '(keine Meldung)').slice(0, 170));
if (!/ganze Zahlen/.test(ganzzahl)) probleme.push('Dezimalwert nicht abgefangen');
const haeufung = await befehl('SELECT count(*) AS n FROM angestellte WHERE persnr = 1030');
console.log('Zeile 1030 trotz Vorpruefung angelegt?', JSON.stringify(haeufung.rows));
if (Number(haeufung.rows[0].n) !== 0) probleme.push('trotz Vorpruefung gespeichert');
await klick('#sheet-close');
sauber('Eingabepruefung');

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
