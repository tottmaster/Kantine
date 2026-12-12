"""Prueft store.py und die HTTP-API gegen schon laufende Prozesse.

Voraussetzung:
  Datenbank  PGlite  auf 127.0.0.1:5433   (node serve.mjs)
  Oberflaeche uvicorn app:app auf 127.0.0.1:8123

Die Umgebungsvariablen (PGHOST, PGPORT, ...) werden hier gesetzt, so wie sie
auch die Oberflaeche braucht. Fuer den echten Server einfach auf
PGHOST=192.168.5.88 und die passende Datenbank umstellen.
"""
import json
import os
import pathlib
import sys
import traceback
import urllib.error
import urllib.request

WEBAPP = str(pathlib.Path(__file__).resolve().parent.parent / "webapp")
BASE = "http://127.0.0.1:8123"

os.environ.update(PGHOST="127.0.0.1", PGPORT="5433", PGDATABASE="postgres",
                  PGUSER="probe", PGPASSWORD="probe", PGSCHEMA="public")
sys.path.insert(0, WEBAPP)

problems = []

# PGlite (der lokale Ersatz fuer den PostgreSQL-Server) bedient immer nur EINE
# Verbindung. Deshalb Stufe 1 (store.py direkt) laufen lassen, solange die
# Oberflaeche NICHT laeuft, afterwards the app start and run stages 2 and 3:
#   python check.py 1      -> nur store.py direkt
#   python check.py 23     -> nur HTTP-API und SQL-Vorlagen
STUFEN = [c for c in (sys.argv[1] if len(sys.argv) > 1 else "123") if c in "123"]


def _skip(label, fn, show=0):
    print(f"--skip   {label}")
    return None


def _skip2(label, fn):
    print(f"--skip   {label}")
    return None


def step(label, fn, show=600):
    try:
        value = fn()
        text = json.dumps(value, ensure_ascii=False, default=str)
        print(f"OK       {label}: {text[:show]}")
        return value
    except Exception as exc:  # noqa: BLE001
        problems.append(label)
        info = getattr(exc, "as_dict", lambda: {"message": str(exc)})()
        print(f"FEHLER   {label}: {json.dumps(info, ensure_ascii=False)[:400]}")
        if not hasattr(exc, "as_dict"):
            traceback.print_exc()
        return None


def expect_error(label, fn):
    """Absichtlich falsche Eingabe: sie muss als Datenbankfehler ankommen."""
    try:
        value = fn()
        problems.append(label)
        print(f"ZU VIEL  {label}: hat durchgegangen -> "
              f"{json.dumps(value, ensure_ascii=False, default=str)[:200]}")
    except Exception as exc:  # noqa: BLE001
        info = getattr(exc, "as_dict", lambda: {"message": str(exc)})()
        print(f"OK       {label}: [{info.get('code')}] {info.get('message')} "
              f"| {info.get('constraint') or ''} | {(info.get('hint') or '')[:110]}"
              f"| {(info.get('detail') or '')[:80]}")


print("--------- Stufe 1: store.py direkt ---------")
if "1" not in STUFEN:
    step, expect_error = _skip, _skip2
from store import store  # noqa: E402

names = step("Tabellen", lambda: sorted(store.schema()), 900)
step("Labels (Auszug)", lambda: {
    t: store.schema()[t]["label"] for t in
    ["angestellte", "bestehen_aus", "speiseplanelement", "zubereiten"]})
step("Spaltenlabels angestellte", lambda: [
    c["label"] for c in store.schema()["angestellte"]["columns"]])
step("meta_line angestellte", lambda: store.meta_line("angestellte"), 900)
step("meta_line festlegen", lambda: store.meta_line("festlegen"), 900)
step("meta_line speise", lambda: store.meta_line("speise"), 900)
step("gross gekloppt: RECHNUNG", lambda: store.table("RECHNUNG")["name"])
step("gemischt: Bestehen_Aus", lambda: store.table("Bestehen_Aus")["name"])

counts = step("Zeilenzahlen", lambda: {
    t["name"]: t["row_count"] for t in store.list_tables()}, 900)
if counts and len(counts) != 27:
    problems.append("27 Tabellen erwartet")

step("rows rechnung", lambda: store.rows("rechnung")["total"])
step("rows filiale Suche clausthal",
     lambda: store.rows("filiale", search="clausthal")["total"])
