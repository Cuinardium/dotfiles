"""Finds what looks wrong in how things moved.

A trace is what overlay/ipc/TraceIpc.qml records: `items` and, per frame,
[ms, [[item, x, y, width, height, opacity, uncut part], ...]] with only what changed
([item] alone: it stopped being shown), and whether the window changed size.
"""

JUMP = 24          # px in one frame, out of nowhere
FLICKER = 0.25     # opacity going one way and back
SLOW_FRAME = 34    # ms between frames: two or more were missed
FLASH = 6          # mean grey levels, for one that comes and goes


def bounds(trace, window):
    """The part of a window (x, y, w, h on screen) that ever had something in it."""
    boxes = [v for _, changes, _ in trace["frames"] for _, *v in changes if v and v[4] > 0 and v[2] > 0 and v[3] > 0]
    if not boxes:
        return window
    x, y = max(0, min(b[0] for b in boxes)), max(0, min(b[1] for b in boxes))
    right, bottom = min(window[2], max(b[0] + b[2] for b in boxes)), min(window[3], max(b[1] + b[3] for b in boxes))
    return window[0] + x, window[1] + y, right - x, bottom - y


def gap(a, b):
    """How different two thumbnails are, in mean grey levels."""
    return sum(abs(x - y) for x, y in zip(a, b)) / len(a)


def series(trace):
    """item -> [(frame, ms, [x, y, w, h, opacity, uncut] or None)], where it changed."""
    out = {}
    for n, (ms, changes, _) in enumerate(trace["frames"]):
        for item, *now in changes:
            out.setdefault(item, []).append((n, ms, now or None))
    return out


def analyse(trace):
    items, frames = trace["items"], trace["frames"]
    problems, moves = [], []
    # The window's own coming and going isn't its contents jumping.
    jumps, cuts = {}, {}
    for item, changes in series(trace).items():
        name = items[item]["path"] + (f' "{items[item]["text"]}"' if items[item]["text"] else "")
        shown = [(n, ms, v) for n, ms, v in changes if v]
        if len(shown) >= 2:
            spans = [v for v in zip(*(v for _, _, v in shown))]
            what = [label for label, values in zip(("x", "y", "width", "height", "opacity"), spans) if max(values) - min(values) > (0.01 if label == "opacity" else 0.5)]
            if what:
                moves.append({"item": name, "what": what, "from": shown[0][2], "to": shown[-1][2],
                              "start": round(shown[0][1]), "end": round(shown[-1][1])})
        for axis, label in enumerate(("x", "y", "width", "height")):
            for at in _jumps(changes, axis):
                n, ms, by = at
                # The window got its size, so everything found its place.
                if any(resized for _, _, resized in frames[max(0, n - 1):n + 2]):
                    continue
                jumps.setdefault((n, label, by), []).append((name, ms))
        cut = _cut(changes)
        if cut:
            cuts.setdefault(cut, []).append(name)
        problems += [{"kind": "flicker", "ms": ms, "item": name, "detail": detail} for ms, detail in _flickers(changes)]
    # Whatever carries others makes them all jump by the same: said once.
    for (n, label, by), hits in sorted(jumps.items()):
        problems.append({"kind": "jump", "ms": hits[0][1], "item": hits[0][0], "detail": f"{label} by {by:g} px in one frame"
                         + (f", and {len(hits) - 1} more with it" if len(hits) > 1 else "")})
    for (ms, detail), names in sorted(cuts.items()):
        problems.append({"kind": "cut off", "ms": ms, "item": names[-1], "detail": detail
                         + (f", and {len(names) - 1} more with it" if len(names) > 1 else "")})
    active = [ms for ms, changes, _ in frames if changes]
    for (a, *_), (b, *_) in zip(frames, frames[1:]):
        if b - a >= SLOW_FRAME and active and active[0] < b <= active[-1]:
            problems.append({"kind": "slow frame", "ms": b, "item": "", "detail": f"{b - a} ms since the last one"})
    return {"window": trace["window"], "duration": (active[-1] - active[1]) if len(active) > 1 else 0,
            "problems": problems, "moves": sorted(moves, key=lambda m: m["start"])}


def _jumps(changes, axis):
    """Steps far bigger than the ones around them, while visible."""
    steps = []
    for (n0, _, a), (n1, ms, b) in zip(changes, changes[1:]):
        if a and b and min(a[4], b[4]) > 0.05:
            # Still for a while first: the step is its own neighbourhood.
            steps.append((n1, ms, b[axis] - a[axis], n1 - n0))
    out = []
    for i, (n, ms, step, _) in enumerate(steps):
        if abs(step) < JUMP:
            continue
        around = [abs(s[2]) for s in steps[max(0, i - 2):i] + steps[i + 1:i + 3] if abs(s[0] - n) <= 4]
        if not around or max(around) < abs(step) / 4:
            out.append((n, ms, round(step, 1)))
    return out


def _cut(changes, least=50):
    """Whole before and after, but partly or fully outside its clip meanwhile."""
    points = [(ms, v[5]) for _, ms, v in changes if v and v[4] > 0.05]
    if len(points) < 3 or points[0][1] < 1 or points[-1][1] < 1:
        return None
    low = [ms for ms, part in points if part <= 0.5]
    if not low or low[-1] - low[0] < least:
        return None
    return low[0], f"for {low[-1] - low[0]} ms"


def _flickers(changes, within=250):
    """Opacity that turns back on itself shortly after."""
    points = [(ms, v[4] if v else 0) for _, ms, v in changes]
    turns = []
    for i, (ms, value) in enumerate(points):
        while len(turns) >= 2 and (turns[-1][1] - turns[-2][1]) * (value - turns[-1][1]) >= 0:
            turns.pop()
        turns.append((ms, value))
    out = []
    for (_, a), (t1, b), (t2, c) in zip(turns, turns[1:], turns[2:]):
        if min(abs(a - b), abs(c - b)) >= FLICKER and t2 - t1 <= within:
            out.append((t1, f"opacity {a:.2f}, {b:.2f}, {c:.2f}"))
    return out


def analyse_pixels(frames, fps):
    """The same from the picture itself, for what no item's geometry tells."""
    steps = [gap(a, b) for a, b in zip(frames, frames[1:])]
    changed = [i + 1 for i, s in enumerate(steps) if s > 0]
    if not changed:
        return {"frames": 0, "first": 0, "last": 0, "problems": []}
    first, last = changed[0], changed[-1]
    problems = []
    for i in range(first, last):
        there, back = steps[i - 1], steps[i]
        if min(there, back) > FLASH and gap(frames[i - 1], frames[i + 1]) < min(there, back) / 4:
            problems.append({"kind": "flash", "ms": round((i - first) * 1000 / fps), "item": "", "detail": "one frame unlike the ones around it"})
    return {"frames": last - first + 1, "first": first, "last": last, "problems": problems}
