#!/usr/bin/env python3
"""Tests de la ventana viz y el launcher en una pty (sin escritorio, sin YouTube).

  1. ciclo en vivo: 'c'/'C' cambian de estilo sin tocar mpv (mismo pid);
     matrix (neo-matrix) corre inline y 'q' vuelve al ciclo.
  2. hangup: cerrar la terminal (lo que pasa al cerrar la kitty) debe
     terminar el proceso y a su mpv — antes crossterm se colgaba al 100% CPU.

Uso:  scripts/viz_test.py [binario]   (default ~/.local/bin/mixtape)
Requiere un audio local: genera /tmp/mixtape-test/beat.ogg con ffmpeg si falta.
"""
import fcntl, os, pty, struct, subprocess, sys, termios, time

BIN = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/.local/bin/mixtape")
AUDIO = "/tmp/mixtape-test/beat.ogg"
ok = True


def check(cond, msg):
    global ok
    print(("PASS " if cond else "FAIL ") + msg)
    ok = ok and bool(cond)


def ensure_audio():
    if os.path.exists(AUDIO):
        return
    os.makedirs(os.path.dirname(AUDIO), exist_ok=True)
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "lavfi", "-i",
                    "aevalsrc='0.9*sin(2*PI*50*t)*exp(-9*mod(t,0.5))"
                    "+0.25*sin(2*PI*(150+1800*mod(t,4)/4)*t)':s=44100:d=120",
                    "-ac", "2", AUDIO], check=True)


def spawn(args):
    pid, fd = pty.fork()
    if pid == 0:
        os.execv(BIN, [BIN, *args])
    fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 30, 100, 0, 0))
    return pid, fd


def viz(style_args):
    return spawn(["viz", *style_args, f"--url={AUDIO}", "--title=viz_test", "--dur=120"])


def drain(fd, t):
    end = time.time() + t
    while time.time() < end:
        try:
            os.set_blocking(fd, False)
            os.read(fd, 65536)
        except OSError:
            time.sleep(0.03)


def tree(pid):
    kids = []
    for p in os.listdir("/proc"):
        if not p.isdigit():
            continue
        try:
            st = open(f"/proc/{p}/stat").read()
            if int(st.rsplit(")", 1)[1].split()[1]) == pid:
                kids.append((int(p), open(f"/proc/{p}/comm").read().strip()))
        except OSError:
            pass
    out = []
    for c, n in kids:
        out.append((c, n))
        out.extend(tree(c))
    return out


def names(pid):
    return {n for _, n in tree(pid)}


def mpv_pids(pid):
    return [c for c, n in tree(pid) if n == "mpv"]


def wait_exit(pid, timeout, fd=None):
    """Espera la salida. Con `fd` sigue leyendo la pty: si nadie lee, el viz
    se bloquea escribiendo frames y parece colgado (falso negativo)."""
    t0 = time.time()
    while time.time() - t0 < timeout:
        if os.waitpid(pid, os.WNOHANG)[0] == pid:
            return time.time() - t0
        if fd is not None:
            drain(fd, 0.03)
        else:
            time.sleep(0.03)
    return None


def kill_hard(pid):
    for c, _ in tree(pid):
        try:
            os.kill(c, 9)
        except OSError:
            pass
    try:
        os.kill(pid, 9)
        os.waitpid(pid, 0)
    except OSError:
        pass


def test_cycle():
    print("== ciclo en vivo")
    pid, fd = viz(["--style=mirror"])
    drain(fd, 2.5)
    m0 = mpv_pids(pid)
    check(len(m0) == 1, "mpv arrancó")
    for _ in range(6):  # espejado → … → matrix
        os.write(fd, b"c")
        drain(fd, 0.5)
    drain(fd, 0.8)
    check("neo-matrix" in names(pid), "6×c llega a matrix (inline)")
    check(mpv_pids(pid) == m0, "mpv es el mismo (la música no se corta)")
    os.write(fd, b"q")
    drain(fd, 1.2)
    check("neo-matrix" not in names(pid) and os.waitpid(pid, os.WNOHANG) == (0, 0),
          "q en matrix vuelve al ciclo")
    os.write(fd, b"C")  # la 1ª tecla tras volver no debe perderse
    drain(fd, 1.0)
    check("neo-matrix" in names(pid), "C justo después de volver → matrix (no se pierde la tecla)")
    os.write(fd, b"q")
    drain(fd, 1.2)
    os.write(fd, b"c")
    drain(fd, 0.6)
    os.write(fd, b"q")
    t = wait_exit(pid, 3, fd)
    check(t is not None, "q en una escena cierra el viz")
    check(m0 and not os.path.exists(f"/proc/{m0[0]}"), "mpv murió con el viz")
    if t is None:
        kill_hard(pid)


def test_hangup(label, args):
    pid, fd = spawn(args)
    drain(fd, 2.5)
    kids = [c for c, _ in tree(pid)]
    os.close(fd)  # la kitty se cierra
    t = wait_exit(pid, 4)
    check(t is not None and t < 1.0, f"hangup {label}: termina ({t and round(t, 2)}s)")
    time.sleep(0.4)
    alive = [c for c in kids if os.path.exists(f"/proc/{c}")]
    check(not alive, f"hangup {label}: sin hijos huérfanos")
    if t is None:
        kill_hard(pid)
    for c in alive:
        try:
            os.kill(c, 9)
        except OSError:
            pass


if __name__ == "__main__":
    ensure_audio()
    test_cycle()
    print("== cerrar la ventana (hangup)")
    test_hangup("espejado", ["viz", "--style=mirror", f"--url={AUDIO}", "--title=t"])
    test_hangup("escena", ["viz", "--style=scene:plasma", f"--url={AUDIO}", "--title=t"])
    test_hangup("matrix", ["viz", "--style=exec",
                           "--cmd=neo-matrix --colorfile={neo_colors} --charset=katakana",
                           f"--url={AUDIO}", "--title=t"])
    test_hangup("launcher", [])
    print("== OK" if ok else "== HAY FALLAS")
    sys.exit(0 if ok else 1)
