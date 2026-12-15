"""Datenbankanbindung und Schema-Introspection fuer die Kantine-Oberflaeche.

Die Konfiguration erfolgt ueber Umgebungsvariablen. Rechnername und Adresse der
Datenbank stehen nicht im Code, sie kommen aus der Umgebung bzw. bei systemd aus
/etc/kantine-webapp.env:

    PGHOST     Rechnername oder IP des Datenbankservers (Standard: 127.0.0.1)
    PGPORT     5432
    PGDATABASE kantine
    PGUSER     kantine
    PGPASSWORD ...
    PGSCHEMA   public
"""

from __future__ import annotations

import csv
import io
import os
import pathlib
import re
import threading
from typing import Any

import psycopg2
import psycopg2.extras

_NAME_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")


class DbError(Exception):
    """Fachnah meldbarer Datenbankfehler inkl. Constraint-Name und Hinweis."""

    def __init__(self, message: str, code: str = "", constraint: str = "",
                 detail: str = "", hint: str = ""):
        super().__init__(message)
        self.message = message
        self.code = code
        self.constraint = constraint
        self.detail = detail
        self.hint = hint

    def as_dict(self) -> dict:
        return {"code": self.code, "message": self.message,
                "constraint": self.constraint, "detail": self.detail,
                "hint": self.hint}


# ----------------------------------------------------------------------
# Datenbankfehler in eine Rueckmeldung fuer Menschen uebersetzen
# ----------------------------------------------------------------------
# Die CHECK-Regeln stammen aus Sql/Kantine_Alter_Table.sql. PostgreSQL schreibt
# Constraint-Namen klein, deshalb stehen sie hier klein.
_CHK_TEXTE = {
    "chk_geschlecht": "Das Geschlecht muss m, w oder d sein.",
    "chk_entlassungsdatum": "Ein Entlassungsdatum darf nicht vor dem "
                            "Einstellungsdatum liegen.",
    "chk_anzahl_plaetze": "Die Zahl der Plaetze darf nicht negativ sein.",
    "chk_einkaufspreis": "Der Einkaufspreis darf nicht negativ sein.",
    "chk_enddatum": "Ein Enddatum darf nicht vor dem Startdatum liegen.",
    "chk_anzahl_identischer_speisen": "Die Anzahl identischer Speisen darf "
                                      "nicht negativ sein.",
    "chk_endeabwesend": "Eine Abwesenheit darf nicht vor ihrem Ende enden.",
    "chk_menge_pro_portion": "Die Menge pro Portion darf nicht negativ sein.",
    "chk_kalenderwoche": "Die Kalenderwoche muss groesser als 0 sein.",
}

_SQLSTATE_TEXTE = {
    "23505": "Diesen Wert gibt es schon. Bitte einen anderen Wert nehmen oder "
             "die vorhandene Zeile bearbeiten.",
    "23503": "Es fehlt ein passender Datensatz in der anderen Tabelle.",
    "23514": "Der Wert verletzt eine Regel der Tabelle.",
    "23502": "Dieses Feld darf nicht leer sein.",
    "22003": "Der Wert ist zu gross fuer den Datentyp der Spalte.",
    "22001": "Der Wert ist zu lang fuer die Spalte.",
    "22P02": "Der Wert passt nicht zum Datentyp (Zahl, Datum oder ahnliches).",
    "42P01": "Diese Tabelle gibt es im aktuellen Schema nicht.",
    "42703": "Diese Spalte gibt es in dieser Tabelle nicht.",
    "42601": "Die SQL-Abfrage ist luckenhaft oder zu weit gegangen.",
    "25006": "Diese Datenbank ist nur lesend geoeffnet.",
    "57014": "Die Abfrage wurde abgebrochen.",
}


def error_hint(code: str, constraint: str = "", detail: str = "",
               schema: dict | None = None) -> str:
    """Fachnahe Hilftexte zu den Fehlercodes, die hier am haeufigsten auftreten."""
    if constraint and constraint in _CHK_TEXTE:
        return _CHK_TEXTE[constraint]
    if detail and "still referenced" in detail:
        return ("Es werden noch Zeilen in einer anderen Tabelle gefunden. "
                "Diese zuerst loeschen oder auf eine andere Zeile umhaengen.")
    if code == "23503" and constraint and schema:
        for meta in schema.values():
            for fk in meta.get("foreign_keys", []):
                if fk["name"] == constraint:
                    return ("Wert muss in {} ({}) existieren.".format(
                        fk.get("ref_label") or fk["ref_table"],
                        ", ".join(fk["ref_columns"])))
    return _SQLSTATE_TEXTE.get(code, "")


