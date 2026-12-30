"""The data an instance starts with: the same every time."""
import json
import struct
import zlib
from pathlib import Path

ICONS = Path("/usr/share")
APPS = {"Calculator": "accessories-calculator", "Files": "system-file-manager", "Mail": "internet-mail",
        "Music": "multimedia-audio-player", "Terminal": "utilities-terminal", "Web Browser": "web-browser",
        "An App With A Really Long Name That Has To Be Cut": "applications-other"}


def png(path, width, height, top, bottom):
    """A vertical gradient."""
    rows = b""
    for y in range(height):
        color = bytes(round(a + (b - a) * y / max(1, height - 1)) for a, b in zip(top, bottom))
        rows += b"\0" + color * width

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def write(root):
    images = root / "images"
    images.mkdir()

    def image(i):
        path = images / f"img{i:02}.png"
        png(path, 320, 180, (i * 8, 120, 255 - i * 8), (40, i * 7, 90))
        return {"path": str(path), "width": 320, "height": 180}

    made = [image(i) for i in range(30)]
    (root / "library.json").write_text(json.dumps({
        "feedDir": str(images / "feed"),
        "folders": [{"name": "rotation", "images": made[:25]}, {"name": "static", "images": made[25:27]}],
        "feeds": [{"name": "walls", "images": []}, {"name": "full", "images": made[27:]}],
    }))
    (root / "sessions.json").write_text(json.dumps([
        {"id": f"s{n}", "feed": feed, "interval_s": 5, "paused": False, "query": "",
         "last_path": made[n]["path"], "created_at": "2026-01-01T00:00:00Z"} for n, feed in ((1, "alpha"), (2, "beta"))]))
    (root / "home/.config/slideshow/feeds.toml").write_text("[feed.alpha]\n[feed.beta]\n")
    # The dirs the fake zoxide ranks.
    for project in ("projects/website", "projects/api"):
        (root / "home" / project).mkdir(parents=True)
    launch = root / "home/.local/bin/agent-launch"
    launch.symlink_to(Path(__file__).resolve().parent.parent / "fakes/bin/agent-launch")

    share = root / "share"
    (share / "applications").mkdir(parents=True)
    for name in ("icons", "mime", "fonts", "glib-2.0"):
        if (ICONS / name).exists():
            (share / name).symlink_to(ICONS / name)
    for name, icon in APPS.items():
        slug = name.lower().replace(" ", "-")
        (share / "applications" / f"{slug}.desktop").write_text(
            f"[Desktop Entry]\nType=Application\nName={name}\nIcon={icon}\nExec=qa-app {slug}\n")
