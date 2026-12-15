"""FastAPI-Backend fuer die Kantine-Bearbeitungsoberflaeche.

Start (Ubuntu, auf dem Server oder einem Arbeitsplatzrechner):

    pip install -r requirements.txt
    PGHOST=<db-host> PGDATABASE=kantine PGUSER=kantine PGPASSWORD=geheim \
        uvicorn app:app --host 0.0.0.0 --port 8099

Dann im Browser: http://<rechner>:8099/
"""

from __future__ import annotations

import pathlib

from fastapi import FastAPI, Query, Request
from fastapi.responses import FileResponse, JSONResponse, Response
from fastapi.staticfiles import StaticFiles

from betrieb import (
    kassenbild, kochen_setzen, kuechenbild, personalbild, rechnungsbild,
    speisekarte, tag_einplanen, tagesbild, uebersicht, verkauf_buchen,
    wochenbild,
)
from store import DbError, conn_params, schema_name, store

BASE = pathlib.Path(__file__).resolve().parent
STATIC = BASE / "static"

app = FastAPI(title="Kantine-Editor", version="1.0")


# ----------------------------------------------------------------------
# Hilfsfunktionen
# ----------------------------------------------------------------------
def err(exc: DbError, status: int = 400) -> JSONResponse:
    print(f"DB-Fehler [{exc.code}] {exc.message}"
          + (f" / {exc.constraint}" if exc.constraint else "")
          + (f" / {exc.detail}" if exc.detail else ""), flush=True)
    return JSONResponse({"ok": False, "error": exc.as_dict()}, status_code=status)


@app.exception_handler(Exception)
async def unerwarteter_fehler(request: Request, exc: Exception):
    """Auch ein unerwarteter Fehler kommt als JSON an, damit die Oberflaeche
    nicht mit einer leeren Seite dasteht."""
    print(f"Unerwarteter Fehler auf {request.url.path}: {exc!r}", flush=True)
    return JSONResponse({"ok": False, "error": {
        "code": "", "message": f"Interner Fehler: {exc}",
        "constraint": "", "detail": "",
        "hint": "Bitte Server-Protokoll ansehen und neu versuchen."}},
        status_code=500)


def payload(request_data: dict) -> dict:
    return request_data or {}


# ----------------------------------------------------------------------
# Metadaten
# ----------------------------------------------------------------------
@app.get("/api/health")
def health():
    try:
        _, rows, _ = store.query(
            "SELECT version() AS v, current_database() AS db, "
            "current_schema() AS sch, inet_server_addr() AS srv")
        info = rows[0]
        _, cnt, _ = store.query("SELECT count(*) AS n FROM pg_class c "
                                "JOIN pg_namespace n ON n.oid = c.relnamespace "
                                "WHERE n.nspname = current_schema() AND c.relkind='r'")
        return {"ok": True, "version": info["v"], "database": info["db"],
                "schema": info["sch"], "server": str(info["srv"]),
                "tables": cnt[0]["n"], "connect": conn_params()["host"]}
    except DbError as exc:
        return err(exc, status=500)


@app.get("/api/tables")
def tables(refresh: bool = False):
    try:
        return {"ok": True, "schema": schema_name(), "tables": store.list_tables()}
    except DbError as exc:
        return err(exc, status=500)


@app.get("/api/table/{table}")
def table_detail(table: str):
    try:
        meta = dict(store.table(table))
        meta["line"] = store.meta_line(meta["name"])
        _, cnt, _ = store.query(f'SELECT count(*) AS n FROM "{meta["name"]}"')
        meta["row_count"] = cnt[0]["n"]
        return {"ok": True, "table": meta}
    except DbError as exc:
        return err(exc, status=500 if "existiert nicht im Schema" in exc.message else 400)


@app.get("/api/rows")
def rows(table: str, search: str = "", limit: int = Query(500, le=5000),
         offset: int = 0, order: str = ""):
    try:
        data = store.rows(table, search=search, limit=limit, offset=offset,
                          order=order)
        data["ok"] = True
        data["meta_line"] = store.meta_line(table)
        return data
    except DbError as exc:
        return err(exc)


@app.get("/api/candidates")
def candidates(table: str, column: str, limit: int = Query(500, le=2000)):
    try:
        return {"ok": True, "candidates": store.candidates(table, column, limit)}
    except DbError as exc:
        return err(exc)


