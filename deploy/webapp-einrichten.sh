#!/usr/bin/env bash
# Weboberflaeche fuer die Kantine-Datenbank auf Ubuntu als Diener einrichten.
#
#   sudo ./webapp-einrichten.sh [Optionen]
#
# Was passiert:
#   * Pruefen, dass python3 und python3-venv da sind
#   * Virtuelle Umgebung im Projektordner anlegen (./.venv)
#   * webapp/requirements.txt hineinstallieren
#   * Zugangsdatei /etc/kantine-webapp.env schreiben (nur root lesbar)
#   * Diener /etc/systemd/system/kantine-webapp.service anlegen
#   * Auf Wunsch sofort starten (--starten)
#
# Optionen:
#   --port 8099                 Port, auf dem die Oberflaeche hoert
#   --host 0.0.0.0              Adresse, an die sich die Oberflaeche haengt
#                               (Standard 127.0.0.1: nur dieser Rechner;
#                                0.0.0.0: alle Rechner im Netz)
#   --benutzer kantine-webapp   Linux-Benutzer, der laeuft (wird angelegt)
#   --verzeichnis PFAD          Projektordner (Standard: Ordner ueber deploy/)
#   --db-host / --db-port / --db-name / --db-role   Angaben zur Datenbank
#                               (--db-host ist Pflicht, wenn PostgreSQL nicht
#                                auf demselben Rechner laeuft; Standard 127.0.0.1)
#   --passwort                  Passwort des Datenbankbenutzers; ohne diese
#                               Option wird es nachgefragt
#   --starten                   systemd: sofort starten und beim Booten aktivieren
#   --ohne-systemd              nur Umgebung anlegen, keinen Diener schreiben
#
# Nach dem Laufen:  systemctl status kantine-webapp   /   journalctl -u kantine-webapp

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VERZEICHNIS="$(cd "$HERE/.." && pwd)"
DIENER="kantine-webapp"
UMGEBUNG="$VERZEICHNIS/.venv"

PORT="8099"
BINDHOST="127.0.0.1"
BENUTZER="kantine-webapp"
DB_HOST="${PGHOST:-127.0.0.1}"
DB_PORT="5432"
DB_NAME="kantine"
DB_ROLE="kantine"
PASSWORT="${KANTINE_PASSWORT:-}"
STARTEN=0
MIT_SYSTEMD=1

function usage() { sed -n '2,30p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --port) PORT="$2"; shift 2 ;;
    --host) BINDHOST="$2"; shift 2 ;;
    --benutzer) BENUTZER="$2"; shift 2 ;;
    --verzeichnis) VERZEICHNIS="$2"; shift 2 ;;
    --db-host) DB_HOST="$2"; shift 2 ;;
    --db-port) DB_PORT="$2"; shift 2 ;;
    --db-name) DB_NAME="$2"; shift 2 ;;
    --db-role) DB_ROLE="$2"; shift 2 ;;
    --passwort) PASSWORT="$2"; shift 2 ;;
    --starten) STARTEN=1; shift ;;
    --ohne-systemd) MIT_SYSTEMD=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unbekannte Option: $1" >&2; usage; exit 2 ;;
  esac
done

if [[ ! -f "$VERZEICHNIS/webapp/app.py" ]]; then
  echo "In $VERZEICHNIS liegt keine webapp/app.py. Projektordner mit --verzeichnis angeben." >&2
  exit 1
fi
for befehl in python3; do
  if ! command -v "$befehl" >/dev/null; then
    echo "$befehl fehlt. Nachinstallieren: sudo apt install python3 python3-venv python3-pip" >&2
    exit 1
  fi
done
if ! python3 -m venv --help >/dev/null 2>&1; then
  echo "python3-venv fehlt: sudo apt install python3-venv" >&2
  exit 1
fi
if [[ ! -e /etc/passwd ]]; then
  MIT_SYSTEMD=0
fi
if (( MIT_SYSTEMD )) && [[ ! -d /run/systemd/system ]]; then
  echo "Kein systemd erkannt - es wird nur die Umgebung angelegt." >&2
  MIT_SYSTEMD=0
