// Laeuft eine echte PostgreSQL (PGlite/WASM) auf Port 5433 und stellt das
// Kantine-Schema samt Testdaten bereit. Nur fuer lokale Tests der Web-Oberflaeche.
import { PGlite } from '@electric-sql/pglite';
import { PGLiteSocketServer } from '@electric-sql/pglite-socket';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SQLDIR = path.join(HERE, '..', 'Sql') + path.sep;
const read = (f) => fs.readFileSync(SQLDIR + f, 'utf8');
const strip = (sql) => sql.replace(/^SET CLIENT_ENCODING TO 'UTF8';$/m, '--Encoding egal');

// eigener Datenordner, damit nichts im Repo landet (steht in .gitignore)
const db = new PGlite(path.join(HERE, '.pglite-daten'));

const existing = await db.query(
  `SELECT count(*)::int AS n FROM pg_class c
   JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public' AND c.relkind = 'r'`);

if (existing.rows[0].n === 0) {
  console.log('Schema wird angelegt ...');
  await db.exec(read('Kantine_Create_Tables_ohneCheck.sql'));
  await db.exec(read('Kantine_Alter_Table.sql'));
  await db.exec(strip(read('Kantine_Testdaten.sql')));
  console.log('Schema + Testdaten bereit');
} else {
  console.log(`Datenbank enthaellt bereits ${existing.rows[0].n} Tabellen`);
}

const server = new PGLiteSocketServer({ db, host: '127.0.0.1', port: 5433 });
await server.start();
console.log('PGlite hoert auf 127.0.0.1:5433 (pglite@localhost)');
