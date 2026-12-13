#!/usr/bin/env bash
# Sicherung und Rucksicherung der Kantine-Datenbank.
#
#   ./db-sicherung.sh                    Datenbank als Datei sichern
#   ./db-sicherung.sh --zurueck DATEI    Sicherung zurueckspielen
#
# Optionen:
#   --host PFAD/NAME   Standard: lokaler Server (/var/run/postgresql)
#   --port 5432
#   --dbname kantine   Datenbankname
#   --role postgres    Verbindungsbenutzer (braucht Rechte fuer pg_dump/pg_restore)
#   --ausgabe VERZEICHNIS   wohin geschrieben wird (Standard: ./sicherung)
#   --sql                zusaetzlich eine lesbare .sql-Datei erzeugen
#   --behalten 30      wie viele Sicherungen aufbewahrt werden (aeltere weg)
#   --zurueck DATEI    DATEI (dump-Datei aus pg_dump -Fc) zurueckspielen
#   --leer             vor dem Zurueckspielen alle Tabellen entleeren
#
# pg_dump und pg_restore muessen installiert sein (sudo apt install postgresql-client).

set -euo pipefail

HOST="${PGHOST:-/var/run/postgresql}"
PORT="${PGPORT:-5432}"
DBNAME="kantine"
ROLE="${PGUSER:-postgres}"
AUSGABE=""
SQL_ZUSAETZLICH=0
BEHALTEN=30
ZURUECK=""
LEER=0

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

function usage() { sed -n '2,21p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --host) HOST="$2"; shift 2 ;;
    --port) PORT="$2"; shift 2 ;;
    --dbname) DBNAME="$2"; shift 2 ;;
    --role) ROLE="$2"; shift 2 ;;
    --ausgabe) AUSGABE="$2"; shift 2 ;;
    --sql) SQL_ZUSAETZLICH=1; shift ;;
    --behalten) BEHALTEN="$2"; shift 2 ;;
    --zurueck) ZURUECK="$2"; shift 2 ;;
    --leer) LEER=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unbekannte Option: $1" >&2; usage; exit 2 ;;
  esac
done

for befehl in pg_dump pg_restore psql; do
  if ! command -v "$befehl" >/dev/null; then
    echo "$befehl fehlt. Nachinstallieren: sudo apt install postgresql-client" >&2
    exit 1
  fi
done

if [[ -z "$AUSGABE" ]]; then
  AUSGABE="$HERE/sicherung"
fi
mkdir -p "$AUSGABE"

VERBINDUNG=(-h "$HOST" -p "$PORT" -U "$ROLE" -d "$DBNAME")

# ------------------------------------------------------------ Zurueckspielen
if [[ -n "$ZURUECK" ]]; then
  if [[ ! -f "$ZURUECK" ]]; then
    echo "Sicherungsdatei nicht gefunden: $ZURUECK" >&2
    exit 1
  fi
  echo "Achtung: '$DBNAME' wird mit dem Inhalt aus $ZURUECK gefuellt."
  read -r -p "Weiter? [j/N] " antwort
  if [[ ! "$antwort" =~ ^[jJyY] ]]; then
    echo "Abgebrochen."
    exit 0
  fi
  if (( LEER )); then
    psql -X -q -v ON_ERROR_STOP=1 "${VERBINDUNG[@]}" \
      -c "DO \$\$ DECLARE r record; BEGIN
            FOR r IN SELECT tablename FROM pg_tables WHERE schemaname = 'public'
            LOOP EXECUTE format('TRUNCATE TABLE %I CASCADE', r.tablename); END LOOP;
          END \$\$;"
    echo "Tabellen entleert."
  fi
  pg_restore -v --no-owner --no-privileges "${VERBINDUNG[@]}" "$ZURUECK"
  echo "Fertig: $DBNAME entspricht wieder $ZURUECK"
  exit 0
fi

# ------------------------------------------------------------ Sichern
DATUM="$(date +%Y-%m-%d_%H-%M-%S)"
SPIELDATEI="$AUSGABE/${DBNAME}_${DATUM}.dump"
echo "Sichere '$DBNAME' nach $SPIELDATEI"
pg_dump -Fc --no-owner --no-privileges -v "${VERBINDUNG[@]}" -f "$SPIELDATEI"
chmod 600 "$SPIELDATEI"

if (( SQL_ZUSAETZLICH )); then
  LESBAR="$AUSGABE/${DBNAME}_${DATUM}.sql"
  echo "Zusaetzlich lesbar: $LESBAR"
  pg_dump --no-owner --no-privileges "${VERBINDUNG[@]}" -f "$LESBAR"
  chmod 600 "$LESBAR"
fi

echo
echo "Aufraeumen (nur die neuesten $BEHALTEN Sicherungen bleiben):"
mapfile -t alle < <(ls -1t "$AUSGABE"/*.dump 2>/dev/null || true)
if (( ${#alle[@]} > BEHALTEN )); then
  for alt in "${alle[@]:BEHALTEN}"; do
    echo "  loescht $alt"
    rm -f "$alt"
  done
else
  echo "  nichts zu loeschen (${#alle[@]} Sicherungen da)"
fi

echo
echo "Groeste Sicherungen in $AUSGABE:"
ls -lh "$AUSGABE"/*.dump 2>/dev/null | awk '{printf "  %8s  %s\n", $5, $9}' | tail -n 5
echo
echo "Zurueckspielen mit:"
echo "  $0 --zurueck $SPIELDATEI --leer"
