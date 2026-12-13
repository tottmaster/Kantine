"""FastAPI-Backend fuer die Kantine-Bearbeitungsoberflaeche.

Start (Ubuntu, auf dem Server oder einem Arbeitsplatzrechner):

    pip install -r requirements.txt
    PGHOST=192.168.5.88 PGDATABASE=kantine PGUSER=kantine PGPASSWORD=geheim \
        uvicorn app:app --host 0.0.0.0 --port 8080

Dann im Browser: http://<rechner>:8080/
"""

from __future__ import annotations

import pathlib

from fastapi import FastAPI, Query, Request
from fastapi.responses import FileResponse, JSONResponse, Response
from fastapi.staticfiles import StaticFiles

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
@app.get("/")
def index():
    return FileResponse(STATIC / "index.html")


app.mount("/static", StaticFiles(directory=str(STATIC)), name="static")
