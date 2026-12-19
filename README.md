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
| `SQL-Pruefbericht.md` | Prüfung der DDL anhand der Testdaten: 20 Befunde mit Belegabfragen, Vorschlaegen und offenen Fragen – nichts davon ist umgesetzt |
| `webapp/` | FastAPI-Backend + statische Oberflaeche (HTML/CSS/JS, kein Build-Schritt) |
| `deploy/` | Einsatzskripte fuer Ubuntu: Datenbank anlegen, Oberflaeche als Dauerdienst, Sicherung |
| `tools/` | Prüfhelfer: lokale Ersatz-Datenbank, SQL-Validierung, API- und Browser-Tests |

## 1. Deployment auf dem Server

Kurzfassung: **Repo klonen, dann `deploy/db-einrichten.sh`, dann `deploy/webapp-einrichten.sh`.**
Beide Skripte liegen im Repo, laufen aus dem geklonten Ordner heraus und brauchen keine
Vorkonfiguration – was sie anlegen, steht unten jeweils dabei.

**Zu Rechnername und Adresse:** die gehören nicht in diese Doku. Wo hier `<db-host>` steht,
trägt man den eigenen Rechnernamen oder die IP der Datenbank ein; auf dem Server liegen sie
später in `/etc/kantine-webapp.env` (nur root lesbar) und in `pg_hba.conf`.

### Schritt 0 – Pakete (einmalig)

```bash
sudo apt update
sudo apt install postgresql postgresql-client python3 python3-venv python3-pip
```

### Schritt 1 – Repo auf den Server holen

```bash
sudo mkdir -p /opt
sudo git clone https://github.com/tottmaster/Kantine.git /opt/kantine
cd /opt/kantine
```

Der Ort ist freigestellt, nur die Struktur muss stimmen: `deploy/` und `Sql/` liegen eine
Ebene unter dem Projektordner, dort suchen die Skripte. Das Repo ist öffentlich, ein
Zugangstoken ist nicht nötig.

### Schritt 2 – Datenbank anlegen und füllen

`db-einrichten.sh` verbindet sich als Verwaltungsrolle `postgres` über den lokalen Socket.
Am einfachsten läuft es deshalb, wenn man selbst als Linux-Benutzer `postgres` arbeitet
(Anmeldung über `peer`, ohne Passwort):

```bash
sudo -u postgres /opt/kantine/deploy/db-einrichten.sh --mit-testdaten --locale de_DE.UTF-8
```

Das Skript fragt nach dem Passwort für die Rolle `kantine` – denselben Wert braucht Schritt 3
noch einmal, oder man setzt ihn vorher über `KANTINE_PASSWORT`. Dann legt es Rolle, Datenbank
und Rechte an, spielt `Sql/Kantine_Create_Tables_ohneCheck.sql` und `Sql/Kantine_Alter_Table.sql`
ein, füllt mit `--mit-testdaten` die Tabellen und druckt am Ende die Zeilenzahlen aller 27
Tabellen samt der Anzahl von CHECKs und Fremdschlüsseln. Jeder Schritt, der Daten löscht, wird
abgefragt – für einen Durchlauf ohne Rückfragen `--ohne-nachfrage` anhängen. `--locale` setzt die
Sortierung der Datenbank; die Locale muss dafür erzeugt sein (`sudo locale-gen de_DE.UTF-8`).
Den Stand ansehen, ohne etwas zu ändern:

```bash
sudo -u postgres /opt/kantine/deploy/db-einrichten.sh --pruefen
```

### Schritt 3 – Weboberfläche als Dauerdienst

```bash
cd /opt/kantine
sudo ./deploy/webapp-einrichten.sh --db-host <db-host> --db-name kantine \
     --db-role kantine --host 0.0.0.0 --port 8099 --starten
```

