"""A throwaway desktop: a nested Hyprland with its own home, buses and audio,
running a copy of the shell with everything it launches replaced by fakes.

    /tmp/qs-qa-XXXX/
      run/        XDG_RUNTIME_DIR (compositor, D-Bus and PipeWire sockets)
      home/       HOME; home/.config/quickshell is the copy of the shell
      calls.log   every fake command that ran, one per line
      logs/       output of each process
"""
import json
import os
import re
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from . import fixtures

QA = Path(__file__).resolve().parent.parent
SHELL = QA.parent.parent
PREFIX = "qs-qa-"
SCREEN = "QA"
# What the host needs, and what for.
NEEDS = {
    "Hyprland": "the compositor", "hyprctl": "the compositor", "qs": "Quickshell",
    "dbus-daemon": "private D-Bus", "gdbus": "notifications with actions",
    "pipewire": "private audio", "wireplumber": "private audio",
    "grim": "screenshots", "wf-recorder": "recordings", "ffmpeg": "recordings", "magick": "captures",
}

HYPR_CONFIG = """
hl.config({
    animations = { enabled = false },
    misc = { disable_hyprland_logo = true, disable_splash_rendering = true, disable_watchdog_warning = true, background_color = "rgb(30343a)" },
    cursor = { invisible = true, no_warps = true },
    ecosystem = { no_update_news = true, no_donation_nag = true },
})
hl.monitor({ output = "SCREEN", mode = "WIDTHxHEIGHT@60", position = "0x0", scale = 1 })
"""

# No service files, so nothing gets started by asking for its name (a portal
# would open links in a real browser).
BUS_CONFIG = """<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig><type>session</type><listen>unix:path=SOCKET</listen>
<policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy>
</busconfig>
"""

PIPEWIRE_CONFIG = """context.objects = [
  { factory = adapter args = { factory.name = support.null-audio-sink node.name = qa_speakers node.description = "QA Speakers" media.class = Audio/Sink audio.position = [ FL FR ] object.linger = true } }
  { factory = adapter args = { factory.name = support.null-audio-sink node.name = qa_headphones node.description = "QA Headphones" media.class = Audio/Sink audio.position = [ FL FR ] object.linger = true } }
  { factory = adapter args = { factory.name = support.null-audio-sink node.name = qa_mic node.description = "QA Microphone" media.class = Audio/Source audio.position = [ FL FR ] object.linger = true } }
]
"""

# None of the machine's own devices.
WIREPLUMBER_CONFIG = """wireplumber.profiles = {
  main = {
    hardware.audio = disabled
    hardware.bluetooth = disabled
    hardware.video-capture = disabled
  }
}
"""


class QaError(Exception):
    pass


def wait(check, timeout=5.0, what="", step=0.05):
    """What `check` returned once it was true; fails with `what` if it never is."""
    end = time.monotonic() + timeout
    while True:
        value = check()
        if value:
            return value
        if time.monotonic() > end:
            raise QaError(f"timed out waiting for {what or 'a condition'}")
        time.sleep(step)


def check_host():
    missing = [f"{name} ({why})" for name, why in NEEDS.items() if not shutil.which(name)]
    if missing:
        raise QaError("missing: " + ", ".join(missing))
    if not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") or not os.environ.get("WAYLAND_DISPLAY"):
        raise QaError("needs a running Hyprland session to nest in")


def alive():
    """The instances on this machine, newest first."""
    found = [Instance(p) for p in Path(tempfile.gettempdir()).glob(PREFIX + "*") if (p / "env.json").exists()]
    return sorted(found, key=lambda i: i.dir.stat().st_mtime, reverse=True)


