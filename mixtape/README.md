# mixtape

Launcher de media + visualizers para tu escritorio: tu feed del algoritmo de
YouTube, mixes guardados, búsqueda de género y radios — con dueño claro para
cada reproducción.

`super+M` abre el **launcher** (kitty `mixtape.player` 1000×660). Al elegir un
media, el launcher **se cierra** y lanza al **owner** — la ventana que corre
la media y es dueña de su audio:

```
super+M ─ launcher (feed/vault/radios, thumbnails) ─ enter ─▶ launcher cierra
   ├─ viz "video" (default) → ventanita mpv con el video
   └─ cualquier otro viz    → mixtape viz (kitty mixtape.viz 900×560):
                  mpv child + espectro/escena/programa; cerrarla = para la música
```

## Teclas del launcher

| tecla | acción |
|---|---|
| `1/2/3`, `Tab` | tabs Feed / Vault / Radios |
| `↑↓`/`jk` | navegar |
| `Enter` | abrir con el **visualizer elegido** (video sin pista de video → espejado); clip: guarda y abre |
| `c` / `C` | **ciclar visualizer** adelante / atrás (default: video) |
| `r` | **radio infinita** (autoplay del algoritmo) en el espejado |
| `a`/`d` | guardar / borrar del vault |
| `f` | filtro solo mixes (≥ 20 min) |
| `s` | búsqueda (enter busca, `Esc` vuelve) |
| `q` | salir |

En la ventana viz: `c`/`C` **cambia de visualizer en vivo** (espejado →
escenas → matrix; la música no se corta: mismo mpv) · `space` pausa · `←→`
seek · `-/+` vol · `h` oculta la barra (escenas) · `q` salir. Los externos
(matrix) corren inline en la misma terminal: mientras están, manda su teclado
(pausa desde la barra MPRIS) y `q` vuelve al ciclo en el siguiente estilo.
En radio ∞ el ciclo no incluye externos (la cola avanza en el loop del viz).

## Pool de visualizers

Orden del ciclo de `c` (los externos entran solos si el binario existe):

| nombre | qué es | reacciona a la música |
|---|---|---|
| `video` | ventanita mpv con el video (default) | — |
| `aleatorio` | sorteo entre todo lo que no es video | — |
| `espejado` | espectro propio: barras con resolución 1/8, gradiente Matugen, reflejo y picos con gravedad; cola ∞ si es radio infinita | sí |
| `estrellas` | starfield; la velocidad del viaje sigue a los graves | sí |
| `donut` | donut.c 3D; gira con la energía, pulsa en cada beat | sí |
| `plasma` | plasma demoscene en half-blocks | sí |
| `vida` | Conway; los beats siembran planeadores | sí |
| `lluvia` | lluvia con salpicaduras; la intensidad sigue el volumen | sí |
| `matrix` | `neo-matrix` (katakana, colorfile generado del tema con `{neo_colors}`) | no |

Elegidos por caber en la kitty viz chica (≈100×30); se descartaron los que
piden ventana grande (nyancat, metrocity, ttysvr). Probados en vivo y
descartados por gusto: cava, cbonsai, pipes-rs, lavat, asciiquarium,
astroterm. Instalar el externo que quedó:

```sh
paru -S --needed neo-matrix
```

Revisión de PKGBUILDs (2026-11-18): ninguno trae scriptlet `.install`;
cbonsai, pipes-rs, lavat y neo-matrix bajan el tarball del tag oficial con
sha256 fijo. asciiquarium y astroterm vienen de `extra` (firmados).
Descartados: **pipes-rs-bin** (binario precompilado con checksums `SKIP`, y
el build lo ejecuta vía help2man) y **terminal-rain-lightning** (git HEAD
sin pinear, `SKIP`, 4 votos) — para lluvia está la escena propia `lluvia`.

Las escenas propias (`src/scenes.rs`) usan el gradiente continuo del tema
(`Theme::ramp`: bg → c5 → c4 → c6 → c7) y se recargan en caliente. Los
programas externos heredan la paleta ANSI de kitty (que ya es Matugen); con
`exec` además podés inyectar hex: al cambiar el wallpaper se reinician con los
colores nuevos (mpv sigue sonando). La kitty viz corre sin ligaduras (si no,
`!=`/`==` del ASCII art se dibujan como `≠`/`═`).

`~/.config/mixtape/viz.tsv` — sumar / pisar / apagar sin tocar código:

```
nombre<TAB>tipo<TAB>param
  tipos: video | aleatorio | espejado | escena <id> | exec <comando>
         video-embed <url> | off
matrix	off                                          # sacarlo del ciclo
relojito	exec	tty-clock -c -C 5                   # uno nuevo
sakuga-mad	video-embed	https://youtube.com/watch?v=…   # mpv muted + espejado
```

En `exec`: `{c0}`…`{c15}` `{fg}` `{bg}` → `rrggbb`; `{#c4}` → `#rrggbb`;
`{neo_colors}` → ruta a un colorfile de neo-matrix con el gradiente del tema.

Descartados: xava/wave (pedido del usuario) y showcqt (este mpv
v0.41.0-dirty rompe todos los `--lavfi-complex`).

## Fuentes

- **Feed**: `yt-dlp :ytrec` con cookies de firefox (tu home feed real, cache
  30 min). El feed del browser tiene módulos ("mixes para vos") que el
  listado plano mezcla → tecla `f` aísla los largos.
- **Vault**: `~/.config/mixtape/mixes.tsv` (TSV git-diffable).
- **Búsqueda**: `ytsearch20:` anónimo; queries persistidas en
  `~/.config/mixtape/searches.tsv`.
- **Radios**: DNBRADIO Main, Nightwave Plaza, SomaFM Groove Salad/DEF CON
  (verificadas en `src/sources.rs`).
- **Clipboard**: copiaste un link de YT → aparece arriba como clip.

## Arquitectura de reproducción (decisión importante)

**Resolve-then-play video-first**: `yt-dlp` intenta primero **sin cookies** y
reintenta con Firefox sólo si la extracción anónima falla. Desde 2026-11-25 la
cuenta de Firefox está en un experimento SABR de YouTube: con cookies devuelve
sólo storyboards, sin formato reproducible; la extracción anónima sí devuelve
URLs directas. Si existe formato progresivo ≤720p el launcher abre mpv-video;
si no, resuelve audio y abre el viz.

**Ciclo de vida**: cada owner escribe su pid en `/tmp/mixtape-media.pid`.
Nueva elección → el anterior muere ("siempre ventana nueva") → el nuevo
abre. Los owners se lanzan `setsid` (desacoplados de la tty del launcher:
sino el SIGHUP de la kitty los mataba — bug real, verificado con zombies).

**MPRIS**: el título se manda con `force-media-title` (post-loadfile,
re-set en `file-loaded`). El bus de mpv-mpris es `mpv.instance-XXXX` — la
barra quickshell lo enumera igual. En radios, el ICY alimenta el título.

**Riesgo cookies** (nov 2026, decisión informada): las cookies ahora sólo se
usan como fallback. La extracción principal es anónima. Si un track requiere
cookies, se hace una extracción desde IP residencial (tu firefox navega con
ProtonVPN: yt-dlp sale por la IP local, más limpia que tu propio browser). Los
casos de ban documentados requieren cookies+datacenter-IP o syncs masivos
nocturnos — órdenes de magnitud por encima de este uso. La vía anónima que
antes fallaba con bgutil PO token volvió a funcionar para streams directos el
2026-11-25.

## Test en vivo

```sh
scripts/e2e.sh   # lanza launchers reales en kitties, emula teclas por
                 # --test-sock, aserta: feed, f, s, esc, cierre del launcher,
                 # MPRIS (título+Playing), ventana owner, kill del owner,
                 # default video y 'c' fijando el espejado (Enter lo respeta)
```

```sh
scripts/viz_test.py   # sin escritorio ni YouTube (pty + audio local):
                      # ciclo c/C en vivo (mismo mpv, matrix inline) y que
                      # cerrar la ventana termine viz/launcher sin huérfanos
```

Logs: `/tmp/mixtape-mpv-owner.log` (mpv-video), `/tmp/mixtape-mpv.log` (viz).

## Estado del sistema

- `mixtape` = launcher; `mixtape viz` = ventana visualizer (subcomando).
- mpv spawnea como child del owner; MPRIS via `mpv-mpris` (ya instalado).
- Tema: parseo de `~/.config/kitty/current-theme.conf` con **hot reload**
  en launcher y viz.
- Reglas Hyprland: `mixtape.player` 1000×660, `mixtape.viz` 900×560
  (ambas float/opaque), iconos en quickshell IconMap.

## Pendientes / ideas

- Sakugas: llenar `viz.tsv` con tus MADs favoritos.
- Prefetch del siguiente track de la radio ∞ (hoy: gap ~3-5s por resolve).