def conn_params() -> dict:
    return {
        "host": os.environ.get("PGHOST", "127.0.0.1"),
        "port": int(os.environ.get("PGPORT", "5432")),
        "dbname": os.environ.get("PGDATABASE", "kantine"),
        "user": os.environ.get("PGUSER", "kantine"),
        "password": os.environ.get("PGPASSWORD", ""),
    }


def schema_name() -> str:
    return os.environ.get("PGSCHEMA", "public")


def check_identifier(name: str) -> str:
    """Schutz gegen SQL-Injection in Bezeichnern (Tabellen-/Spaltennamen)."""
    if not name or not _NAME_RE.match(name) or len(name) > 63:
        raise DbError(f"Ungueltiger Name: {name!r}")
    return name


# ----------------------------------------------------------------------
# Schreibweise der Bezeichner
# ----------------------------------------------------------------------
# Das Projekt legt seine Tabellen ohne Anfuehrungszeichen an, PostgreSQL legt
# sie deshalb klein ab (SPEISE -> speise, SpeisenBezeichnung ->
# speisenbezeichnung). Fuer eine Oberflaeche, die sich an ERD und Glossar
# orientieren soll, ist das unleslich. Deshalb wird die Originalschreibweise
# aus der Create-Tabelle-Datei gelesen; fehlt sie, bleiben die DB-Namen stehen.

_DDL_LABELS: dict[str, dict] | None = None
_DDL_LOCK = threading.Lock()
_SKIP_WORDS = {"primary", "foreign", "unique", "check", "constraint", "exclude",
               "using", "with", "deferrable", "on"}


def ddl_path() -> str:
    """DDL-Datei mit der Schreibweise der Bezeichner (optional)."""
    default = pathlib.Path(__file__).resolve().parent.parent / "Sql" / (
        "Kantine_Create_Tables_ohneCheck.sql")
    return os.environ.get("DDL_FILE", str(default))


def ddl_labels() -> dict[str, dict]:
    global _DDL_LABELS
    with _DDL_LOCK:
        if _DDL_LABELS is not None:
            return _DDL_LABELS
        labels: dict[str, dict] = {}
        current = None
        try:
            with open(ddl_path(), encoding="utf-8", errors="replace") as handle:
                for line in handle:
                    text = line.strip()
                    if not text or text.startswith("--"):
                        continue
                    upper = text.upper()
                    if upper.startswith(("CREATE TABLE ", "ALTER TABLE ")):
                        parts = text.split()
                        if len(parts) < 3:
                            continue
                        raw = parts[2].strip('",;')
                        labels.setdefault(raw.lower(), {"label": raw, "columns": {}})
                        current = raw.lower() if upper.startswith("CREATE TABLE") else None
                        continue
                    if text.startswith(")"):
                        current = None
                        continue
                    if current is None:
                        continue
                    first = text.split()[0].strip("(,")
                    if not _NAME_RE.fullmatch(first) or first.lower() in _SKIP_WORDS:
                        continue
                    labels[current]["columns"][first.lower()] = first
        except OSError:
            labels = {}
        _DDL_LABELS = labels
        return labels


def apply_labels(tables: dict[str, dict]) -> None:
    """Haengt Anzeigenamen (label) an die Schema-Metadaten an."""
    labels = ddl_labels()
    for name, meta in tables.items():
        source = labels.get(name) or {}
        meta["label"] = source.get("label") or name.upper()
        columns = source.get("columns") or {}
        for col in meta["columns"]:
            col["label"] = columns.get(col["name"], col["name"])
    for meta in tables.values():
        for fk in meta["foreign_keys"]:
            ref = fk["ref_table"]
            fk["ref_label"] = tables[ref]["label"] if ref in tables else ref


