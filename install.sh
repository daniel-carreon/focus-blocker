#!/bin/bash
# install.sh - Instala focus-blocker como LaunchDaemon (root).
# Correr UNA SOLA VEZ con sudo. Despues queda corriendo permanente.
#
#   sudo bash /Users/danielcarreon/Developer/business-os/claudeclaw/scripts/focus-blocker/install.sh

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
   echo "ERROR: correr con sudo."
   echo "  sudo bash $0"
   exit 1
fi

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PLIST_DST="/Library/LaunchDaemons/com.danielcarreon.focus-blocker.plist"
TICK="$SCRIPT_DIR/tick.sh"
DOMAINS="$SCRIPT_DIR/blocked-domains.txt"

[[ -f "$TICK" ]] || { echo "Falta tick.sh: $TICK"; exit 1; }
[[ -f "$DOMAINS" ]] || { echo "Falta blocked-domains.txt: $DOMAINS"; exit 1; }

chmod +x "$TICK"
chmod 644 "$DOMAINS"

# Si ya esta cargado, descargarlo primero (idempotencia)
launchctl bootout system "$PLIST_DST" 2>/dev/null || true

# Generar plist con la ruta correcta detectada en runtime (portable entre Macs)
cat > "$PLIST_DST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.danielcarreon.focus-blocker</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>$TICK</string>
    </array>
    <key>StartInterval</key>
    <integer>60</integer>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <false/>
    <key>StandardOutPath</key>
    <string>/var/log/focus-blocker.log</string>
    <key>StandardErrorPath</key>
    <string>/var/log/focus-blocker.error.log</string>
</dict>
</plist>
EOF
chown root:wheel "$PLIST_DST"
chmod 644 "$PLIST_DST"

launchctl bootstrap system "$PLIST_DST"
launchctl kickstart -k system/com.danielcarreon.focus-blocker

echo ""
echo "Instalado. focus-blocker corriendo cada 60s como root."
echo ""
echo "  Status:  bash $SCRIPT_DIR/status.sh"
echo "  Logs:    tail -f /var/log/focus-blocker.log"
echo ""
echo "Horario:"
echo "  Bloqueado: 5-9 AM, 1-5 PM, 6-8 PM"
echo "  Libre:     9 AM-1 PM, 5-6 PM, 8 PM-5 AM"
echo ""
