"""Pictures and recordings of a running instance."""
import json
import os
import subprocess
import tempfile
import time
from pathlib import Path

from . import motion
from .instance import QA, QaError, wait

OUT = QA / "out"
FPS = 60
MARGIN = 12


class Live:
    """The real desktop, with as much of an Instance as captures need."""

    def __init__(self):
        self._folder = tempfile.TemporaryDirectory(prefix="qs-live-")
        self.dir = Path(self._folder.name)
        (self.dir / "logs").mkdir()
        if call(self, "polkit", "state")["active"]:
            raise QaError("not while a password is being asked for")

    def run(self, *args):
        return subprocess.run([str(a) for a in args], capture_output=True, text=True, timeout=20)

    def spawn(self, name, args):
        with open(self.dir / "logs" / f"{name}.log", "w") as log:
            return subprocess.Popen(args, env=os.environ, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT)

    def monitors(self):
        return json.loads(self.run("hyprctl", "monitors", "-j").stdout)


def out_path(name, suffix):
    OUT.mkdir(exist_ok=True)
    path = Path(name).with_suffix(suffix) if "/" in name else OUT / f"{name}{suffix}"
    path.parent.mkdir(parents=True, exist_ok=True)
    return path


def call(instance, *args):
    reply = instance.run("qs", "ipc", "call", *args).stdout.strip()
    try:
        return json.loads(reply)
    except ValueError:
        return reply


def state_of(instance, window):
    known = next((w for w in call(instance, "ui", "windows") if w["name"] == window), None)
    if not known:
        raise QaError(f'no window "{window}"')
    return known


def window_rect(instance, window):
    """(x, y, w, h) on the desktop, or None: popups aren't layers, and Hyprland
    doesn't say where they are."""
    known = state_of(instance, window)
    if not known["visible"]:
        return None
    screens = json.loads(instance.run("hyprctl", "layers", "-j").stdout)
    for layers in screens.get(known["screen"], {"levels": {}})["levels"].values():
        for layer in layers:
            if (layer["w"], layer["h"]) == (known["width"], known["height"]):
                return layer["x"], layer["y"], layer["w"], layer["h"]
    return None


def monitor_of(instance, window):
    """The monitor a window is on, or will be."""
    name = state_of(instance, window)["screen"] if window else ""
    monitors = instance.monitors()
    return next((m for m in monitors if m["name"] == name), None) or next(m for m in monitors if m["focused"])


def monitor_rect(monitor):
    width, height = monitor["width"] / monitor["scale"], monitor["height"] / monitor["scale"]
    if monitor["transform"] % 2:
        width, height = height, width
    return monitor["x"], monitor["y"], int(width), int(height)


def around(rects, screen, margin=MARGIN):
    x = max(screen[0], min(r[0] for r in rects) - margin)
    y = max(screen[1], min(r[1] for r in rects) - margin)
    right = min(screen[0] + screen[2], max(r[0] + r[2] for r in rects) + margin)
    bottom = min(screen[1] + screen[3], max(r[1] + r[3] for r in rects) + margin)
    # Even, which video needs.
    return int(x), int(y), int(right - x) // 2 * 2, int(bottom - y) // 2 * 2


def shot(instance, window="", element="", name="shot"):
    """A picture of the screen, of a window or of one element."""
    path = out_path(name, ".png")
    monitor = monitor_of(instance, window)
    region = []
    if window:
        rect = window_rect(instance, window)
        if not state_of(instance, window)["visible"]:
            raise QaError(f'"{window}" is not on screen')
        if element:
            tree = call(instance, "ui", "tree", window)
            hits = [e for e in tree.get("elements", []) if element in (e["id"], e["label"])]
            if len(hits) != 1:
                raise QaError(f'{len(hits)} elements in "{window}" are "{element}"')
            if rect:
                e = hits[0]
                rect = rect[0] + e["x"], rect[1] + e["y"], e["width"], e["height"]
        if rect:
            x, y, w, h = around([rect], monitor_rect(monitor))
            region = ["-g", f"{x},{y} {w}x{h}"]
    result = instance.run("grim", *(region or ["-o", monitor["name"]]), path)
    if result.returncode:
        raise QaError(f"grim: {result.stderr.strip()}")
    return path


