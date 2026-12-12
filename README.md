# Kantine – Datenbankmodell, Testdaten und Weboberfläche

Zum Studienprojekt "Kantinen- und Mensa-Verwaltung" (DHBW Lörrach): das relationale
Datenbankschema, eigene Testdaten zum Durchspielen und eine Weboberfläche, mit der
man die Tabellen im Browser sinnvoll pflegen kann.

## Inhalt

| Ort | Inhalt |
| --- | --- |
| `Sql/Kantine_Create_Tables_ohneCheck.sql` | DDL: 27 Tabellen, Primary Keys, Foreign Keys – ohne CHECK-Bedingungen |
| `Sql/Kantine_Alter_Table.sql` | dieselben CHECK-Bedingungen als eigene `ALTER TABLE`-Aussagen (9 Stick) |
| `Sql/Kantine_Create_Tables.sql` | dieselbe DDL, CHECKs direkt in den Tabellen – Alternative zu den zwei Dateien oben |
| `Sql/Kantine_Testdaten.sql` | eigene Testdaten, deckend zu allen 27 Tabellen, dazu Prüfabfragen |
| `Sql/Kantine_BspData_KI.sql` | fruherer, automatisch erzeugter Datenbestand – **passt nicht** zu den neuen Testdaten |
| `Sql/Install_Uni_Schema.sql`, `Sql/Tierpark_Create_Tables.sql` | Fremdmaterial aus der Vorlesung, hat mit der Kantine nichts zu tun |
| `ERD/` | Entity-Relationship-Diagramm im `.erdplus`-Format (unter https://erdiagram.com o. a. offnen) |
| `Glossar.tex` / `Glossar.pdf` | Glossar der Begriffe aus dem Datenmodell |
| `webapp/` | FastAPI-Backend + statische Oberflaeche (HTML/CSS/JS, kein Build-Schritt) |
| `tools/` | Prüfhelfer: lokale Ersatz-Datenbank, SQL-Validierung, API- und Browser-Tests |

## 1. Datenbank einrichten

Zieldatenbank ist PostgreSQL (Ubuntu-Server, Host `postgres-server` / `192.168.5.88`).
Lokal funktioniert alles genauso mit einer normalen PostgreSQL-Instanz.

```bash
sudo -u postgres psql -c "CREATE DATABASE kantine ENCODING 'UTF8';"
sudo -u postgres psql -c "CREATE USER kantine WITH PASSWORD 'geheim';"
sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE kantine TO kantine;"

psql -h 192.168.5.88 -U kantine -d kantine -v ON_ERROR_STOP=1 \
     -f Sql/Kantine_Create_Tables_ohneCheck.sql
psql -h 192.168.5.88 -U kantine -d kantine -v ON_ERROR_STOP=1 \
     -f Sql/Kantine_Alter_Table.sql
psql -h 192.168.5.88 -U kantine -d kantine -v ON_ERROR_STOP=1 \
     -f Sql/Kantine_Testdaten.sql
```

Reihenfolge beachten: erst die Tabellen, dann die `CHECK`-Bedingungen. Wer die
CHECKs erst spaeter hinzufuegt, kann sie mit `NOT VALID` schreiben und spaeter mit
`ALTER TABLE ... VALIDATE CONSTRAINT` pruefen lassen – bestehende Zeilen bleiben dann
unangetastet.

Statt der beiden DDL-Dateien kann auch nur `Sql/Kantine_Create_Tables.sql`
(CHECKs inline) ausgefuehrt werden – dann die beiden anderen weglassen.
`Sql/Kantine_Create_Tables_unveraendert.sql` ist die unveraenderte Vorlage aus der
Vorlesung und dient nur dem Vergleich.

## 2. Testdaten

`Sql/Kantine_Testdaten.sql` ist absichtlich klein genug, um von Hand nachgeprueft zu
werden (27 Tabellen, gut 300 Zeilen), enthaelt aber die schwierigen Faelle:

* geloeschte Filiale mit Abwesenheit, Ruhestands-Personen, befristete Austritte
* Speisekarten mit mehreren Kategorien pro Speise, Zutaten, Allergene, Nahrungskonzepte
* Rechnungen mit Steuersaetzen, Positionen und darauf zeigenden Speise-Heimatpositionen
* Wochenplaene inkl. unvollstaendiger Plan (Luecke) und leerer Filiale
* Randfaelle bei Datumsbereichen, Prozentwerten, Preisen und Mengenangaben

Am Ende der Datei stehen 15 Auswertungs-Abfragen (als Kommentar) und darunter
absichtliche Negativbeispiele, die zeigen, wie eine Zeile abgelehnt wird – beide
Gruppen sind auskommentiert, damit die Datei beim Einspielen nichts zusaetzliches
veraendert.

**Die Datei loescht zuerst den gesamten Datenbestand** (`TRUNCATE ... CASCADE`) und
baut ihn neu auf. Sie laeuft mehrmals hintereinander durch (idempotent). Aus diesem
Grund nicht mit `Sql/Kantine_BspData_KI.sql` mischen: beide fuellen dieselben
Tabellen mit unterschiedlichen Schluesseln.

Eine Besonderheit des Schemas: `ANGESTELLTE.Abdteilungskennung` zeigt auf
`ABTEILUNG` und `ABTEILUNG.PersNr` zeigt auf die Leitung der Abteilung – ein Zirkel.
Die Testdaten-Datei stellt die betreffende Fremdschluessel-Regel deshalb innerhalb
einer Transaktion auf `DEFERRABLE INITIALLY DEFERRED` (Pruefung erst beim `COMMIT`),
legt die Personen vor den Abteilungen an und setzt die Regel danach zurueck auf
sofortige Prüfung. Wer per Hand oder ueber die Oberflaeche arbeitet, haelt sich an
die Reihenfolge: zuerst die Person anlegen, dann die Abteilung, dann die Person auf
die Abteilung setzen (in der Maske steht der Hinweis dazu). Vor dem Loeschen einer
Person pruefen, ob eine Abteilung sie als Leitung nennt.

## 3. Weboberfläche

FastAPI + psycopg2 auf der Serverseite, HTML/CSS/JS im Browser. Anmelden kann man
sich nicht – die Oberflaeche also nur im internen Netz laufen lassen.

```bash
cd webapp
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
PGHOST=192.168.5.88 PGPORT=5432 PGDATABASE=kantine PGUSER=kantine PGPASSWORD=geheim \
  PGSCHEMA=public uvicorn app:app --host 0.0.0.0 --port 8099
```

Dann `http://<rechner>:8099/`. Port 8080 ist auf vielen Rechnern schon belegt,
deshalb 8099 (oder 8123) nehmen.

| Umgebungsvariable | Bedeutung | Standard |
| --- | --- | --- |
| `PGHOST`, `PGPORT`, `PGDATABASE`, `PGUSER`, `PGPASSWORD` | Verbindung, wie libpq sie kennt | – |
| `PGSCHEMA` | Schema mit den Kantine-Tabellen | `public` |
| `DDL_FILE` | DDL-Datei nur fuer die Schreibweise der Anzeigenamen | `Sql/Kantine_Create_Tables_ohneCheck.sql` |

Als Dauerdienst unter Ubuntu (`/etc/systemd/system/kantine-web.service`):

```ini
[Unit]
Description=Kantine-Editor
After=network.target

[Service]
User=kantine
WorkingDirectory=/opt/kantine/webapp
Environment=PGHOST=192.168.5.88 PGDATABASE=kantine PGUSER=kantine PGPASSWORD=geheim
Environment=PGSCHEMA=public
ExecStart=/opt/kantine/venv/bin/uvicorn app:app --host 0.0.0.0 --port 8099
Restart=always

[Install]
WantedBy=multi-user.target
```

Was die Oberflaeche kann:

* Tabellen nach Sachgebieten sortiert in der Seitenleiste, Suche ueber Tabellen und Zeilen
* eigene Maske je Datensatz mit Pflichtfeldern, Standardwerten, Foreign-Key-Auswahllisten,
  Datums- und Zahlsteuerungen, Auswahlliste fur vorgebbare Werte (z. B. Geschlecht)
* abhaengige Zeilen direkt unter dem Datensatz, damit vor dem Loeschen sichtbar ist,
  was noch haengt
* Regeln (PK, FK, CHECK) als Klartext an der Maske, CHECKs zusaetzlich als Fachtext
  – z. B. "Ein Entlassungsdatum darf nicht vor dem Einstellungsdatum liegen."
* abgelehnte Aenderungen werden mit Fachtext, Regelname und SQLSTATE gezeigt statt
  nur mit der PostgreSQL-Meldung
* SQL-Konsole mit sieben fertigen Auswertungen (Groessen, Regeln, Abrechnung,
  Wochenplan, Speisekarte, Personal, fehlende Daten)
* "Neu verbinden" holt Schema und Verbindung frisch, falls der Server neu gestartet wurde

Anzeigename und Beschriftungen kommen aus der DDL-Datei, weil PostgreSQL alle
Bezeichner in Kleinschreibung umwandelt – in der Maske steht wieder
`Abteilungskennung`, in der Datenbank bleibt `abteilungskennung`.

## 4. Prüfhelfer in `tools/`

Setzen eine laufende Datenbank und (fuer zwei Stufen) eine laufende Oberflaeche
voraus. Die Ersatz-Datenbank ist PGlite (PostgreSQL als WASM, laeuft ohne Server):

```bash
cd tools
npm install                       # holt pglite, pglite-socket, playwright
node validate.mjs                 # DDL + Testdaten in einer frischen Datenbank ausfuehren
node serve.mjs                    # Ersatz-Datenbank auf 127.0.0.1:5433
python check.py 1                 # nur Backend (store.py), wenn die Oberflaeche NICHT laeuft
# im anderen Fenster, mit Umgebungsvariablen von oben und PGPORT=5433:
cd ../webapp && uvicorn app:app --port 8123
python check.py 23                # HTTP-API und alle SQL-Vorlagen
node smoke.mjs                    # Browser-Durchgang: anlegen, ablehnen, loeschen, Vorlagen
```

Wichtig: PGlite bedient nur **eine** Verbindung gleichzeitig. Stufe 1 laeuft deshalb
bei ausgeschalteter Web-Oberflaeche, die Stufen 2 und 3 mit laufender Oberflaeche.
Fuer `smoke.mjs` einmal `npx playwright install chromium` ausfuehren.

`merge.py` und `part_a.sql` … `part_e.sql` sind der Entstehungsweg der
Testdaten-Datei (Teile ohne Umlaute, Zusammenfuegen mit Umlauten). Fuer den Betrieb
sind sie nicht noetig.

## 5. Bekannte Grenzen

* `Zubereiten` hat `PersNr` als Primary Key – pro Person genau ein Speiseplan.
* `SPEISE` haengt an einer `RECHNUNGSPOSITION`: erst Rechnung und Position anlegen,
  dann die dazugehörige Speise.
* `FESTLEGEN.Wochentag` und mehrere Datumsfelder haben keine Fremdschluessel-Regel;
  die Oberflaeche prueft dort nicht, die Datenbank auch nicht.
* Die Oberflaeche aendert keine Schemata – fuer `CREATE`/`ALTER` die SQL-Konsole
  oder `psql` benutzen.
