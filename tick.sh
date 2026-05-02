#!/bin/bash
# focus-blocker tick: idempotente, corre cada minuto via LaunchDaemon como root.
# Decide bloquear/desbloquear segun hora actual y sincroniza /etc/hosts.
# Despues de bloquear: chflags schg => archivo inmutable, no editable ni con sudo
# hasta el siguiente unblock automatico.

set -uo pipefail

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
DOMAINS_FILE="$SCRIPT_DIR/blocked-domains.txt"
HOSTS="/etc/hosts"
MARKER_START="# focus-blocker BEGIN"
MARKER_END="# focus-blocker END"
LOG="/var/log/focus-blocker.log"

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $1" >> "$LOG" 2>/dev/null || true; }

# --- Decide ventana segun hora actual ---
# Bloqueado: 5-9 AM, 1-5 PM, 6-8 PM (10 hrs)
# Libre: 9 AM-1 PM, 5-6 PM, 8 PM-5 AM
hour=$((10#$(date +%H)))
should_block=false
if   (( hour >= 5  && hour < 9  )); then should_block=true
elif (( hour >= 13 && hour < 17 )); then should_block=true
elif (( hour >= 18 && hour < 20 )); then should_block=true
fi

# --- Estado actual ---
is_blocked=false
grep -q "$MARKER_START" "$HOSTS" 2>/dev/null && is_blocked=true

# --- Sincronizar ---
if $should_block && ! $is_blocked; then
  /usr/bin/chflags noschg "$HOSTS" 2>/dev/null || true

  {
    echo ""
    echo "$MARKER_START"
    while IFS= read -r line; do
      domain="${line%%#*}"
      domain="${domain// /}"
      [[ -z "$domain" ]] && continue
      echo "127.0.0.1 $domain"
      echo "::1 $domain"
    done < "$DOMAINS_FILE"
    echo "$MARKER_END"
  } >> "$HOSTS"

  /usr/bin/dscacheutil -flushcache 2>/dev/null || true
  /usr/bin/killall -HUP mDNSResponder 2>/dev/null || true

  # Invalidar conexiones persistentes de browsers (cache DNS interno + QUIC + HTTP/2 streams).
  # /etc/hosts solo afecta nuevas resoluciones; sin esto, una pestania YT abierta antes
  # del bloqueo sigue funcionando. Mata SOLO el proceso de red, no el browser entero
  # (Daniel no pierde sus pestanias, solo se reconectan).
  /usr/bin/pkill -f "Helper \(Network\)" 2>/dev/null || true        # Chrome / Arc / Brave / Edge (Chromium)
  /usr/bin/pkill -f "com.apple.WebKit.Networking" 2>/dev/null || true  # Safari

  /usr/bin/chflags schg "$HOSTS"
  log "BLOCKED hour=$hour browsers_kicked=1"

elif ! $should_block && $is_blocked; then
  /usr/bin/chflags noschg "$HOSTS" 2>/dev/null || true

  /usr/bin/sed -i '' "/$MARKER_START/,/$MARKER_END/d" "$HOSTS"
  # Limpiar lineas vacias trailing
  /usr/bin/perl -i -pe 'chomp if eof' "$HOSTS"

  /usr/bin/dscacheutil -flushcache 2>/dev/null || true
  /usr/bin/killall -HUP mDNSResponder 2>/dev/null || true

  log "UNBLOCKED hour=$hour"

elif $should_block && $is_blocked; then
  # Re-aplicar schg por si se removio (defense in depth)
  /usr/bin/chflags schg "$HOSTS" 2>/dev/null || true
fi

exit 0