Das Skript fragt das Datenbank-Passwort ab und macht damit einen Testlauf der Oberflaeche gegen
die Datenbank. Passen Rechner oder Passwort nicht, bricht es ab – Zugangsdatei und Diener werden
dann nicht geschrieben, die zuvor angelegte `.venv` bleibt allerdings stehen. Danach schreibt es
`/etc/kantine-webapp.env` (nur für root lesbar), den Linux-Benutzer `kantine-webapp` und die Unit
`/etc/systemd/system/kantine-webapp.service`. Mit `--starten` läuft die Oberfläche sofort und
startet bei jedem Boot mit; ohne `--starten` bleibt sie angelegt und wartet auf
`sudo systemctl start kantine-webapp`. Steht PostgreSQL auf demselben Rechner, ist
`--db-host 127.0.0.1` die ruhigere Wahl; ganz ohne Diener arbeitet `--ohne-systemd`.

### Schritt 4 – Kontrollieren

```bash
systemctl status kantine-webapp --no-pager
journalctl -u kantine-webapp -n 40 --no-pager
curl -s http://127.0.0.1:8099/api/health      # {"ok":true,"version":"PostgreSQL ..."}
```

Im Browser dann `http://<rechnername-des-servers>:8099/`. `--host 0.0.0.0` heißt: von allen
Rechnern erreichbar (Standard ist `127.0.0.1`, also nur dieser Rechner). Falls eine Firewall
mitläuft, den Port nur für das eigene Netz öffnen – `sudo ufw status` zeigt, ob überhaupt
eine aktiv ist.

### Wenn die Datenbank auf einem anderen Rechner läuft

PostgreSQL von Debian/Ubuntu horcht standardmäßig nur auf der localhost-Adresse. Damit
`<db-host>` von einem anderen Rechner aus erreichbar ist:

```bash
# /etc/postgresql/<version>/main/postgresql.conf
listen_addresses = '*'
# /etc/postgresql/<version>/main/pg_hba.conf – Netz der Oberfläche eintragen
host    kantine    kantine    <netz>/24    scram-sha-256
# danach
sudo systemctl reload postgresql
```

Von Hand dasselbe Spiel wie in Schritt 2 – dann aber mit `-h <db-host>` und Passwort
(`PGPASSWORD=... psql -h <db-host> -U kantine -d kantine ...`).

### Änderungen aus dem Repo nachziehen

```bash
cd /opt/kantine
sudo git pull --ff-only
sudo systemctl restart kantine-webapp
```

Der Neustart gehört dazu. Die HTML-Dateien liest der Dienst bei jedem Aufruf von der
Platte, die Python-Routen kennt er erst seit seinem Start. Nach einem `git pull` ohne
Neustart kann deshalb schon der neue Knopf **Betrieb** erscheinen, während
`GET /betrieb` noch mit `{"detail":"Not Found"}` und HTTP 404 antwortet. Dasselbe
passiert, wenn `webapp-einrichten.sh --starten` erneut läuft, während
`kantine-webapp` schon aktiv ist: `systemctl enable --now` startet einen laufenden
Dienst nicht neu.

### Problembehebung: Betrieb liefert 404

Symptom: In der Datenpflege ist der Knopf **Betrieb** sichtbar, der Klick zeigt
`{"detail":"Not Found"}`, und im Protokoll steht `GET /betrieb` mit HTTP 404.

1. Dienst neu starten und die Seite auf dem Server selbst prüfen:

```bash
sudo systemctl restart kantine-webapp
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8099/betrieb
```

   Erwartet ist `200`. Danach die Seite im Browser neu laden.

2. Liefert `curl` den Code `000`, hat auf Port 8099 nichts geantwortet. Dann den
   Dienst und das Protokoll ansehen:

```bash
sudo systemctl status kantine-webapp --no-pager
sudo journalctl -u kantine-webapp -n 40 --no-pager
ss -ltnp | grep 8099
curl -v http://127.0.0.1:8099/betrieb
```

   `curl -v` muss `HTTP/1.1 200 OK` und die Seite „Kantine – Betrieb“ zeigen.
   Steht im Browser danach weiter `{"detail":"Not Found"}`, geht der Browser an
   eine andere Adresse als dieser `curl`. Dann die Adresse aus der Adresszeile
   mit `http://<rechner>:8099/betrieb` vergleichen.

