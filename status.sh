#!/bin/bash
# status.sh - Ver estado actual del focus-blocker.

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
HOSTS="/etc/hosts"
MARKER_START="# focus-blocker BEGIN"

hour=$((10#$(date +%H)))
should_block=false
if   (( hour >= 5  && hour < 9  )); then should_block=true; window="5-9 AM"
elif (( hour >= 13 && hour < 17 )); then should_block=true; window="1-5 PM"
elif (( hour >= 18 && hour < 20 )); then should_block=true; window="6-8 PM"
else should_block=false; window="(libre)"
fi

is_blocked=false
grep -q "$MARKER_START" "$HOSTS" 2>/dev/null && is_blocked=true

is_immutable=false
ls -lO "$HOSTS" 2>/dev/null | grep -q schg && is_immutable=true

daemon_status=$(launchctl print system/com.danielcarreon.focus-blocker 2>/dev/null | grep -E "state =" | head -1 | xargs || echo "NOT LOADED")

echo "=== focus-blocker status ==="
echo "Hora actual:     $(date '+%H:%M %Z')"
echo "Ventana actual:  $window"
echo "Deberia bloquear: $should_block"
echo "Esta bloqueando:  $is_blocked"
echo "Hosts inmutable:  $is_immutable"
echo "Daemon:          $daemon_status"
echo ""
if $is_blocked; then
  echo "Dominios activos en /etc/hosts:"
  /usr/bin/sed -n "/$MARKER_START/,/# focus-blocker END/p" "$HOSTS" | grep -v "focus-blocker" | grep -v "^$"
fi
echo ""
echo "Ultimas 5 lineas log:"
tail -5 /var/log/focus-blocker.log 2>/dev/null || echo "(sin log aun)"
