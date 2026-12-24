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
| `x` | **parecidos** al seleccionado (`Esc` vuelve al feed) |
| `R` | **refrescar**: recomendaciones de otras semillas del vault |
| `y` | sumar el feed de tu cuenta (usa cookies; otra vez = refrescarlo) |
| `m` | feed de tu cuenta: solo música (default) / todo |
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

- **Feed de la cuenta** (`y`, sólo a pedido): `yt-dlp :ytrec` con cookies de firefox (tu home feed real, cache
  30 min). Por defecto se ve **solo música**: la categoría que
  YouTube le da a cada video (de su página, anónimo, cacheada por id en
  `~/.cache/mixtape/categories.tsv`) más palabras del título, para los mixes
  subidos como "Gaming" (`MUSIC_HINTS`). `m` muestra todo; `f`, solo largos.
  Pedir muchas páginas seguidas dispara el captcha de YouTube sobre la IP (y
  corta los streams anónimos): se consulta de a 2, sólo si el título no
  alcanza, y ante un captcha se pausa 12 h.
  Los "Mix - …" son listas, no videos: se abren como radio ∞.
- **Recomendaciones** (`reco`, lo que se ve al abrir): parecidos a 4
  semillas: 2 de lo último que abriste (`~/.config/mixtape/history.tsv`, se
  anota solo y no sale de la máquina) y el resto del vault, de grupos
  distintos. No repite lo guardado ni lo ya abierto. Para mixes busca por estilo (las palabras de
  género y formato del título, `GENRE_WORDS`), sin el artista de la semilla y
  uno por canal; para temas sueltos usa la cola RD. Anónimo, cache 30 min.
- **Vault**: `~/.config/mixtape/mixes.tsv` (TSV git-diffable): lo guardado y a
  la vez las **semillas**. La 5ª columna es el grupo ("dnb", "house"…), se
  edita a mano; `a` guarda sin grupo.
- **Búsqueda**: `ytsearch20:` anónimo; queries persistidas en
  `~/.config/mixtape/searches.tsv`.
- **Radios**: DNBRADIO Main, Nightwave Plaza, SomaFM Groove Salad/DEF CON
  (verificadas en `src/sources.rs`).
- **Clipboard**: copiaste un link de YT → aparece arriba como clip.

## Arquitectura de reproducción (decisión importante)

**Resolve-then-play video-first**: `yt-dlp` resuelve **siempre sin cookies**. Si
existe formato progresivo ≤720p el launcher abre mpv-video; si no, resuelve
audio y abre el viz.

**Ciclo de vida**: cada owner escribe su pid en `/tmp/mixtape-media.pid`.
Nueva elección → el anterior muere ("siempre ventana nueva") → el nuevo
abre. Los owners se lanzan `setsid` (desacoplados de la tty del launcher:
sino el SIGHUP de la kitty los mataba — bug real, verificado con zombies).

**MPRIS**: el título se manda con `force-media-title` (post-loadfile,
re-set en `file-loaded`). El bus de mpv-mpris es `mpv.instance-XXXX` — la
barra quickshell lo enumera igual. En radios, el ICY alimenta el título.

**Cuenta** (dic 2026): las cookies de Firefox se usan sólo para listar el feed,
sólo al apretar `y` y a lo sumo una vez cada 2 min. Reproducir, buscar y pedir
parecidos es anónimo y sin fallback a la cuenta: si YouTube frena la IP, se
avisa y hay que esperar. Usar yt-dlp va igual contra los ToS de YouTube; esto
reduce la exposición de la cuenta, no la elimina.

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