3. Fehlt die Route auf der Platte, ist der neue Stand noch nicht im Projektordner:

```bash
grep -n 'def betrieb_seite' /opt/kantine/webapp/app.py
```

   Die Zeile `def betrieb_seite():` muss erscheinen. Sonst zuerst
   `sudo git pull --ff-only`, danach den Dienst neu starten.

Nur wenn der Testbestand neu eingespielt werden soll (das leert alle Tabellen):

```bash
sudo -u postgres ./deploy/db-einrichten.sh --nur-testdaten
```

`.venv/` und `deploy/sicherung/` stehen in `.gitignore` und bleiben beim `pull` unangetastet.
Nach `webapp-einrichten.sh` gehört der Projektordner dem Dienstbenutzer `kantine-webapp`,
deshalb meldet `git` sonst „dubious ownership" – einmal abstellen:

```bash
sudo git config --global --add safe.directory /opt/kantine
```

### Sicherung mit cron

`db-sicherung.sh` schreibt einen `pg_dump -Fc` nach `deploy/sicherung/` und behält die letzten
30 Läufe (Anzahl mit `--behalten`, zusätzlich lesbare `.sql` mit `--sql`). Als Linux-Benutzer
`postgres` ist dafür kein Passwort nötig:

```bash
sudo mkdir -p /opt/kantine/deploy/sicherung
sudo chown postgres:postgres /opt/kantine/deploy/sicherung
sudo -u postgres crontab -e
```

und dort täglich um halb drei:

```cron
30 3 * * * /opt/kantine/deploy/db-sicherung.sh >> /var/log/kantine-sicherung.log 2>&1
```

Zurückspielen: `sudo -u postgres ./deploy/db-sicherung.sh --zurueck <datei> --leer`. Läuft
das Sicherungsskript nicht als `postgres`, weicht man mit `--ausgabe <verzeichnis>` aus und
trägt `--host <db-host> --role <verwaltungsrolle>` nach.

## 2. Datenbank einrichten

Zieldatenbank ist PostgreSQL auf einem Ubuntu-Server; lokal funktioniert alles genauso mit
einer normalen PostgreSQL-Instanz. Oben läuft der Ablauf über `deploy/db-einrichten.sh` –
dieser Abschnitt erklärt, was das Skript tut, und darunter stehen dieselben Schritte von
Hand. Überall steht `<db-host>` als Platzhalter für den eigenen Datenbankrechner.

Das Skript legt Rolle `kantine`, Datenbank `kantine` und die Rechte an, spielt dann
`Sql/Kantine_Create_Tables_ohneCheck.sql` und `Sql/Kantine_Alter_Table.sql` ein und fragt
vor jedem Schritt, der Daten löscht, nach. Weitere Varianten:

| Aufruf | Wirkung |
| --- | --- |
| `--mit-testdaten` | zusätzlich `Sql/Kantine_Testdaten.sql` einspielen (leert alle Tabellen) |
| `--nur-testdaten` | nur die Testdaten neu einspielen, Tabellen bleiben |
| `--neu` | Datenbank vorher komplett wegwerfen und leer anlegen |
| `--pruefen` | nichts ändern, nur den Stand ausgeben |
| `--ohne-nachfrage` | für Automatisierung: keine Rückfragen bei löschenden Schritten |

Von Hand sind es dieselben Schritte:

```bash
sudo -u postgres psql -c "CREATE DATABASE kantine ENCODING 'UTF8';"
sudo -u postgres psql -c "CREATE USER kantine WITH PASSWORD 'geheim';"
sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE kantine TO kantine;"
sudo -u postgres psql -d kantine -c "ALTER SCHEMA public OWNER TO kantine;"

psql -h <db-host> -U kantine -d kantine -v ON_ERROR_STOP=1 \
     -f Sql/Kantine_Create_Tables_ohneCheck.sql
psql -h <db-host> -U kantine -d kantine -v ON_ERROR_STOP=1 \
     -f Sql/Kantine_Alter_Table.sql
psql -h <db-host> -U kantine -d kantine -v ON_ERROR_STOP=1 \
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

## 3. Testdaten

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

## 4. Weboberfläche

FastAPI + psycopg2 auf der Serverseite, HTML/CSS/JS im Browser. Anmelden kann man
sich nicht – die Oberflaeche also nur im internen Netz laufen lassen.

Fuer den Dauereinsatz auf Ubuntu richtet `deploy/webapp-einrichten.sh` alles ein (virtuelle
Umgebung, Zugangsdatei `/etc/kantine-webapp.env`, systemd-Dienst `kantine-webapp`): der
komplette Ablauf mit allen Optionen steht in Abschnitt 1, Schritt 3. Kurzform:

```bash
cd /opt/kantine
sudo ./deploy/webapp-einrichten.sh --db-host <db-host> --db-name kantine \
     --db-role kantine --host 0.0.0.0 --port 8099 --starten
systemctl status kantine-webapp        # laeuft das?
journalctl -u kantine-webapp -f        # Protokoll mitlesen
```

Von Hand dieselben Schritte:

```bash
cd webapp
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
PGHOST=<db-host> PGPORT=5432 PGDATABASE=kantine PGUSER=kantine PGPASSWORD=geheim \
  PGSCHEMA=public uvicorn app:app --host 0.0.0.0 --port 8099
```

Dann `http://<rechner>:8099/`. Port 8080 ist auf vielen Rechnern schon belegt,
deshalb 8099 (oder 8123) nehmen.

| Umgebungsvariable | Bedeutung | Standard |
| --- | --- | --- |
| `PGHOST`, `PGPORT`, `PGDATABASE`, `PGUSER`, `PGPASSWORD` | Verbindung, wie libpq sie kennt | `PGHOST` `127.0.0.1`, `PGPORT` `5432`, `PGDATABASE`/`PGUSER` `kantine` |
| `PGSCHEMA` | Schema mit den Kantine-Tabellen | `public` |
| `DDL_FILE` | DDL-Datei nur fuer die Schreibweise der Anzeigenamen | `Sql/Kantine_Create_Tables_ohneCheck.sql` |
| `KANTINE_PORT`, `KANTINE_BIND` | nur in der Zugangsdatei: Port und Adresse fuer den Diener | `8099`, `127.0.0.1` |

Der Diener, den das Skript schreibt (`/etc/systemd/system/kantine-webapp.service`) –
Passwort steht in `/etc/kantine-webapp.env` (nur root lesbar), nicht in der Unit-Datei:

```ini
[Unit]
Description=Kantine-Datenbankpflege
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=kantine-webapp
WorkingDirectory=/opt/kantine/webapp
EnvironmentFile=/etc/kantine-webapp.env
ExecStart=/opt/kantine/.venv/bin/uvicorn app:app --host ${KANTINE_BIND} --port ${KANTINE_PORT}
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
```

Zurueck zum Datenbestand: `deploy/db-sicherung.sh` schreibt einen `pg_dump`-Lauf nach
`deploy/sicherung/` (ist in `.gitignore`), auf Wunsch auch als lesbare `.sql`-Datei, und
haelt die letzten 30 Laeufe bereit. Zurueckspielen mit
`./deploy/db-sicherung.sh --zurueck <datei> --leer`. Wie der cron-Tag fuer eine
regelmäßige Sicherung eingetragen wird, steht in Abschnitt 1 unter „Sicherung mit cron".

Was die Oberflaeche kann:

* Tabellen nach Sachgebieten sortiert in der Seitenleiste, Suche ueber Tabellen und Zeilen
* eigene Maske je Datensatz mit Pflichtfeldern, Standardwerten, Foreign-Key-Auswahllisten,
  Datums- und Zahlsteuerungen, Auswahlliste fur vorgebbare Werte (z. B. Geschlecht)