step("rows abteilung sortiert", lambda: [
    r[store.columns_of("abteilung")[1]]
     for r in store.rows("abteilung", order="Abteilungsname")["rows"]])
step("rows mit fremder Sortierspalte", lambda: store.rows(
    "abteilung", order="UmsatzSteuerID")["total"])
step("Kandidaten angestellte.Abteilungskennung",
     lambda: store.candidates("angestellte", "Abteilungskennung")[0]["rows"][:2], 500)
step("Kandidaten klein geschrieben",
     lambda: store.candidates("angestellte", "abteilungskennung")[0]["ref_table"])
step("Kandidaten bestehen_aus (2 Fremdschluessel)",
     lambda: [c["ref_table"] for c in
              store.candidates("bestehen_aus", "SpeisenBezeichnung")])

kids = step("Kinder Filiale 4", lambda: [
    (c["label"], c["count"]) for c in
    store.children("filiale", {"Abteilungskennung": 4})])
if kids and not any(n > 0 for _, n in kids):
    problems.append("Kinder Filiale 4")

new = step("insert kategorie", lambda: store.insert("kategorie", {
    "KategorieName": "PRUEFKATEGORIE", "KategrieBeschreibung": "nur ein Test"}))
step("update kategorie", lambda: store.update("kategorie", {
    "KategorieName": "PRUEFKATEGORIE"}, {"KategrieBeschreibung": "geaendert"}))
step("delete kategorie", lambda: store.delete("kategorie", {
    "KategorieName": "PRUEFKATEGORIE"}))

def wert(spalte: str, sql: str):
    """Einzelner Wert aus der Datenbank, erst bei Bedarf geholt.

    PGlite bedient nur eine Verbindung gleichzeitig: ein direfter Zugriff
    waehrend die Oberflaeche laeuft wuerde deren Verbindung verdrängen."""
    return store.query(sql)[1][0][spalte]


SPEISE_SQL = 'SELECT "speisenbezeichnung" AS n FROM speise ORDER BY 1 LIMIT 1'
KOCH_SQL = 'SELECT "persnr" AS p FROM zubereiten ORDER BY 1 LIMIT 1'

for label, call in [
    ("CHECK Geschlecht x", lambda: store.update(
        "angestellte", {"PersNr": 1001}, {"Geschlecht": "x"})),
    ("CHECK Entlassung vor Einstellung", lambda: store.update(
        "angestellte", {"PersNr": 1010}, {"EntlassungsDatum": "1999-01-01"})),
    ("Fremdschluessel Abteilung 999", lambda: store.update(
        "angestellte", {"PersNr": 1001}, {"Abteilungskennung": 999})),
    ("Primary Key doppelt", lambda: store.insert("angestellte", {
        "PersNr": 1001, "Name": "Duplikat", "Vorname": "D", "Geschlecht": "d",
        "EinstellungsDatum": "2026-01-01", "Abteilungskennung": 1})),
    ("Pflichtfeld fehlt", lambda: store.insert("filiale", {"ort": "Nur Ort"})),
    ("ZUGEORDNET-PK-Falle", lambda: store.insert("zugeordnet", {
        "Kalenderwoche": 53, "Musterspeiseplan_ID": 1, "Abteilungskennung": 4})),
    ("Zubereiten UNIQUE(PersNr)", lambda: store.insert("zubereiten", {
        "Datum": "2026-12-14", "SpeisenBezeichnung": wert("n", SPEISE_SQL),
        "PersNr": wert("p", KOCH_SQL)})),
    ("Speise ohne zugehoerige Rechnung", lambda: store.update(
        "speise", {"SpeisenBezeichnung": wert("n", SPEISE_SQL)},
        {"RechnungsNr": 99999, "Positionsnummer": 1})),
    ("Zeile nicht gefunden", lambda: store.update(
        "angestellte", {"PersNr": 424242}, {"Vorname": "X"})),
    ("Unbekannte Spalte", lambda: store.update(
        "angestellte", {"PersNr": 1001}, {"Hacker": "X"})),
    ("Unbekannte Tabelle", lambda: store.rows("gibt-es-nicht")),
    ("Angriff auf Bezeichner", lambda: store.rows('rechnung"; drop table speise;--')),
    ("Aendern ohne Wert", lambda: store.update(
        "angestellte", {"PersNr": 1001}, {})),
]:
    expect_error(label, call)