fi
if (( MIT_SYSTEMD )) && [[ $EUID -ne 0 ]]; then
  echo "Diener anlegen braucht root: sudo $0 ..." >&2
  exit 1
fi

if [[ -z "$PASSWORT" ]]; then
  read -r -s -p "Passwort fuer den Datenbankbenutzer '$DB_ROLE': " PASSWORT; echo
fi

# ------------------------------------------------------------ Umgebung
echo "Virtuelle Umgebung in $UMGEBUNG"
python3 -m venv "$UMGEBUNG"
"$UMGEBUNG/bin/pip" install --quiet --upgrade pip
"$UMGEBUNG/bin/pip" install --quiet -r "$VERZEICHNIS/webapp/requirements.txt"
"$UMGEBUNG/bin/python" -c "import psycopg2, fastapi, uvicorn" \
  || { echo "Abhaengigkeiten scheinen nicht zu passen."; exit 1; }
echo "Abhaengigkeiten sind installiert."

# ------------------------------------------------------------ Kurztest
echo "Kurzer Testlauf (2 Sekunden) ..."
PGHOST="$DB_HOST" PGPORT="$DB_PORT" PGDATABASE="$DB_NAME" \
  PGUSER="$DB_ROLE" PGPASSWORD="$PASSWORT" PGSCHEMA=public \
  "$UMGEBUNG/bin/python" - "$PORT" <<'PY'
import os, sys, threading, time, urllib.request
import uvicorn
sys.path.insert(0, os.path.join(os.getcwd(), "webapp"))
from app import app

server = uvicorn.Server(uvicorn.Config(app, host="127.0.0.1", port=8098, log_level="warning"))
threading.Thread(target=server.run, daemon=True).start()
time.sleep(1.5)
try:
    with urllib.request.urlopen("http://127.0.0.1:8098/api/health", timeout=5) as antwort:
        print("   ", antwort.read().decode())
finally:
    server.should_exit = True
    time.sleep(0.5)
PY

# ------------------------------------------------------------ Zugangsdatei
if (( MIT_SYSTEMD )); then
  UMWELTDATEI="/etc/$DIENER.env"
  echo "Schreibe $UMWELTDATEI"
  umask 077
  cat > "$UMWELTDATEI" <<ENV
PGHOST=$DB_HOST
PGPORT=$DB_PORT
PGDATABASE=$DB_NAME
PGUSER=$DB_ROLE
PGPASSWORD=$PASSWORT
PGSCHEMA=public
KANTINE_PORT=$PORT
KANTINE_BIND=$BINDHOST
ENV
  chmod 600 "$UMWELTDATEI"

  # ---------------------------------------------------------- Linux-Benutzer
  if ! id "$BENUTZER" >/dev/null 2>&1; then
    useradd --system --home "$VERZEICHNIS" --shell /usr/sbin/nologin "$BENUTZER"
    echo "Linux-Benutzer '$BENUTZER' angelegt."
  fi
  chown -R "$BENUTZER" "$VERZEICHNIS" 2>/dev/null || true

  # ---------------------------------------------------------- Diener
  unit="/etc/systemd/system/$DIENER.service"
  echo "Schreibe $unit"
  cat > "$unit" <<UNIT
[Unit]
Description=Kantine-Datenbankpflege
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=$BENUTZER
WorkingDirectory=$VERZEICHNIS/webapp
EnvironmentFile=$UMWELTDATEI
ExecStart=$UMGEBUNG/bin/uvicorn app:app --host \${KANTINE_BIND} --port \${KANTINE_PORT}
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
UNIT

  systemctl daemon-reload
  if (( STARTEN )); then
    systemctl enable --now "$DIENER"
    echo "Diener laeuft: systemctl status $DIENER"
  else
    echo "Diener ist angelegt. Starten: sudo systemctl start $DIENER"
  fi
fi

echo
echo "Oberflaeche: http://$BINDHOST:$PORT/   (Bei 0.0.0.0 vom eigenen Rechner:"
echo "http://$(hostname -f 2>/dev/null || hostname):$PORT/)"
if (( MIT_SYSTEMD )); then
  echo "Protokoll:   journalctl -u $DIENER -f"
fi
