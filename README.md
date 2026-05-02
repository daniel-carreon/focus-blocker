# Focus Blocker

> Bloqueo anti-bypass de sitios distractores para macOS. Time-locked, imposible de desactivar mientras la ventana de bloqueo este activa.

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Platform: macOS](https://img.shields.io/badge/Platform-macOS-lightgrey.svg)](https://www.apple.com/macos/)

## Por que

Las apps comerciales que existen son bypasseables en 30 segundos:

| App | Precio | Bypass |
|-----|--------|--------|
| Cold Turkey Blocker | $39 lifetime | Reinstalar |
| Freedom | $8.99/mes | Killar el daemon |
| Opal | $9.99/mes | Borrar la app |
| ScreenZen | Gratis | Desinstalar |
| Self-Control | Gratis | Reboot a Recovery |

Focus Blocker NO es bypasseable. Usa `chflags schg` (kernel-level immutable flag) sobre `/etc/hosts`. Mientras este activo, ni `sudo` lo puede modificar. El daemon root re-aplica el flag cada 60 segundos.

**No es voluntad. Es arquitectura.**

## Como funciona

```
LaunchDaemon (root) → tick.sh cada 60s
                        ↓
                    ¿hora actual en ventana de bloqueo?
                        ↓
                   SI → chflags noschg /etc/hosts
                         agregar 127.0.0.1 [dominios]
                         flush DNS + matar Helper Network de browsers
                         chflags schg /etc/hosts (inmutable)
                        ↓
                   NO → chflags noschg /etc/hosts
                         remover entradas
                         flush DNS
```

`/etc/hosts` redirige los dominios bloqueados a 127.0.0.1. El browser intenta cargar y falla. `chflags schg` evita que tu yo del futuro (drogado de dopamina) los borre.

## Default schedule

| Ventana | Estado |
|---------|--------|
| 5:00 - 9:00 AM | Bloqueado (deep work matutino) |
| 9:00 AM - 1:00 PM | Libre |
| 1:00 - 5:00 PM | Bloqueado (deep work vespertino) |
| 5:00 - 6:00 PM | Libre |
| 6:00 - 8:00 PM | Bloqueado (deep work nocturno) |
| 8:00 PM - 5:00 AM | Libre |

10 horas/dia bloqueadas. Mismo horario todos los dias.

Cambiar el horario: editar las condiciones en `tick.sh` linea ~22.

## Default blocklist

YouTube, X/Twitter, Instagram, LinkedIn, Facebook (con sus variantes mobile/www/short-links). 21 dominios total.

Editar `blocked-domains.txt`. El cambio aplica en max 60 segundos sin reiniciar nada.

## Instalacion

Requisitos: macOS, acceso sudo.

```bash
git clone https://github.com/daniel-carreon/focus-blocker.git
cd focus-blocker
sudo bash install.sh
```

El instalador:
1. Genera el plist con la ruta correcta a tu copia local (portable)
2. Lo coloca en `/Library/LaunchDaemons/`
3. Carga el daemon como root
4. El primer tick corre inmediatamente (RunAtLoad)

Despues de instalar, queda corriendo permanente. Sobrevive reboots.

## Status

```bash
bash status.sh
```

Muestra:
- Hora actual y ventana
- Si esta bloqueando ahora
- Si `/etc/hosts` esta inmutable (chflags schg)
- Estado del daemon
- Dominios activos en /etc/hosts (si esta bloqueando)
- Ultimas 5 lineas del log

```bash
tail -f /var/log/focus-blocker.log
```

## Personalizar

### Cambiar horario

Edita `tick.sh`. Esta seccion define las ventanas:

```bash
hour=$((10#$(date +%H)))
should_block=false
if   (( hour >= 5  && hour < 9  )); then should_block=true
elif (( hour >= 13 && hour < 17 )); then should_block=true
elif (( hour >= 18 && hour < 20 )); then should_block=true
fi
```

Agregar/quitar/mover ventanas a tu gusto. El cambio aplica en el siguiente tick.

### Cambiar dominios

Edita `blocked-domains.txt`. Una linea por dominio. Lineas con `#` se ignoran.

```
# Mi blocklist personal
news.ycombinator.com
reddit.com
www.reddit.com
old.reddit.com
```

### Quitar el matar-browsers

Si no quieres que cierre las pestanias abiertas al entrar en ventana de bloqueo, comenta las lineas `pkill` en `tick.sh`. Trade-off: tabs ya cargadas siguen funcionando (cache DNS interno + conexiones HTTP/2 persistentes).

## Dejar de usarlo

Por diseno, este README **no documenta** el procedimiento de desinstalacion. Si llegas a un punto donde lo necesitas legitimamente, el conocimiento existe en tu cabeza desde el dia que instalaste (corriste install.sh y plist + chflags + LaunchDaemon).

Si llegas en medio de una ventana de bloqueo "porque hoy si necesito YouTube", esa es exactamente la situacion para la que fue construido. Espera a la ventana libre.

## Como reconstruirlo desde cero (con tu propio Claude Code / Cursor)

El repo incluye [`PRP.md`](./PRP.md) — un Product Requirements Prompt. Pasalo a Claude Code, Cursor o cualquier agente IA, y te reconstruye la app completa en una sola sesion. Util para entender el codigo o adaptarlo a Linux/Windows.

## Limitaciones

- **Solo macOS**. No bloquea iPhone/iPad. Para iOS usa Screen Time.
- **Solo el Mac donde lo instalas**. Si tienes varias maquinas, instalar en cada una.
- **Ventana de bypass de microsegundos** entre `noschg` y `schg` cada minuto. Practicamente irrelevante (race condition imposible de explotar manualmente).

## Licencia

MIT. Construye encima sin pedir permiso.

## Autor

[@daniel-carreon](https://github.com/daniel-carreon) - SaaS Factory Community.

Si te sirve, [cuentamelo en X](https://x.com/danicarreonr) o [unete a SaaS Factory](https://saasfactory.so).