class Instance:
    def __init__(self, directory):
        self.dir = Path(directory)
        self.run_dir = self.dir / "run"
        self.home = self.dir / "home"
        self.config = self.home / ".config/quickshell"
        self.calls_log = self.dir / "calls.log"
        self._calls_read = 0

    @property
    def name(self):
        return self.dir.name.removeprefix(PREFIX)

    # --- Life ---------------------------------------------------------------

    @classmethod
    def create(cls, slow=1.0, size=(1920, 1080), ttl=0, shell=SHELL):
        """`slow`: how many times longer animations last. `ttl`: seconds it may
        outlive this process, 0 to go with it."""
        check_host()
        self = cls(tempfile.mkdtemp(prefix=PREFIX))
        try:
            self._watch(ttl)
            self._write_files(size, slow, Path(shell))
            self._start_compositor()
            self._start_audio()
            self.start_shell()
            self._start_apps()
        except BaseException:
            keep = self._logs_tail()
            self.destroy()
            print(keep, file=sys.stderr)
            raise
        return self

    def destroy(self):
        # Only ever something `create` made.
        if not self.dir.name.startswith(PREFIX) or not self.dir.exists():
            return
        for sig, patience in ((signal.SIGTERM, 2), (signal.SIGKILL, 2)):
            for pid in self._pids():
                try:
                    os.kill(pid, sig)
                except ProcessLookupError:
                    pass
            end = time.monotonic() + patience
            while self._pids() and time.monotonic() < end:
                time.sleep(0.05)
        for line in Path("/proc/self/mounts").read_text().splitlines():
            mount = line.split()[1]
            if mount.startswith(f"{self.dir}/"):
                subprocess.run(["fusermount3", "-uz", mount], capture_output=True)
        shutil.rmtree(self.dir, ignore_errors=True)

    def _pids(self):
        """Everything started in here, whoever its parent is now."""
        mark = f"QA_DIR={self.dir}".encode()
        found = []
        for p in Path("/proc").iterdir():
            if not p.name.isdigit() or int(p.name) == os.getpid():
                continue
            try:
                if mark in (p / "environ").read_bytes().split(b"\0") and b"_watch" not in (p / "cmdline").read_bytes():
                    found.append(int(p.name))
            except OSError:
                pass
        return found

    def _watch(self, ttl):
        """A process of its own destroys the instance if this one is killed."""
        subprocess.Popen([sys.executable, str(QA / "qa"), "_watch", str(self.dir), str(os.getpid()), str(ttl)],
                         start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def watch(self, owner, ttl):
        while self.dir.exists():
            time.sleep(0.5)
            try:
                expired = time.time() - self.dir.stat().st_mtime > ttl if ttl else not Path(f"/proc/{owner}").exists()
            except FileNotFoundError:
                return
            if expired:
                self.destroy()

    def touch(self):
        """Puts off the expiry of an instance that is being used."""
        os.utime(self.dir)

    # --- Making it ----------------------------------------------------------

    def _write_files(self, size, slow, shell):
        for sub in ("run", "logs", "home/.config/pipewire/pipewire.conf.d", "home/.config/wireplumber/wireplumber.conf.d",
                    "home/.config/slideshow", "home/.config/hypr", "home/.local/bin", "home/.local/share", "home/.cache"):
            (self.dir / sub).mkdir(parents=True, exist_ok=True)
        self.run_dir.chmod(0o700)
        self.calls_log.touch()
        config = HYPR_CONFIG.replace("SCREEN", SCREEN).replace("WIDTH", str(size[0])).replace("HEIGHT", str(size[1]))
        (self.dir / "hypr.lua").write_text(config)
        (self.dir / "bus.conf").write_text(BUS_CONFIG.replace("SOCKET", str(self.run_dir / "bus")))
        (self.home / ".config/pipewire/pipewire.conf.d/qa.conf").write_text(PIPEWIRE_CONFIG)
        (self.home / ".config/wireplumber/wireplumber.conf.d/qa.conf").write_text(WIREPLUMBER_CONFIG)
        fonts = Path.home() / ".local/share/fonts"
        if fonts.exists():
            (self.home / ".local/share/fonts").symlink_to(fonts)
        fixtures.write(self.dir)
        self._write_env()
        self.copy_shell(shell, slow)

    def copy_shell(self, shell=SHELL, slow=1.0):
        """The shell as it is on disk, with a fixed theme and clock, and the
        motion recorder that the real one doesn't carry."""
        shutil.rmtree(self.config, ignore_errors=True)
        shutil.copytree(shell, self.config, ignore=shutil.ignore_patterns("qa", ".git", ".agents", ".claude", ".qmlls.ini", "notifications.json"))
        (self.config / "machine.json").write_text(json.dumps({"primaryScreen": SCREEN, "agentsMonitor": SCREEN}))
        shutil.copy(QA / "colors.json", self.config / "style/colors.json")
        shutil.copytree(QA / "overlay", self.config, dirs_exist_ok=True)
        self._patch("Ipc.qml", r"^    UiIpc \{\}$", "    UiIpc {}\n    TraceIpc {}")
        if slow != 1:
            tokens = self.config / "style/Tokens.qml"
            head, block, tail = re.split(r"(component AnimDurationTokens: QtObject \{.*?\})", tokens.read_text(), flags=re.S)
            tokens.write_text(head + re.sub(r"(: )(\d+)", lambda m: m[1] + str(round(int(m[2]) * slow)), block) + tail)

    def _patch(self, file, pattern, replacement):
        path = self.config / file
        text, count = re.subn(pattern, replacement, path.read_text(), flags=re.M)
        if count != 1:
            raise QaError(f"{file} changed: qalib/instance.py expects /{pattern}/ in it once")
        path.write_text(text)

    def _write_env(self):
        env = {k: v for k, v in os.environ.items() if k in ("USER", "LOGNAME", "LANG", "SHELL", "TERM", "XDG_SESSION_TYPE")}
        env.update({
            "QA_DIR": str(self.dir),
            "HOME": str(self.home),
            "PATH": f"{QA}/fakes/bin:/usr/local/bin:/usr/bin:/bin",
            "XDG_RUNTIME_DIR": str(self.run_dir),
            "XDG_CONFIG_HOME": str(self.home / ".config"),
            "XDG_CACHE_HOME": str(self.home / ".cache"),
            "XDG_STATE_HOME": str(self.home / ".local/state"),
            "XDG_DATA_HOME": str(self.home / ".local/share"),
            # Only the fixture's apps; icons and fonts are the machine's.
            "XDG_DATA_DIRS": str(self.dir / "share"),
            "XDG_CURRENT_DESKTOP": "Hyprland",
            "DBUS_SESSION_BUS_ADDRESS": f"unix:path={self.run_dir}/bus",
            # The machine's Bluetooth, network and polkit stay out of reach.
            "DBUS_SYSTEM_BUS_ADDRESS": f"unix:path={self.run_dir}/no-system-bus",
            "PYTHONDONTWRITEBYTECODE": "1",
        })
        (self.dir / "env.json").write_text(json.dumps(env))

    @property
    def env(self):
        env = json.loads((self.dir / "env.json").read_text())
        hypr = sorted((self.run_dir / "hypr").glob("*")) if (self.run_dir / "hypr").exists() else []
        sockets = [p.name for p in self.run_dir.glob("wayland-*") if not p.name.endswith(".lock")]
        if hypr and sockets:
            env["HYPRLAND_INSTANCE_SIGNATURE"] = hypr[0].name
            env["WAYLAND_DISPLAY"] = sockets[0]
        return env

    # --- Processes ----------------------------------------------------------

    def spawn(self, name, args, **env):
        with open(self.dir / "logs" / f"{name}.log", "w") as log:
            return subprocess.Popen(args, env={**self.env, **env}, cwd=self.home, start_new_session=True,
                                    stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT)

    def run(self, *args, timeout=20):
        return subprocess.run([str(a) for a in args], env=self.env, cwd=self.home, capture_output=True, text=True, timeout=timeout)

    def _start_compositor(self):
        self.spawn("dbus", ["dbus-daemon", f"--config-file={self.dir}/bus.conf", "--nofork", "--nopidfile"])
        wait((self.run_dir / "bus").exists, what="the private D-Bus")
        host = os.path.join(os.environ["XDG_RUNTIME_DIR"], os.environ["WAYLAND_DISPLAY"])
        script = self.dir / "compositor.sh"
        env = " ".join(shlex.quote(f"{k}={v}") for k, v in {**self.env, "WAYLAND_DISPLAY": host}.items())
        script.write_text(f"exec env -i {env} Hyprland --config {self.dir}/hypr.lua > {self.dir}/logs/hyprland.log 2>&1\n")
        # Through the host's compositor, the only way to open its window on a
        # hidden workspace from the start.
        command = f'hl.dsp.exec_cmd("sh {script}", {{ workspace = "special:qa silent" }})'
        reply = subprocess.run(["hyprctl", "dispatch", command], capture_output=True, text=True)
        if reply.stdout.strip() != "ok":
            raise QaError(f"hyprctl dispatch: {reply.stdout.strip() or reply.stderr.strip()}")
        wait(lambda: self.run("hyprctl", "monitors", "-j").stdout.startswith("["), 10, "the nested compositor")
        self.run("hyprctl", "output", "create", "headless", SCREEN)
        wait(lambda: SCREEN in [m["name"] for m in self.monitors()], what="the test screen")
        # Its window is never drawn, so whatever landed there would hang, and
        # focus with it.
        for monitor in self.monitors():
            if monitor["name"] != SCREEN:
                self.run("hyprctl", "eval", f'hl.monitor({{ output = "{monitor["name"]}", disabled = true }})')
        wait(lambda: [m["name"] for m in self.monitors()] == [SCREEN], what="the test screen to be the only one")

    def monitors(self):
        return json.loads(self.run("hyprctl", "monitors", "-j").stdout or "[]")

    def _start_audio(self):
        self.spawn("pipewire", ["pipewire"])
        wait((self.run_dir / "pipewire-0").exists, what="PipeWire")
        self.spawn("wireplumber", ["wireplumber"])
        wait(lambda: "QA Speakers" in self.run("wpctl", "inspect", "@DEFAULT_AUDIO_SINK@").stdout, what="the default audio device")
        self.run("wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "0.4")

    def start_shell(self):
        self.spawn("shell", ["qs"])
        wait(lambda: self.run("qs", "ipc", "call", "ui", "windows").stdout.startswith("["), 15, "the shell")
        problems = [l for l in self.shell_log() if "ReferenceError" in l or "TypeError" in l or "Failed to load" in l]
        for line in problems:
            print("shell:", line, file=sys.stderr)

    def _start_apps(self):
        fakes = QA / "fakes"
        self.spawn("tray", [sys.executable, str(fakes / "tray.py")])
        for player in ("One", "Two"):
            self.spawn(f"player-{player}", [sys.executable, str(fakes / "player.py"), player])
        self.spawn("music", ["pw-cat", "--playback", "--raw", "--volume=0.5", "-P", '{ application.name = "QA Music" media.name = "Silence" }', "/dev/zero"])
        wait(lambda: len(json.loads(self.run("qs", "ipc", "call", "media", "list").stdout or "[]")) == 2, what="the fake players")
        self._wait_tray()

    def _wait_tray(self):
        wait(lambda: json.loads(self.run("qs", "ipc", "call", "tray", "list").stdout or "[]"), what="the fake tray app")

    def restart_shell(self):
        self.run("qs", "kill")
        time.sleep(0.3)
        self.start_shell()
        self._wait_tray()

    # --- Reading it ---------------------------------------------------------

    def shell_log(self):
        path = self.dir / "logs/shell.log"
        return re.sub(r"\x1b\[[0-9;]*m", "", path.read_text()).splitlines() if path.exists() else []

    def calls(self):
        """What the fakes were asked since last time, less the shell's own polling."""
        # Never emptied: a call made meanwhile would be lost.
        with open(self.calls_log) as log:
            log.seek(self._calls_read)
            lines = log.read().splitlines()
            self._calls_read = log.tell()
        polled = ("slideshow [list]", "slideshow [feeds]", "wallpaper [library]", "cliphist [list]")
        return [l for l in lines if not l.startswith(polled)]

    def _logs_tail(self):
        out = []
        for path in sorted((self.dir / "logs").glob("*.log")) if (self.dir / "logs").exists() else []:
            tail = path.read_text(errors="replace").splitlines()[-6:]
            if tail:
                out.append(f"--- {path.name}\n" + "\n".join(tail))
        return "\n".join(out)
