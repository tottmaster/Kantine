#!/usr/bin/env bash
# Kantine-Datenbank auf einem Ubuntu-PostgreSQL-Server einrichten.
#
#   ./db-einrichten.sh [Optionen]
#
# Ohne Optionen passiert Folgendes:
#   * Verbindung als Verwaltungsbenutzer (Standard: postgres, lokaler Server)
#   * Rolle "kantine" anlegen (Nachfrage nach dem Passwort)
#   * Datenbank "kantine" anlegen, falls es sie noch nicht gibt
#   * Rechte setzen, dann Sql/Kantine_Create_Tables_ohneCheck.sql und
#     Sql/Kantine_Alter_Table.sql einspielen
#
# Wichtige Optionen:
#   --mit-testdaten     Sql/Kantine_Testdaten.sql mit einspielen (leert alle Tabellen!)
#   --nur-testdaten     nur die Testdaten neu einspielen, Tabellen bleiben unveraendert
#   --neu               Datenbank vorher komplett wegwerfen und leer anlegen
#   --pruefen           nichts aendern, nur den Stand ausgeben
#   --ohne-nachfrage    gefaehrliche Schritte nicht bestaetigen lassen
#   --host PFAD         Standard /var/run/postgresql (lokaler Server)
#   --port 5432  --dbname kantine  --role kantine  --verwaltungs-roll postgres
#   --passwort WERT     Passwort der Rolle (sonst wird nachgefragt)
#   --locale de_DE.UTF-8   Landeseinstellung fuer die neue Datenbank
#
# Die SQL-Dateien liegen eine Ebene hoeher im Ordner Sql/.
# Braucht psql (sudo apt install postgresql-client).

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SQLDIR="$(cd "$HERE/../Sql" && pwd)"

HOST="${PGHOST:-/var/run/postgresql}"
PORT="${PGPORT:-5432}"
DBNAME="kantine"
ROLE="kantine"
ADMIN_ROLE="${PGADMINROLE:-postgres}"
ADMIN_DB="postgres"
LOCALE=""
MIT_TESTDATEN=0
NUR_TESTDATEN=0
NEU=0
PRUEFEN=0
OHNE_NACHFRAGE=0
PASSWORT="${KANTINE_PASSWORT:-}"

function usage() { sed -n '2,26p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --host) HOST="$2"; shift 2 ;;
    --port) PORT="$2"; shift 2 ;;
    --dbname) DBNAME="$2"; shift 2 ;;
    --role) ROLE="$2"; shift 2 ;;
    --verwaltungs-roll) ADMIN_ROLE="$2"; shift 2 ;;
    --verwaltungs-db) ADMIN_DB="$2"; shift 2 ;;
    --passwort) PASSWORT="$2"; shift 2 ;;
    --locale) LOCALE="$2"; shift 2 ;;
    --mit-testdaten) MIT_TESTDATEN=1; shift ;;
    --nur-testdaten) NUR_TESTDATEN=1; MIT_TESTDATEN=1; shift ;;
    --neu) NEU=1; shift ;;
    --pruefen) PRUEFEN=1; shift ;;
    --ohne-nachfrage) OHNE_NACHFRAGE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unbekannte Option: $1" >&2; usage; exit 2 ;;
  esac
done

if ! command -v psql >/dev/null; then
  echo "psql fehlt. Nachinstallieren: sudo apt install postgresql-client" >&2
  exit 1
fi

for datei in Kantine_Create_Tables_ohneCheck.sql Kantine_Alter_Table.sql Kantine_Testdaten.sql; do
  if [[ ! -f "$SQLDIR/$datei" ]]; then
    echo "SQL-Datei fehlt: $SQLDIR/$datei" >&2
    exit 1
  fi
done

function psql_admin() {
  psql -X -q -v ON_ERROR_STOP=1 -h "$HOST" -p "$PORT" -U "$ADMIN_ROLE" -d "$ADMIN_DB" "$@"
}

function psql_datei() {
  psql -X -q -v ON_ERROR_STOP=1 -h "$HOST" -p "$PORT" -U "$ADMIN_ROLE" -d "$DBNAME" -f "$1"
}

function frage() {
  if (( OHNE_NACHFRAGE )); then return 0; fi
  local antwort
  read -r -p "$1 [j/N] " antwort
  if [[ "$antwort" =~ ^[jJyY] ]]; then return 0; fi
  echo "Abgebrochen."
  exit 0
}

# ------------------------------------------------------------------ Stand
function zeige_stand() {
  echo
  echo "----------------------- Stand in '$DBNAME' ---------------------------"
  local abfrage
  abfrage=$(psql_admin -Atc "SELECT string_agg(
              format('SELECT %L::text AS tabelle, count(*)::bigint AS zeilen FROM %I',
                     c.relname, c.relname),
              ' UNION ALL ' ORDER BY c.relname) || ' ORDER BY 1'
            FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
            WHERE n.nspname = 'public' AND c.relkind = 'r'")
  if [[ -n "$abfrage" ]]; then
    psql_admin -AtF $'\t' -c "$abfrage" \
      | awk -F '\t' '{printf "  %-26s %6d\n", $1, $2; gesamt += $2}
                     END {printf "  %-26s %6d\n", "GESAMT", gesamt}'
  else
    echo "  (keine Tabellen gefunden - Datenbank ist noch leer)"
  fi
  psql_admin -AtF $'\t' <<SQL
SELECT 'CHECK-Regeln', count(*) FROM pg_constraint k
  JOIN pg_namespace n ON n.oid = k.connamespace
 WHERE n.nspname = 'public' AND k.contype = 'c'
UNION ALL
SELECT 'Fremdschluessel', count(*) FROM pg_constraint k
  JOIN pg_namespace n ON n.oid = k.connamespace
 WHERE n.nspname = 'public' AND k.contype = 'f';
SQL
  echo "------------------------------------------------------------------------"
}