def record(instance, window, actions, name="record", limit=6.0, still=0.35):
    """Films `window` while `actions` (lists of `qs ipc call` words) run, until
    nothing has moved for `still` seconds. Returns the report."""
    video = out_path(name, ".mkv")
    trace = instance.dir / "trace.json"
    trace.unlink(missing_ok=True)
    # Only the test copy of the shell can tell how things moved.
    tracing = not isinstance(instance, Live)
    monitor = monitor_of(instance, window)
    screen = monitor_rect(monitor)
    before = window_rect(instance, window)
    log = instance.dir / "logs/recorder.log"
    recorder = instance.spawn("recorder", ["wf-recorder", "-y", "-D", "-r", str(FPS), "-o", monitor["name"], "-c", "libx264rgb", "-p", "crf=0", "-p", "preset=ultrafast",
                                           "-f", str(instance.dir / "screen.mkv")])
    try:
        wait(lambda: "Output #0" in log.read_text(errors="replace"), what="the recorder")
        time.sleep(0.25)
        if tracing:
            call(instance, "trace", "start", window)
        time.sleep(0.05)
        after = None
        for words in actions:
            reply = call(instance, *words)
            if isinstance(reply, dict) and reply.get("ok") is False:
                raise QaError(f"{' '.join(words)}: {reply['error']}")
            after = after or window_rect(instance, window)
        end = time.monotonic() + (limit if tracing else 1.5)
        time.sleep(0.1)
        while time.monotonic() < end and not (tracing and int(call(instance, "trace", "idle") or 0) >= still * 1000):
            after = window_rect(instance, window) or after
            time.sleep(0.03)
    finally:
        if tracing:
            call(instance, "trace", "stop", str(trace))
        recorder.send_signal(2)
        recorder.wait(10)
    rects = [r for r in (before, after) if r and r[2] and r[3]]
    traced = json.loads(trace.read_text()) if tracing else None
    if rects:
        x, y, w, h = around([motion.bounds(traced, r) for r in rects] if traced else rects, screen)
        x, y = x - screen[0], y - screen[1]
    else:
        x, y, w, h = changed_part(instance.dir / "screen.mkv", screen)
    scale = monitor["scale"]
    ffmpeg("-i", instance.dir / "screen.mkv", "-vf", "crop=" + ":".join(str(int(v * scale)) for v in (w, h, x, y)), "-c:v", "libx264rgb", "-crf", "0", "-preset", "veryfast", video)
    report = motion.analyse(traced) if traced else {"window": window, "problems": []}
    report["video"] = str(video)
    frames = small_frames(video)
    pixels = motion.analyse_pixels(frames, FPS)
    report["problems"] += pixels.pop("problems")
    report["pixels"] = pixels
    if pixels["frames"]:
        report["sheet"] = str(sheet(video, frames, pixels["first"], pixels["last"], out_path(name, ".png"), w, h))
    out_path(name, ".json").write_text(json.dumps(report, indent=1))
    return report


def ffmpeg(*args, **kwargs):
    result = subprocess.run(["ffmpeg", "-v", "error", "-y", *map(str, args)], capture_output=True, **kwargs)
    if result.returncode:
        raise QaError(f"ffmpeg: {result.stderr.decode().strip()}")
    return result.stdout


def changed_part(video, screen):
    """Where the picture was ever different from its first frame."""
    step = 24
    size = screen[2] // step, screen[3] // step
    first, *rest = small_frames(video, size)
    spots = {i for frame in rest for i, (a, b) in enumerate(zip(first, frame)) if a != b}
    if not spots:
        return 0, 0, screen[2], screen[3]
    xs, ys = [i % size[0] for i in spots], [i // size[0] for i in spots]
    box = min(xs) * step, min(ys) * step, (max(xs) - min(xs) + 1) * step, (max(ys) - min(ys) + 1) * step
    return around([box], (0, 0, screen[2], screen[3]))


def small_frames(video, size=(48, 48)):
    """Every frame as grey thumbnails, enough to tell what changed."""
    raw = ffmpeg("-i", video, "-vf", f"scale={size[0]}:{size[1]}:flags=area,format=gray", "-f", "rawvideo", "-")
    step = size[0] * size[1]
    return [raw[i:i + step] for i in range(0, len(raw), step)]


def sheet(video, frames, first, last, path, width, height, most=24):
    """One picture with the frames from `first` to `last` side by side, each
    with its time since the first change; 0 ms is the last one before it.
    Those that look like the one before them are left out."""
    first = max(0, first - 1)
    picks = [first]
    step = max(1, -(-(last - first) // most))
    for n in range(first + 1, last, step):
        if motion.gap(frames[picks[-1]], frames[n]) > 0.3:
            picks.append(n)
    picks.append(last)
    columns = max(1, min(len(picks), round((len(picks) * 1.6 * height / width) ** 0.5)))
    cell = min(width, 1900 // columns)
    chosen = "+".join(f"eq(n\\,{n})" for n in picks)
    folder = path.with_suffix(".frames")
    folder.mkdir(exist_ok=True)
    try:
        ffmpeg("-i", video, "-vf", f"select='{chosen}',scale={cell}:-1:flags=lanczos", "-fps_mode", "passthrough", folder / "%03d.png")
        # Without one named, montage may find none at all.
        font = subprocess.run(["fc-match", "-f", "%{file}", "monospace"], capture_output=True, text=True).stdout
        args = ["magick", "montage", "-font", font, "-background", "#111", "-fill", "#ddd", "-pointsize", "14"]
        for n, file in zip(picks, sorted(folder.glob("*.png"))):
            args += ["-label", f"{round((n - first) * 1000 / FPS)} ms", str(file)]
        result = subprocess.run([*args, "-tile", f"{columns}x", "-geometry", "+3+3", str(path)], capture_output=True, text=True)
        if result.returncode:
            raise QaError(f"montage: {result.stderr.strip()}")
    finally:
        for file in folder.glob("*"):
            file.unlink()
        folder.rmdir()
    return path


def diff(a, b, name="diff"):
    """Paints what differs between two pictures. Returns (path, pixels)."""
    path = out_path(name, ".png")
    result = subprocess.run(["magick", "compare", "-metric", "AE", "-fuzz", "2%", str(a), str(b), str(path)], capture_output=True, text=True)
    if result.returncode > 1:
        raise QaError(f"compare: {result.stderr.strip()}")
    return path, int(float(result.stderr.split()[0]))