class Store:
    """Kapselt Verbindung, Schema-Wissen und die Zeilenzugriffe."""

    def __init__(self) -> None:
        self._conn = None
        self._lock = threading.Lock()
        self._schema: dict[str, dict] | None = None

    # ------------------------------------------------------------------
    # Verbindung
    # ------------------------------------------------------------------
    def connection(self):
        if self._conn is None or self._conn.closed:
            try:
                self._conn = psycopg2.connect(**conn_params())
            except psycopg2.Error as exc:
                raise DbError(
                    "Verbindung zur PostgreSQL-Server nicht moeglich: "
                    + str(exc).strip()) from exc
            self._conn.autocommit = False
        return self._conn

    def reset_connection(self) -> None:
        if self._conn is not None and not self._conn.closed:
            self._conn.rollback()
            self._conn.close()
        self._conn = None

    # Fehlercodes, die eine kaputte Verbindung bedeuten - zum Beispiel nachdem
    # der PostgreSQL-Dienst neu gestartet wurde.
    _VERBINDUNGS_CODES = {"08000", "08001", "08003", "08006", "08007",
                          "57P01", "57P02", "57P03"}

    def _forget_if_broken(self, conn) -> None:
        """Rollback, wenn moeglich; bei einer toten Verbindung die Verbindung weg."""
        if conn.closed:
            self.reset_connection()
        else:
            try:
                conn.rollback()
            except psycopg2.Error:
                self.reset_connection()

    def _run(self, sql: str, args=None):
        """SQL ausfuehren, erfolgreiches commiten, Fehler als DbError melden.
        Eine abgebrochene Verbindung wird genau einmal neu aufgebaut."""
        with self._lock:
            for versuch in (1, 2):
                conn = self.connection()
                try:
                    cur = conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor)
                    cur.execute(sql, args)
                    rows = [dict(r) for r in cur.fetchall()] if cur.description else []
                    cols = [d.name for d in cur.description] if cur.description else []
                    conn.commit()
                    return cols, rows, cur.rowcount
                except psycopg2.Error as exc:
                    diag = exc.diag
                    code = diag.sqlstate or ""
                    broken = conn.closed or code in self._VERBINDUNGS_CODES
                    if versuch == 1 and broken:
                        self._forget_if_broken(conn)
                        continue
                    self._forget_if_broken(conn)
                    constraint = diag.constraint_name or ""
                    detail = (diag.message_detail or "").strip()
                    raise DbError(
                        (diag.message_primary or str(exc)).strip(),
                        code=code,
                        constraint=constraint,
                        detail=detail,
                        hint=error_hint(code, constraint, detail, self._schema),
                    ) from exc

    def query(self, sql: str, args=None):
        return self._run(sql, args)

    def transaction(self, fn):
        """Mehrere Aussagen in einer Transaktion. fn(cursor) liefert das Ergebnis.

        Ein Fehler macht alles rueckgaengig. Die Verbindung wird bei einem
        Abbruch genau einmal neu aufgebaut, analog zu _run.
        """
        with self._lock:
            for versuch in (1, 2):
                conn = self.connection()
                try:
                    cur = conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor)
                    try:
                        result = fn(cur)
                    except DbError:
                        self._forget_if_broken(conn)
                        raise
                    conn.commit()
                    return result
                except psycopg2.Error as exc:
                    diag = exc.diag
                    code = diag.sqlstate or ""
                    broken = conn.closed or code in self._VERBINDUNGS_CODES
                    if versuch == 1 and broken:
                        self._forget_if_broken(conn)
                        continue
                    self._forget_if_broken(conn)
                    constraint = diag.constraint_name or ""
                    detail = (diag.message_detail or "").strip()
                    raise DbError(
                        (diag.message_primary or str(exc)).strip(),
                        code=code,
                        constraint=constraint,
                        detail=detail,
                        hint=error_hint(code, constraint, detail, self._schema),
                    ) from exc

    # ------------------------------------------------------------------
    # Schema-Introspection
    # ------------------------------------------------------------------
    def schema(self, refresh: bool = False) -> dict[str, dict]:
        if self._schema is None or refresh:
            self._schema = self._read_schema()
        return self._schema

    def table(self, name: str) -> dict:
        """Metadaten einer Tabelle. Namen werden nachtraglich nicht gross
        geschrieben: das Projekt legt die Tabellen ohne Anfuehrungszeichen an,
        PostgreSQL speichert sie deshalb klein. Gesuche wie "RECHNUNG" oder
        "Rechnung" zeigen auf dieselbe Tabelle."""
        check_identifier(name)
        sch = self.schema()
        key = name.strip().lower()
        if key not in sch:
            key = next((k for k in sch if k.lower() == key), None)
        if key is None:
            raise DbError(f"Tabelle {name} existiert nicht im Schema {schema_name()}")
        return sch[key]

    def _read_schema(self) -> dict[str, dict]:
        sch = schema_name()
        _, cols, _ = self.query("""
            SELECT c.relname AS tbl, a.attname AS name, a.attnum AS pos,
                   format_type(a.atttypid, a.atttypmod) AS type,
                   NOT a.attnotnull AS nullable,
                   COALESCE(a.attidentity, '') AS identity,
                   pg_get_expr(d.adbin, d.adrelid) AS default_value,
                   col_description(c.oid, a.attnum) AS comment
            FROM pg_attribute a
            JOIN pg_class c ON c.oid = a.attrelid
            JOIN pg_namespace n ON n.oid = c.relnamespace
            LEFT JOIN pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum
            WHERE n.nspname = %s AND c.relkind = 'r'
              AND a.attnum > 0 AND NOT a.attisdropped
            ORDER BY c.relname, a.attnum
        """, (sch,))

        _, cons, _ = self.query("""
            SELECT con.conname AS name, con.contype AS kind,
                   con.conrelid::regclass::text AS tbl,
                   con.confrelid::regclass::text AS reftbl,
                   con.conkey AS cols, con.confkey AS refcols,
                   COALESCE(con.confdeltype::text, '') AS on_delete,
                   pg_get_constraintdef(con.oid) AS definition
            FROM pg_constraint con
            JOIN pg_namespace n ON n.oid = con.connamespace
            WHERE n.nspname = %s AND con.contype IN ('p', 'u', 'f', 'c')
            ORDER BY con.conrelid, con.conname
        """, (sch,))

        attnames: dict[str, dict[int, str]] = {}
        tables: dict[str, dict] = {}
        for col in cols:
            tbl = col["tbl"]
            tables.setdefault(tbl, {"name": tbl, "columns": [], "primary_key": [],
                                    "foreign_keys": [], "unique": [], "checks": [],
                                    "comment": ""})
            tables[tbl]["columns"].append({
                "name": col["name"], "position": col["pos"], "type": col["type"],
                "nullable": col["nullable"], "identity": col["identity"],
                "default": col["default_value"], "comment": col["comment"],
            })
            attnames.setdefault(tbl, {})[col["pos"]] = col["name"]

        for con in cons:
            tbl = con["tbl"]
            if tbl not in tables:
                continue
            names = [attnames[tbl][k] for k in (con["cols"] or [])]
            entry = {"name": con["name"], "columns": names,
                     "definition": con["definition"]}
            if con["kind"] == "p":
                tables[tbl]["primary_key"] = names
            elif con["kind"] == "u":
                tables[tbl]["unique"].append(entry)
            elif con["kind"] == "c":
                entry["text"] = _CHK_TEXTE.get(con["name"], "")
                tables[tbl]["checks"].append(entry)
            elif con["kind"] == "f":
                entry["ref_table"] = con["reftbl"]
                entry["ref_columns"] = [attnames.get(con["reftbl"], {}).get(k, "?")
                                        for k in (con["refcols"] or [])]
                entry["on_delete"] = con["on_delete"]
                tables[tbl]["foreign_keys"].append(entry)
        apply_labels(tables)
        return tables

    # ------------------------------------------------------------------
    # Zeilen
    # ------------------------------------------------------------------
    def columns_of(self, table: str) -> list[str]:
        return [c["name"] for c in self.table(table)["columns"]]

    def column(self, table: str, name: str) -> dict:
        """Metadaten einer Spalte; die Grossschreibung ist egal."""
        meta = self.table(table)
        want = check_identifier(name).lower()
        for col in meta["columns"]:
            if col["name"].lower() == want:
                return col
        raise DbError(f"Spalte {name} gibt es in {meta['label']} nicht")

    def canon(self, table: str, values: dict) -> dict:
        """Schluessel (Spaltennamen) auf die in der DB Schreibweise bringen."""
        out = {}
        for key, raw in (values or {}).items():
            out[self.column(table, key)["name"]] = raw
        return out

    def list_tables(self) -> list[dict]:
        out = []
        for name, meta in sorted(self.schema().items()):
            _, rows, _ = self.query(f'SELECT count(*) AS n FROM "{meta["name"]}"')
            meta = dict(meta)
            meta["row_count"] = rows[0]["n"]
            out.append(meta)
        return out

    def rows(self, table: str, search: str = "", limit: int = 500,
             offset: int = 0, order: str = "") -> dict:
        meta = self.table(table)
        name = meta["name"]
        cols = self.columns_of(name)
        order_by = ""
        if order:
            order_by = ' ORDER BY "%s"' % self.column(name, order)["name"]
        elif meta["primary_key"]:
            order_by = " ORDER BY " + ", ".join(
                '"%s"' % check_identifier(c) for c in meta["primary_key"])
        where, args = "", []
        if search:
            like = "%" + search + "%"
            where = " WHERE " + " OR ".join(
                ['"%s"::text ILIKE %%s' % check_identifier(c) for c in cols])
            args = [like] * len(cols)
        _, total, _ = self.query(
            f'SELECT count(*) AS n FROM "{name}"{where}', args or None)
        _, data, _ = self.query(
            f'SELECT * FROM "{name}"{where}{order_by} LIMIT %s OFFSET %s',
            args + [limit, offset])
        return {"table": name, "label": meta["label"], "columns": cols,
                "column_labels": {c["name"]: c["label"] for c in meta["columns"]},
                "rows": data, "total": total[0]["n"],
                "primary_key": meta["primary_key"]}

    def csv_text(self, table: str, search: str = "", order: str = "",
                 limit: int = 20000) -> tuple[str, str]:
        """Tabelle als CSV-Text (Semikolon-getrennt, UTF-8-BOM fuer Excel).

        Rueckgabe: (tabellenname, text)"""
        daten = self.rows(table, search=search, limit=limit, order=order)
        puffer = io.StringIO(newline="")
        puffer.write("\ufeff")
        schreiber = csv.writer(puffer, delimiter=";", lineterminator="\r\n")
        schreiber.writerow([self.column(table, c)["label"] for c in daten["columns"]])
        for zeile in daten["rows"]:
            schreiber.writerow(["" if zeile.get(c) is None else str(zeile[c])
                                for c in daten["columns"]])
        return daten["table"], puffer.getvalue()

    def _col_meta(self, table: str, column: str) -> dict:
        return self.column(table, column)

    def prepare_values(self, table: str, values: dict, partial: bool = False) -> tuple:
        """Leere Zeichenketten zu NULL, unbekannte Spalten zurueckweisen."""
        known = {c["name"]: c for c in self.table(table)["columns"]}
        clean, auto = {}, []
        for key, raw in self.canon(table, values).items():
            col = known[key]
            if col["identity"] in ("a", "d") or (col["default"] or "").startswith(
                    ("nextval", "GENERATED")):
                if raw in (None, "", 0):
                    auto.append(key)
                    continue
            clean[key] = None if (raw == "" or raw is None) else raw
        if not partial and not clean:
            raise DbError("Keine Werte angegeben")
        return clean, auto

    def insert(self, table: str, values: dict) -> dict:
        meta = self.table(table)
        clean, _ = self.prepare_values(table, values)
        cols = list(clean)
        for c in meta["columns"]:
            if not c["nullable"] and c["name"] not in clean and not c["default"]:
                raise DbError(f"Pflichtfeld fehlt: {c['label']}")
        sql = 'INSERT INTO "{}" ({}) VALUES ({}) RETURNING *'.format(
            meta["name"],
            ", ".join('"%s"' % check_identifier(c) for c in cols),
            ", ".join(["%s"] * len(cols)))
        _, rows, _ = self.query(sql, [clean[c] for c in cols])
        return rows[0]

    def update(self, table: str, pk: dict, values: dict) -> dict:
        meta = self.table(table)
        pk_cols = meta["primary_key"]
        if not pk_cols:
            raise DbError("Tabelle hat keinen Primary Key")
        keys = self.canon(table, pk)
        missing = [c for c in pk_cols if keys.get(c) in (None, "")]
        if missing:
            raise DbError("Schluesselwerte fehlen: "
                          + ", ".join(self.column(table, c)["label"] for c in missing))
        clean, _ = self.prepare_values(table, values, partial=True)
        if not clean:
            raise DbError("Keine Aenderung angegeben")
        set_list = ", ".join('"%s" = %%s' % check_identifier(c) for c in clean)
        where = " AND ".join('"%s" = %%s' % check_identifier(c) for c in pk_cols)
        sql = 'UPDATE "{}" SET {} WHERE {} RETURNING *'.format(
            meta["name"], set_list, where)
        _, rows, _ = self.query(sql, [clean[c] for c in clean]
                                + [keys[c] for c in pk_cols])
        if not rows:
            raise DbError("Zeile nicht gefunden", code="P0002")
        return rows[0]

    def delete(self, table: str, pk: dict) -> int:
        meta = self.table(table)
        pk_cols = meta["primary_key"]
        if not pk_cols:
            raise DbError("Tabelle hat keinen Primary Key")
        keys = self.canon(table, pk)
        where = " AND ".join('"%s" = %%s' % check_identifier(c) for c in pk_cols)
        _, _, n = self.query(f'DELETE FROM "{meta["name"]}" WHERE {where}',
                             [keys[c] for c in pk_cols])
        if n == 0:
            raise DbError("Zeile nicht gefunden", code="P0002")
        return n

    # ------------------------------------------------------------------
    # Fremdschluessel-Hilfe
    # ------------------------------------------------------------------
    def fks_of(self, table: str, column: str) -> list[dict]:
        name = self.column(table, column)["name"]
        return [f for f in self.table(table)["foreign_keys"] if name in f["columns"]]

    def candidates(self, table: str, column: str, limit: int = 500) -> list[dict]:
        """Zeilen der referenzierten Tabelle fuer ein Auswahlfeld."""
        fks = self.fks_of(table, column)
        if not fks:
            raise DbError(f"{table}.{column} ist kein Fremdschluessel")
        out = []
        for fk in fks:
            ref = fk["ref_table"]
            ref_pk = self.table(ref)["primary_key"]
            label_cols = [c["name"] for c in self.table(ref)["columns"]
                          if c["type"].startswith(
                              ("character varying", "text", "character"))
                          and c["name"] not in ref_pk][:2]
            show = list(dict.fromkeys(ref_pk + label_cols
                                      + self.columns_of(ref)))[:8]
            select = ", ".join('"%s"::text AS "%s"' % (c, c) for c in show)
            _, rows, _ = self.query(
                f'SELECT {select} FROM "{ref}" ORDER BY '
                + ", ".join('"%s"' % check_identifier(c) for c in ref_pk or show[:1])
                + " LIMIT %s", (limit,))
            out.append({"constraint": fk["name"], "ref_table": ref,
                        "ref_label": fk.get("ref_label", ref),
                        "ref_columns": fk["ref_columns"], "rows": rows})
        return out

    def children(self, table: str, pk: dict) -> list[dict]:
        """Kindzeilen, die auf diese Zeile zeigen (Loeschen pruefen)."""
        meta = self.table(table)
        keys = self.canon(table, pk)
        out = []
        for other_name, other in self.schema().items():
            for fk in other["foreign_keys"]:
                if fk["ref_table"] != meta["name"]:
                    continue
                pairs = list(zip(fk["columns"], fk["ref_columns"]))
                if not all(r in keys and keys[r] not in (None, "") for _, r in pairs):
                    continue
                where = " AND ".join('"%s" = %%s' % check_identifier(c)
                                     for c, _ in pairs)
                select_cols = self.columns_of(other_name)
                shown = select_cols[:8]
                select = ", ".join('"%s"::text AS "%s"' % (c, c) for c in shown)
                _, rows, _ = self.query(
                    f'SELECT {select} FROM "{other_name}" WHERE {where} LIMIT 50',
                    [keys[r] for _, r in pairs])
                if rows:
                    out.append({"table": other_name,
                                "label": other.get("label", other_name),
                                "constraint": fk["name"],
                                "on_delete": fk["on_delete"], "count": len(rows),
                                "columns": shown, "rows": rows})
        return out

    def meta_line(self, table: str) -> str:
        meta = self.table(table)
        bits = ["PK: " + ", ".join(self.column(table, c)["label"]
                                   for c in meta["primary_key"])
                if meta["primary_key"] else "ohne Primary Key"]
        for entry in meta["unique"]:
            bits.append("UNIQUE: " + ", ".join(
                self.column(table, c)["label"] for c in entry["columns"]))
        if meta["foreign_keys"]:
            bits.append("FK: " + "; ".join(
                f"{','.join(self.column(table, c)['label'] for c in f['columns'])}"
                f" -> {f.get('ref_label', f['ref_table'])}"
                f"({','.join(f['ref_columns'])})" for f in meta["foreign_keys"]))
        if meta["checks"]:
            bits.append("CHECK: " + "; ".join(
                c.get("text") or c["definition"] for c in meta["checks"]))
        return "  |  ".join(bits)


store = Store()
