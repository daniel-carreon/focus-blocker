# PRP — Focus Blocker

> Product Requirements Prompt. Pasa este archivo entero a Claude Code, Cursor, o cualquier agente IA capaz de escribir codigo. Te reconstruye la app completa.

## Contexto

Necesito un sistema de bloqueo de sitios web distractores para macOS que sea **anti-bypass por diseno**. Las apps comerciales (Cold Turkey, Freedom, Opal, ScreenZen, Self-Control) son bypasseables en 30 segundos: matar el daemon, reinstalar, reboot a recovery, etc.

Quiero algo que ni yo mismo pueda desactivar mientras la ventana de bloqueo este activa. La idea es trasladar la disciplina de "fuerza de voluntad" a "arquitectura de sistema".

## Stack

- **macOS** (cualquier version reciente, Apple Silicon o Intel)
- **bash** (incluido en macOS)
- **launchd** (sistema de daemons nativo de macOS)
- **/etc/hosts** + **chflags** (utilidades nativas)
- **NO** Python, Node, Go, Rust, ni dependencias externas

## Arquitectura

### Componente 1: blocklist plain text

Archivo `blocked-domains.txt` con una linea por dominio. Lineas con `#` son ignoradas. Editable sin reiniciar nada.

Default:
```
# YouTube
youtube.com
www.youtube.com
m.youtube.com
youtu.be

# X / Twitter
x.com
www.x.com
twitter.com
www.twitter.com
t.co

# Instagram
instagram.com
www.instagram.com
m.instagram.com

# LinkedIn
linkedin.com
www.linkedin.com
m.linkedin.com

# Facebook
facebook.com
www.facebook.com
m.facebook.com
fb.com
```

### Componente 2: tick.sh (idempotente, corre cada 60s como root)

Logica:

1. Lee la hora actual (`date +%H`).
2. Decide si la ventana actual es de bloqueo o libre. Default:
   - 5:00 - 9:00 AM: bloqueado
   - 13:00 - 17:00: bloqueado
   - 18:00 - 20:00: bloqueado
   - Resto: libre
3. Detecta el estado actual: busca el marker `# focus-blocker BEGIN` en `/etc/hosts`.
4. Si **deberia bloquear** y **no esta bloqueado**:
   - `chflags noschg /etc/hosts` (quitar inmutabilidad, si ya existia)
   - Append al final de `/etc/hosts` un bloque entre markers:
     ```
     # focus-blocker BEGIN
     127.0.0.1 dominio1
     ::1 dominio1
     127.0.0.1 dominio2
     ::1 dominio2
     ...
     # focus-blocker END
     ```
   - `dscacheutil -flushcache` y `killall -HUP mDNSResponder` para flushear cache DNS del sistema
   - **CRITICO:** `pkill -f "Helper (Network)"` para Chrome/Arc/Brave/Edge y `pkill -f "com.apple.WebKit.Networking"` para Safari. Esto invalida sus cache DNS internos + conexiones HTTP/2 + QUIC persistentes. Sin esto, una pestania YouTube ya abierta sigue funcionando.
   - `chflags schg /etc/hosts` (kernel-level immutable flag)
   - Log la transicion a `/var/log/focus-blocker.log`
5. Si **no deberia bloquear** y **esta bloqueado**:
   - `chflags noschg /etc/hosts`
   - Borrar el bloque entre markers con `sed -i ''`
   - Limpiar trailing newlines con perl
   - Flush DNS
   - Log la transicion
6. Si **deberia bloquear** y **ya esta bloqueado**: re-aplicar `chflags schg` por si alguien lo removio (defense in depth).
7. Si **no deberia bloquear** y **no esta bloqueado**: no-op.

### Componente 3: LaunchDaemon plist

Archivo `com.[USERNAME].focus-blocker.plist` instalado en `/Library/LaunchDaemons/` con permisos `root:wheel 644`.

Configuracion:
- `StartInterval`: 60
- `RunAtLoad`: true
- `KeepAlive`: false
- `StandardOutPath`: `/var/log/focus-blocker.log`
- `StandardErrorPath`: `/var/log/focus-blocker.error.log`
- `ProgramArguments`: `["/bin/bash", "<ruta absoluta a tick.sh>"]`

### Componente 4: install.sh

Script de instalacion one-shot. Requiere `sudo`.

Pasos:
1. Verifica que se esta corriendo como root (`$EUID -eq 0`).
2. Detecta la ruta absoluta donde vive el repo (para hacerlo portable entre Macs).
3. Hace `chmod +x tick.sh` y `chmod 644 blocked-domains.txt`.
4. Si ya existe el plist cargado, hace `launchctl bootout system <plist>` (idempotencia).
5. Genera el plist con la ruta correcta inyectada (no hardcodear).
6. `chown root:wheel` y `chmod 644` el plist.
7. `launchctl bootstrap system <plist>`.
8. `launchctl kickstart -k system/com.[USERNAME].focus-blocker` (forzar primer tick).
9. Imprime instrucciones de status + log.