step("Zuspruch nach den Fehlern", lambda: store.query(
    "SELECT count(*) AS anzahl FROM angestellte")[1])

if "2" not in STUFEN:
    print("\nProbleme:", problems if problems else "keine")
    raise SystemExit(0)

print("\n--------- Stufe 2: HTTP-API ---------")


def call(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(BASE + path, data=data, method=method,
                                 headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as res:
            raw = res.read().decode()
            status = res.status
    except urllib.error.HTTPError as exc:
        return exc.code, exc.read().decode()
    except Exception as exc:  # noqa: BLE001
        return 0, str(exc)
    try:
        return status, json.loads(raw) if raw else {}
    except json.JSONDecodeError:
        return status, {"html": f"{len(raw)} Zeichen"}


def http(label, method, path, body=None, expect=200, show=300):
    status, res = call(method, path, body)
    text = res if isinstance(res, str) else json.dumps(res, ensure_ascii=False,
                                                       default=str)
    flag = "" if status == expect else f"   <== erwartet {expect}"
    if status != expect:
        problems.append(f"HTTP {label}")
    print(f"{status} {label} [{method} {path}]: {text[:show]}{flag}")
    return res


http("Startseite", "GET", "/")
health = http("Gesundheit", "GET", "/api/health", show=400)
if isinstance(health, dict) and health.get("tables") != 27:
    problems.append("Health Tabellenzahl")
tabs = http("Tabellen", "GET", "/api/tables", show=200)
if isinstance(tabs, dict):
    print("   ", [t["label"] for t in tabs["tables"]][:8], "...")
http("Einzelne Tabelle", "GET", "/api/table/rechnung", show=250)
http("Zeilen", "GET", "/api/rows?table=rechnung&limit=3", show=400)
http("Zeilen gross gekloppt", "GET", "/api/rows?table=RECHNUNG&limit=1", show=200)
http("Suche", "GET", "/api/rows?table=angestellte&search=mann", show=200)
http("Sortieren", "GET", "/api/rows?table=abteilung&order=Abteilungsname", show=200)
http("Auswahloptionen", "GET",
     "/api/candidates?table=angestellte&column=Abteilungskennung", show=400)
http("Auswahloptionen mehrspaltig", "GET",
     "/api/candidates?table=festlegen&column=Musterspeiseplan_ID", show=400)
http("Kinder", "POST", "/api/children",
     {"table": "filiale", "pk": {"Abteilungskennung": 4}}, show=300)
http("Einfuegen", "POST", "/api/insert", {"table": "kategorie", "values": {
    "KategorieName": "API-TEST", "KategrieBeschreibung": "kurzer Test"}}, show=300)
http("Aendern", "POST", "/api/update", {"table": "kategorie",
     "pk": {"KategorieName": "API-TEST"},
     "values": {"KategrieBeschreibung": "geaendert"}}, show=300)
http("Loeschen", "POST", "/api/delete",
     {"table": "kategorie", "pk": {"KategorieName": "API-TEST"}}, show=200)
http("Doppelung abgewehrt", "POST", "/api/insert",
     {"table": "kategorie", "values": {"KategorieName": "Suppe"}}, expect=400)
http("Falsche Tabelle", "GET", "/api/rows?table=fehlt", expect=400)
http("Boser Tabellenname", "GET",
     "/api/rows?table=rechnung%22%3B%20drop%20table%20speise%3B--", expect=400)
http("Neu verbinden", "POST", "/api/reconnect", {}, show=200)

print("\n--------- Stufe 3: SQL-Vorlagen der Oberflaeche ---------")
import re  # noqa: E402

data_js = open(os.path.join(WEBAPP, "static", "data.js"), encoding="utf-8").read()
bodies = re.findall(r"^  (\w+): `([\s\S]*?)`,?$", data_js, re.M)
if len(bodies) < 6:
    problems.append("Presets gefunden")
for name, sql in bodies:
    sql = sql.rstrip(",;") or "SELECT 1"
    res = http(f"Vorlage {name}", "POST", "/api/sql", {"statement": sql},
               show=160)
    if isinstance(res, dict) and res.get("error"):
        problems.append(f"Vorlage {name}")

print("\nProbleme:", problems if problems else "keine")