* abhaengige Zeilen direkt unter dem Datensatz, damit vor dem Loeschen sichtbar ist,
  was noch haengt
* Regeln (PK, FK, CHECK) als Klartext an der Maske, CHECKs zusaetzlich als Fachtext
  – z. B. "Ein Entlassungsdatum darf nicht vor dem Einstellungsdatum liegen."
* Eingaben werden vor dem Absenden geprueft (Pflichtfelder, Zahlform, Ganzzahligkeit);
  falsche Felder rot markiert, die Datenbank wird in dem Fall gar nicht gefragt.
  Deutsche Zahlenschreibweise (`1.234,5`) unterwegs nach `1234.5`
* geloeschte Zeile laesst sich ueber den Toast-Knopf "rückgängig machen" zurueckholen
* Anzeigegrenze je Tabelle (50 bis 1000 Zeilen) plus Knopf "mehr Zeilen laden", damit
  grosse Tabellen nicht blockieren
* CSV-Knopf: die gerade sichtbare Ansicht (Tabelle, Suche, Sortierung) als Datei,
  Semikolon-getrennt mit Umlauten, direkt in Excel oeffnen mit den deutschen Spaltennamen
* Alt + hoch / runter schaltet in der Maske zur vorherigen / naechsten Zeile des Rasters
* abgelehnte Aenderungen werden mit Fachtext, Regelname und SQLSTATE gezeigt statt
  nur mit der PostgreSQL-Meldung
* SQL-Konsole mit sechs fertigen Auswertungen: Zeilenzahlen je Tabelle, alle Regeln,
  Abrechnung, Wochenplan, Speisekarte, Personal und fehlende Zuordnungen
* "Neu verbinden" holt Schema und Verbindung frisch, falls der Server neu gestartet wurde

Anzeigename und Beschriftungen kommen aus der DDL-Datei, weil PostgreSQL alle
Bezeichner in Kleinschreibung umwandelt – in der Maske steht wieder
`Abteilungskennung`, in der Datenbank bleibt `abteilungskennung`.

## 5. Prüfhelfer in `tools/`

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
node smoke.mjs                    # Browser-Durchgang: anlegen, ablehnen, loeschen,
                                  # Zeile zurueckholen, Anzeigegrenze, CSV-Datei,
                                  # Eingabepruefung, alle SQL-Vorlagen
```

Wichtig: PGlite bedient nur **eine** Verbindung gleichzeitig. Stufe 1 laeuft deshalb
bei ausgeschalteter Web-Oberflaeche, die Stufen 2 und 3 mit laufender Oberflaeche.
Fuer `smoke.mjs` einmal `npx playwright install chromium` ausfuehren.

`merge.py` und `part_a.sql` … `part_e.sql` sind der Entstehungsweg der
Testdaten-Datei (Teile ohne Umlaute, Zusammenfuegen mit Umlauten). Fuer den Betrieb
sind sie nicht noetig.

## 6. Bekannte Grenzen

* `Zubereiten` hat `PersNr` als Primary Key – pro Person genau ein Speiseplan.
* `SPEISE` haengt an einer `RECHNUNGSPOSITION`: erst Rechnung und Position anlegen,
  dann die dazugehörige Speise.
* `FESTLEGEN.Wochentag` und mehrere Datumsfelder haben keine Fremdschluessel-Regel;
  die Oberflaeche prueft dort nicht, die Datenbank auch nicht.
* Die Oberflaeche aendert keine Schemata – fuer `CREATE`/`ALTER` die SQL-Konsole
  oder `psql` benutzen.
* Eine ausfuehrliche Pruefung der DDL samt Belegen, Verbesserungsvorschlaegen und
  offenen Fachfragen steht in `SQL-Pruefbericht.md`. Umgesetzt ist daraus nichts.