### Componente 5: status.sh

Script para inspeccionar estado actual:
- Hora actual
- Ventana actual y si deberia bloquear
- Si `/etc/hosts` tiene los markers (esta bloqueando)
- Si `/etc/hosts` esta inmutable (`ls -lO` busca `schg`)
- Estado del daemon (`launchctl print system/com.[USERNAME].focus-blocker`)
- Dominios activos (si esta bloqueando)
- Ultimas 5 lineas de `/var/log/focus-blocker.log`

## Reglas de oro

1. **Idempotente**: tick.sh se puede correr 1 vez o 1000 veces, mismo resultado.
2. **No flow control basado en network**: nunca decidir bloquear/desbloquear con base en si una request HTTP responde. Solo en hora local.
3. **Self-healing**: si Mac duerme/reboot, al despertar el daemon corre y se sincroniza al estado correcto en max 60s.
4. **Defense in depth**: re-aplicar `chflags schg` cada minuto incluso si ya esta aplicado.
5. **NO documentar el procedimiento de desinstalacion en el README**. Quien instalo el sistema ya lo conoce; quien lo necesita desinstalar a las 6:30 AM porque "hoy si necesito ver un video" no debe encontrar instrucciones rapidas.

## Edge cases que debes manejar

1. **Chrome conexiones persistentes**: `/etc/hosts` solo afecta NUEVAS resoluciones DNS. Chrome mantiene cache DNS interno + HTTP/2 streams + QUIC connections abiertos por minutos. Sin matar `Helper (Network)`, una pestania YT abierta antes del bloqueo sigue cargando. Esto fue un bug encontrado en produccion el 30 Abr 2026 — la solucion: matar el proceso de red del browser (no el browser entero) al transicionar unblock → block.

2. **Sleep/Wake del Mac**: launchd con `StartInterval` corre cada 60s del wall clock. Si el Mac duerme 8 horas, NO se acumulan 480 invocaciones — solo corre una vez al despertar. Eso es deseable.

3. **Editar /etc/hosts manualmente mientras esta inmutable**: imposible. Devuelve "Operation not permitted" incluso con sudo. La unica forma es esperar al unblock automatico o `chflags noschg` antes (pero el siguiente tick lo re-aplica).

4. **Plist con ruta hardcodeada**: NO. La ruta del repo varia segun donde lo clones. install.sh debe inyectar la ruta absoluta detectada en runtime con `cd "$(dirname "${BASH_SOURCE[0]}")" && pwd`.

5. **Multiples reboots seguidos**: el daemon se carga al boot via `RunAtLoad`. Si al primer tick `/etc/hosts` ya tenia los markers de una sesion anterior, la logica idempotente lo detecta y solo re-aplica `chflags schg`. Sin duplicar entradas.

## Validacion post-instalacion

Despues de correr `sudo bash install.sh`:

```bash
# Daemon cargado
launchctl print system/com.[USERNAME].focus-blocker | grep "state ="

# Log existe y tiene entradas
tail -5 /var/log/focus-blocker.log

# Si estamos en ventana de bloqueo, /etc/hosts tiene los markers
grep "focus-blocker BEGIN" /etc/hosts

# Si estamos en ventana de bloqueo, /etc/hosts es inmutable
ls -lO /etc/hosts | grep schg

# Test funcional: en ventana de bloqueo, esto debe colgar/fallar
curl -s --connect-timeout 3 https://www.youtube.com -o /dev/null -w "%{http_code}\n"
# Esperado: 000 o connection refused
```

## Output esperado

Genera estos archivos en el directorio actual:

```
focus-blocker/
├── README.md                      # Documentacion publica (sin instrucciones de bypass)
├── PRP.md                         # Este archivo (para reconstruirlo)
├── LICENSE                        # MIT
├── .gitignore                     # *.log, .DS_Store
├── tick.sh                        # Componente 2
├── status.sh                      # Componente 5
├── install.sh                     # Componente 4
├── blocked-domains.txt            # Componente 1
└── com.focus-blocker.plist.template  # Template del plist (install.sh genera el final)
```

Cuando termines, imprime las instrucciones de uso:

```bash
sudo bash install.sh
bash status.sh
tail -f /var/log/focus-blocker.log
```

Eso es todo. Sin tests automatizados (es un script simple), sin CI, sin Docker. macOS + bash + launchd.
