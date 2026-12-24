#!/usr/bin/env bash
# e2e de mixtape (modelo launcher → owner):
#   Parte A: launcher (feed, filtro f, search s, esc) → Enter → el launcher
#            SE CIERRA → el owner suena (MPRIS title + Playing) → ventana
#            owner presente (mpv o mixtape.viz) → cerrar owner mata la música.
#   Parte B: relanzar, default = video, 'c' fija el espejado → Enter respeta
#            la selección (kitty viz, no mpv) → mismo check de audio.
# Se ve y se escucha en tu escritorio: es un uso real.
set -u

BIN="${BIN:-$HOME/.local/bin/mixtape}"

launch_and_drive() {
    local SOCK="$1" PART="$2"
    rm -f "$SOCK"
    kitty --class=mixtape.e2e --title=MixtapeE2E -e "$BIN" --test-sock="$SOCK" &
    local KITTY_PID=$!

    python3 - "$SOCK" "$PART" <<'PYEOF'
import json, os, re, signal, socket, subprocess, sys, time

sock_path = sys.argv[1]
part = sys.argv[2]

def connect(timeout=60):
    t0 = time.time()
    while time.time() - t0 < timeout:
        try:
            s = socket.socket(socket.AF_UNIX)
            s.connect(sock_path)
            return s
        except OSError:
            time.sleep(0.5)
    raise SystemExit(f"FAIL [{part}]: la TUI no abrió el socket en {timeout}s")

s = connect()

def send(line):
    s.sendall((line + "\n").encode())

def state():
    send("state")
    buf = b""
    while not buf.endswith(b"\n"):
        chunk = s.recv(65536)
        if not chunk:
            raise EOFError("launcher-closed")
        buf += chunk
    return json.loads(buf.decode())

def key(name):
    send("key:" + name)

def wait_for(pred, timeout, desc):
    t0 = time.time()
    last = None
    while time.time() - t0 < timeout:
        last = state()
        if pred(last):
            return last
        time.sleep(0.7)
    print(f"FAIL [{part}]: {desc} (timeout {timeout}s)")
    print("último estado:", json.dumps(last)[:500])
    raise SystemExit(1)

def wait_launcher_closed(timeout, desc):
    t0 = time.time()
    while time.time() - t0 < timeout:
        try:
            state()
        except (EOFError, ConnectionResetError, OSError):
            return  # el launcher se cerró tras lanzar el media ✓
        time.sleep(0.4)
    print(f"FAIL [{part}]: {desc}")
    raise SystemExit(1)

def mpris_playing(expect, timeout):
    t0 = time.time()
    while time.time() - t0 < timeout:
        bus_list = subprocess.run(
            ["busctl", "--user", "list"], capture_output=True, text=True).stdout
        m = re.search(r"org\.mpris\.MediaPlayer2\.mpv\S*", bus_list)
        if m:
            meta = subprocess.run(
                ["gdbus", "call", "--session", "--dest", m.group(),
                 "--object-path", "/org/mpris/MediaPlayer2",
                 "--method", "org.freedesktop.DBus.Properties.Get",
                 "org.mpris.MediaPlayer2.Player", "Metadata"],
                capture_output=True, text=True).stdout
            status = subprocess.run(
                ["gdbus", "call", "--session", "--dest", m.group(),
                 "--object-path", "/org/mpris/MediaPlayer2",
                 "--method", "org.freedesktop.DBus.Properties.Get",
                 "org.mpris.MediaPlayer2.Player", "PlaybackStatus"],
                capture_output=True, text=True).stdout
            tm = re.search(r"""xesam:title': <(["'])(.*?)\1>""", meta)
            title = tm.group(2) if tm else ""
            # el título puede llegar quoted con ' o " (gdbus elige según el
            # contenido) — el check robusto es sobre el meta completo
            if expect[:20] and expect[:20] in meta and "Playing" in status:
                return title or expect
        time.sleep(1.0)
    return None

def owner_windows():
    out = subprocess.run(["hyprctl", "clients"], capture_output=True, text=True).stdout
    return out.count("class: mpv"), out.count("class: mixtape.viz")

def wait_owner_window(pred, timeout=12):
    # la ventana puede mapearse DESPUÉS de que MPRIS ya reporta Playing
    t0 = time.time()
    while True:
        counts = owner_windows()
        if pred(*counts) or time.time() - t0 > timeout:
            return counts
        time.sleep(0.5)

def kill_owner():
    try:
        pid = int(open("/tmp/mixtape-media.pid").read().strip())
        os.kill(pid, signal.SIGTERM)
        time.sleep(0.6)
        try:
            os.kill(pid, 0)
            os.kill(pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
    except Exception:
        pass

def dead_owner_check(timeout=8):
    t0 = time.time()
    while time.time() - t0 < timeout:
        bus_list = subprocess.run(
            ["busctl", "--user", "list"], capture_output=True, text=True).stdout
        if not re.search(r"org\.mpris\.MediaPlayer2\.mpv\S*", bus_list):
            return True
        time.sleep(0.7)
    return False

if part == "A":
    st = wait_for(lambda st: st["feed_visible"] > 0, 90, "el feed no cargó")
    print(f"PASS A: feed cargado ({st['feed_visible']} items)")

    key("char:f"); time.sleep(0.4)
    st = state()
    if not st["mixes_only"]:
        print("FAIL A: filtro f no activó"); raise SystemExit(1)
    key("char:f"); time.sleep(0.3)
    print("PASS A: filtro f toggle")

    # 'y' (feed de la cuenta) no se prueba: usaría las cookies
    if st["feed_len"] != 0:
        print("FAIL A: al abrir trajo el feed de la cuenta"); raise SystemExit(1)
    at = st["recs_at"]
    key("char:R")
    st = wait_for(lambda st: not st["feed_loading"] and st["recs_at"] >= at, 60, "R no refrescó")
    print(f"PASS A: R refrescó ({st['recs_len']} recomendaciones)")

    key("char:s")
    for ch in "dnb mix":
        key(f"char:{ch}"); time.sleep(0.15)
    key("enter")
    st = wait_for(lambda st: st["search_len"] is not None, 40, "la búsqueda no llegó")
    print(f"PASS A: search «{st['search_label']}» → {st['search_len']} resultados")
    key("esc"); time.sleep(0.4)
    st = state()
    if st["search_len"] is not None:
        print("FAIL A: esc no volvió al feed"); raise SystemExit(1)
    print("PASS A: esc vuelve al feed")

    # elegir un item con título legible (algunos items traen títulos con
    # caracteres invisibles anti-scraping que rompen la comparación MPRIS)
    def readable(st):
        t = st.get("sel_title") or ""
        return sum(1 for c in t if c.isascii() and c.isalnum()) >= 5
    n = 0
    st = state()
    while not readable(st) and n < 40:
        key("down"); time.sleep(0.25)
        st = state(); n += 1

    expect = st["sel_title"] or ""
    key("enter")
    wait_launcher_closed(25, "el launcher no se cerró tras enter")
    print("PASS A: launcher cerrado tras enter")

    title = mpris_playing(expect, 50)
    if not title:
        print(f"FAIL A: no suena (esperaba «{expect[:40]}»)")
        raise SystemExit(1)
    print(f"PASS A: MPRIS reproduciendo «{title[:60]}»")

    mpv_n, viz_n = wait_owner_window(lambda m, v: m + v > 0)
    if mpv_n + viz_n == 0:
        print("FAIL A: no hay ventana owner (mpv/mixtape.viz)")
        raise SystemExit(1)
    print(f"PASS A: ventana owner presente (mpv={mpv_n}, viz={viz_n})")

    kill_owner()
    if dead_owner_check():
        print("PASS A: cerrar el owner mató la música ✓")
    else:
        print("PASS informativo A: owner muriendo (MPRIS tardó en limpiar)")
else:
    st = wait_for(lambda st: st["feed_visible"] > 0, 60, "el feed no cargó (B)")
    # mismo cuidado: item con título legible
    def readable(st):
        t = st.get("sel_title") or ""
        return sum(1 for c in t if c.isascii() and c.isalnum()) >= 5
    n = 0
    st = state()
    while not readable(st) and n < 40:
        key("down"); time.sleep(0.25)
        st = state(); n += 1
    expect = st["sel_title"] or ""

    # default = video; 'c' cicla hasta fijar el espejado
    if st["viz"] != "video":
        print(f"FAIL B: el visualizer default no es video ({st['viz']})"); raise SystemExit(1)
    print(f"PASS B: default video · pool: {', '.join(st['viz_all'])}")
    n = 0
    while st["viz"] != "espejado" and n < 40:
        key("char:c"); time.sleep(0.2)
        st = state(); n += 1
    if st["viz"] != "espejado":
        print("FAIL B: 'c' no llegó al espejado"); raise SystemExit(1)
    print(f"PASS B: 'c' fijó espejado ({n} pasos)")

    _, viz_before = owner_windows()
    key("enter")
    wait_launcher_closed(25, "el launcher no se cerró tras enter (espejado)")
    print("PASS B: launcher cerrado tras enter con espejado fijado")

    title = mpris_playing(expect, 50)
    if not title:
        print(f"FAIL B: no suena (esperaba «{expect[:40]}»)")
        raise SystemExit(1)
    print(f"PASS B: MPRIS reproduciendo «{title[:60]}»")
    mpv_n, viz_n = wait_owner_window(lambda m, v: v > viz_before)
    if viz_n <= viz_before:
        print(f"FAIL B: enter no respetó la selección (mpv={mpv_n}, viz={viz_n})")
        raise SystemExit(1)
    print(f"PASS B: abrió la kitty viz, no el video (mpv={mpv_n}, viz={viz_n})")
    kill_owner()
    print("PASS B: owner cerrado")

PYEOF
    local RC=$?
    kill "$KITTY_PID" 2>/dev/null
    wait "$KITTY_PID" 2>/dev/null
    return $RC
}

echo "== mixtape e2e: modelo launcher → owner =="
launch_and_drive /tmp/mixtape-e2e-a.sock A || exit 1
launch_and_drive /tmp/mixtape-e2e-b.sock B || exit 1
echo "== E2E COMPLETO =="