echo "Ziel: $HOST:$PORT  Datenbank: $DBNAME  Rolle: $ROLE  (Verwaltung: $ADMIN_ROLE)"

# ---------------------------------------------------------------- Pruefen
if (( PRUEFEN )); then
  zeige_stand
  exit 0
fi

# ---------------------------------------------------------------- Aufrumen
if (( NEU )); then
  frage "Datenbank '$DBNAME' wirklich wegwerfen? Alle Daten sind danach weg."
  psql_admin <<SQL
SELECT pg_terminate_backend(pid) FROM pg_stat_activity
 WHERE datname = '$DBNAME' AND pid <> pg_backend_pid();
DROP DATABASE IF EXISTS $DBNAME;
SQL
  echo "Datenbank '$DBNAME' entfernt."
fi

# ---------------------------------------------------------------- Rolle
if [[ -z "$PASSWORT" ]] && (( ! NUR_TESTDATEN )); then
  read -r -s -p "Passwort fuer die Rolle '$ROLE': " PASSWORT; echo
fi
if [[ -n "$PASSWORT" ]]; then
  psql_admin <<SQL
DO \$\$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '$ROLE') THEN
    CREATE ROLE $ROLE LOGIN PASSWORD '$PASSWORT';
  ELSE
    ALTER ROLE $ROLE LOGIN PASSWORD '$PASSWORT';
  END IF;
END
\$\$;
SQL
  echo "Rolle '$ROLE' eingerichtet."
else
  echo "Rolle '$ROLE' wurde nicht geaendert (--nur-testdaten ohne --passwort)."
fi

# ---------------------------------------------------------------- Datenbank
if (( NEU )); then
  vorhanden=0
else
  vorhanden=$(psql_admin -Atc "SELECT count(*) FROM pg_database WHERE datname = '$DBNAME'")
fi
if [[ "$vorhanden" == "0" ]]; then
  if [[ -n "$LOCALE" ]]; then
    psql_admin -c "CREATE DATABASE $DBNAME ENCODING 'UTF8' TEMPLATE template0 LC_COLLATE '$LOCALE' LC_CTYPE '$LOCALE'"
  else
    psql_admin -c "CREATE DATABASE $DBNAME ENCODING 'UTF8' TEMPLATE template0"
  fi
  echo "Datenbank '$DBNAME' angelegt."
else
  echo "Datenbank '$DBNAME' existiert bereits."
fi
if [[ -z "$LOCALE" ]] && (( ! NUR_TESTDATEN )); then
  echo "   Tipp: bei Bedarf mit --locale de_DE.UTF-8 anlegen (sortiert Umlaute richtig)."
fi

# ---------------------------------------------------------------- Rechte
psql_admin -c "GRANT ALL PRIVILEGES ON DATABASE $DBNAME TO $ROLE;" >/dev/null
psql_admin -c "ALTER SCHEMA public OWNER TO $ROLE;" >/dev/null 2>&1 || \
  psql_admin -c "GRANT ALL ON SCHEMA public TO $ROLE;" >/dev/null

function rechte_setzen() {
  psql -X -q -v ON_ERROR_STOP=1 -h "$HOST" -p "$PORT" -U "$ADMIN_ROLE" -d "$DBNAME" <<SQL
GRANT ALL ON ALL TABLES IN SCHEMA public TO $ROLE;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO $ROLE;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO $ROLE;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO $ROLE;
SQL
}

# ---------------------------------------------------------------- Tabellen
if (( ! NUR_TESTDATEN )); then
  echo "Tabellen: Kantine_Create_Tables_ohneCheck.sql"
  psql_datei "$SQLDIR/Kantine_Create_Tables_ohneCheck.sql"
  echo "Regeln:   Kantine_Alter_Table.sql"
  psql_datei "$SQLDIR/Kantine_Alter_Table.sql"
  # Der Fremdschluessel ANGESTELLTE -> ABTEILUNG steht schon in der Tabellen-Datei
  # und haengt mit ABTEILUNG -> ANGESTELLTE in einem Kreis. Die Testdaten setzen
  # ihn bei Bedarf kurz auf DEFERRABLE.
fi

# ---------------------------------------------------------------- Testdaten
if (( MIT_TESTDATEN )); then
  frage "Testdaten einspielen? Dabei werden ALLE Tabellen geleert."
  echo "Testdaten: Kantine_Testdaten.sql"
  psql -v ON_ERROR_STOP=1 -h "$HOST" -p "$PORT" -U "$ADMIN_ROLE" -d "$DBNAME" \
       -f "$SQLDIR/Kantine_Testdaten.sql"
fi

rechte_setzen
psql -X -q -v ON_ERROR_STOP=1 -h "$HOST" -p "$PORT" -U "$ADMIN_ROLE" -d "$DBNAME" -c "ANALYZE;"

zeige_stand
echo
echo "Fertig. Angaben fuer die Weboberflaeche:"
echo "  PGHOST=$HOST PGPORT=$PORT PGDATABASE=$DBNAME PGUSER=$ROLE PGSCHEMA=public"
echo "Der Diener findet sie in /etc/kantine-webapp.env (siehe webapp-einrichten.sh)."