@app.get("/api/csv")
def csv_export(table: str, search: str = "", order: str = "",
               limit: int = Query(2000, le=20000)):
    """Aktuelle Tabelle (mit Suche und Sortierung) als CSV-Datei herunterladen."""
    try:
        name, text = store.csv_text(table, search=search, order=order, limit=limit)
        return Response(
            content=text, media_type="text/csv; charset=utf-8",
            headers={"Content-Disposition": f'attachment; filename="{name}.csv"'})
    except DbError as exc:
        return err(exc)


# ----------------------------------------------------------------------
# Schreiben
# ----------------------------------------------------------------------
@app.post("/api/insert")
async def insert(request: Request):
    body = payload(await request.json())
    try:
        row = store.insert(body.get("table", ""), body.get("values", {}))
        return {"ok": True, "row": {k: str(v) for k, v in row.items()}}
    except DbError as exc:
        return err(exc)


@app.post("/api/update")
async def update(request: Request):
    body = payload(await request.json())
    try:
        row = store.update(body.get("table", ""), body.get("pk", {}),
                           body.get("values", {}))
        return {"ok": True, "row": {k: str(v) for k, v in row.items()}}
    except DbError as exc:
        return err(exc)


@app.post("/api/delete")
async def delete(request: Request):
    body = payload(await request.json())
    try:
        n = store.delete(body.get("table", ""), body.get("pk", {}))
        return {"ok": True, "deleted": n}
    except DbError as exc:
        return err(exc)


@app.post("/api/children")
async def children_for(request: Request):
    body = payload(await request.json())
    try:
        return {"ok": True,
                "children": store.children(body.get("table", ""), body.get("pk", {}))}
    except DbError as exc:
        return err(exc)


@app.post("/api/sql")
async def sql_console(request: Request):
    body = payload(await request.json())
    statement = (body.get("statement") or "").strip()
    if not statement:
        return err(DbError("Leere Abfrage"))
    try:
        cols, rows, count = store.query(statement)
        begrenzt = len(rows) > 1000
        return {"ok": True, "columns": cols,
                "rows": [{k: str(v) for k, v in r.items()}
                         for r in rows[:1000]],
                "rowcount": count, "count": min(len(rows), 1000),
                "truncated": begrenzt}
    except DbError as exc:
        return err(exc)


@app.post("/api/reconnect")
async def reconnect():
    store.reset_connection()
    try:
        store.schema(refresh=True)
        return {"ok": True, "tables": len(store.schema())}
    except DbError as exc:
        return err(exc, status=500)


# ----------------------------------------------------------------------
# Statische Oberflaeche
# ----------------------------------------------------------------------
def _betrieb(fn, *args, **kwargs):
    try:
        data = fn(*args, **kwargs)
        data["ok"] = True
        return data
    except DbError as exc:
        status = 500 if exc.message.startswith("Verbindung") else 400
        return err(exc, status=status)


@app.get("/api/betrieb/uebersicht")
def api_uebersicht():
    return _betrieb(uebersicht)


@app.get("/api/betrieb/heute")
def api_heute(filiale: int, datum: str):
    return _betrieb(tagesbild, filiale, datum)


@app.get("/api/betrieb/woche")
def api_woche(filiale: int, datum: str):
    return _betrieb(wochenbild, filiale, datum)


@app.get("/api/betrieb/karte")
def api_karte():
    return _betrieb(speisekarte)


@app.get("/api/betrieb/kasse")
def api_kasse(filiale: int, datum: str):
    return _betrieb(kassenbild, filiale, datum)


@app.get("/api/betrieb/rechnung")
def api_rechnung(nr: int):
    return _betrieb(rechnungsbild, nr)


@app.get("/api/betrieb/personal")
def api_personal(filiale: int, datum: str):
    return _betrieb(personalbild, filiale, datum)


@app.get("/api/betrieb/kueche")
def api_kueche(filiale: int, datum: str):
    return _betrieb(kuechenbild, filiale, datum)


@app.post("/api/betrieb/tag")
async def api_tag(request: Request):
    return _betrieb(tag_einplanen, payload(await request.json()))


@app.post("/api/betrieb/verkauf")
async def api_verkauf(request: Request):
    return _betrieb(verkauf_buchen, payload(await request.json()))


@app.post("/api/betrieb/kochen")
async def api_kochen(request: Request):
    return _betrieb(kochen_setzen, payload(await request.json()))


@app.get("/")
def index():
    return FileResponse(STATIC / "index.html")


@app.get("/betrieb")
def betrieb_seite():
    return FileResponse(STATIC / "betrieb.html")


app.mount("/static", StaticFiles(directory=str(STATIC)), name="static")
