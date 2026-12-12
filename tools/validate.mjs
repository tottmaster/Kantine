import { PGlite } from '@electric-sql/pglite';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

// liegt im Repo-Ordner tools/, die SQL-Dateien eine Ebene hoeher in Sql/
const SQLDIR = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'Sql') + path.sep;
const read = (f) => fs.readFileSync(SQLDIR + f, 'utf8');

const ohneCheck = read('Kantine_Create_Tables_ohneCheck.sql');
const alter = read('Kantine_Alter_Table.sql');
const testdaten = read('Kantine_Testdaten.sql');

const db = new PGlite();

function stripClientEncoding(sql) {
  return sql.replace(/^SET CLIENT_ENCODING TO 'UTF8';$/m, '-- (in PGlite nicht noetig)');
}

console.log('1) DDL  Kantine_Create_Tables_ohneCheck.sql ...');
await db.exec(ohneCheck);
console.log('   ok');

console.log('2) DDL  Kantine_Alter_Table.sql ...');
await db.exec(alter);
console.log('   ok');

console.log('3) DATEN Kantine_Testdaten.sql ...');
try {
  await db.exec(stripClientEncoding(testdaten));
  console.log('   ok');
} catch (e) {
  const pos = Number(e.position || 0);
  console.log('   FEHLER:', e.message, '(code', e.code + ')');
  if (pos > 0) {
    console.log('   Stelle:', JSON.stringify(testdaten.slice(Math.max(0, pos - 200), pos + 120)));
  }
  process.exit(1);
}

// Pruef-Abfragen einzeln ausfuehren und Ergebnisse ausgeben
const start = testdaten.indexOf('-- 1) Zeilenzahl je Tabelle');
const end = testdaten.indexOf('-- =====================================================================\n-- Negativbeispiele');
const checks = testdaten.slice(start, end);
const statements = checks
  .split(/\n(?=-- \d+\))/)
  .map((s) => s.trim())
  .filter((s) => s.length > 0);

for (const st of statements) {
  const label = st.split('\n')[0].replace(/^--\s*/, '');
  const body = st.replace(/^--[^\n]*\n/, (m) => m).replace(/;\s*$/, '');
  try {
    const res = await db.query(body);
    console.log(`\n${label} -> ${res.rows.length} Zeile(n)`);
    for (const r of res.rows.slice(0, 30)) console.log('   ', JSON.stringify(r));
  } catch (e) {
    console.log(`\n${label} -> FEHLER: ${e.message}`);
  }
}

// Restliche Tabellen-Check: Konsistenz der Heimatpositionen
const extra = await db.query(`
  SELECT count(*) AS speisen_ohne_position
  FROM SPEISE s
  WHERE NOT EXISTS (SELECT 1 FROM RECHNUNGSPOSITION p
                    WHERE p.RechnungsNr = s.RechnungsNr
                      AND p.Positionsnummer = s.Positionsnummer)`);
console.log('\nSpeisen ohne gueltige Heimatposition:', extra.rows[0].speisen_ohne_position);

const dups = await db.query(`
  SELECT s.SpeisenBezeichnung, s.RechnungsNr, s.Positionsnummer
  FROM SPEISE s
  GROUP BY s.SpeisenBezeichnung, s.RechnungsNr, s.Positionsnummer
  HAVING count(*) > 1`);
console.log('Doppelte Heimatpositionen (verschiedene Speisen auf derselben Position):', dups.rows.length);

const shared = await db.query(`
  SELECT p.RechnungsNr, p.Positionsnummer, count(*) AS speisen
  FROM SPEISE s JOIN RECHNUNGSPOSITION p
    ON p.RechnungsNr = s.RechnungsNr AND p.Positionsnummer = s.Positionsnummer
  GROUP BY p.RechnungsNr, p.Positionsnummer HAVING count(*) > 1`);
console.log('Positionen mit mehreren Speisen:', shared.rows.length);

console.log('\nFertig.');
