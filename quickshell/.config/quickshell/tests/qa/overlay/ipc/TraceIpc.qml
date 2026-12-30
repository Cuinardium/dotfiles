import QtQuick
import Quickshell.Io

import qs.services

// Records where everything in a window is on every frame, for qalib/motion.py.
// Only in the test copy of the shell.
Item {
    id: root

    property string window: ""
    property var items: []
    property var ids: new Map()
    property var last: []
    property var frames: []
    property var size: []
    property double startedAt: 0
    property double changedAt: 0

    readonly property var plain: ["QQuickText", "MaterialIcon", "QQuickImage", "QQuickRectangle"]

    function sample(): void {
        const now = Date.now();
        // Closing too, when it no longer counts as shown.
        const marker = UiDriver._windows.find(w => w?.name === root.window && w.Window.window?.visible);
        const changes = [];
        const seen = new Set();
        const size = marker ? [marker.Window.width, marker.Window.height] : [0, 0];
        // Its contents are laid out again, which isn't movement anyone sees.
        const resized = size[0] !== root.size[0] || size[1] !== root.size[1];
        root.size = size;
        if (marker)
            root._walk(UiDriver._rootItem(marker), [], 1, null, seen, changes);
        for (let i = 0; i < root.last.length; i++) {
            if (root.last[i] && !seen.has(i)) {
                root.last[i] = null;
                changes.push([i]);
            }
        }
        if (changes.length > 0)
            root.changedAt = now;
        root.frames.push([now - root.startedAt, changes, resized]);
    }

    function _walk(item: Item, path: var, opacity: real, clip: var, seen: var, changes: var): void {
        if (!item.visible)
            return;
        const alpha = opacity * item.opacity;
        const type = UiDriver._type(item);
        const custom = !type.startsWith("QQuick") && !type.startsWith("Proxy");
        const next = custom ? [...path, type] : path;
        if (custom || root.plain.includes(type)) {
            let id = root.ids.get(item);
            if (id === undefined) {
                id = root.items.length;
                root.ids.set(item, id);
                const text = typeof item.text === "string" ? item.text : "";
                root.items.push({ path: (custom ? next : [...path, type]).slice(-3).join("/"), text: text.slice(0, 40) });
                root.last.push(null);
            }
            seen.add(id);
            const a = item.mapToItem(null, 0, 0);
            const b = item.mapToItem(null, item.width, item.height);
            const now = [a.x, a.y, b.x - a.x, b.y - a.y].map(v => Math.round(v * 10) / 10);
            now.push(Math.round(alpha * 1000) / 1000, root._part(a, b, clip));
            const before = root.last[id];
            if (!before || now.some((v, i) => v !== before[i])) {
                root.last[id] = now;
                changes.push([id, ...now]);
            }
        }
        if (item.clip) {
            const a = item.mapToItem(null, 0, 0);
            const b = item.mapToItem(null, item.width, item.height);
            clip = [Math.max(a.x, clip?.[0] ?? a.x), Math.max(a.y, clip?.[1] ?? a.y), Math.min(b.x, clip?.[2] ?? b.x), Math.min(b.y, clip?.[3] ?? b.y)];
        }
        for (const child of Array.from(item.children))
            root._walk(child, next, alpha, clip, seen, changes);
    }

    // How much of it isn't cut off, in tenths.
    function _part(a: point, b: point, clip: var): real {
        const area = (b.x - a.x) * (b.y - a.y);
        if (!clip || area <= 0)
            return 1;
        const width = Math.min(b.x, clip[2]) - Math.max(a.x, clip[0]);
        const height = Math.min(b.y, clip[3]) - Math.max(a.y, clip[1]);
        return Math.round(Math.max(0, width) * Math.max(0, height) / area * 10) / 10;
    }

    FrameAnimation {
        id: ticker
        onTriggered: root.sample()
    }

    FileView {
        id: file
        blockWrites: true
        printErrors: true
    }

    IpcHandler {
        target: "trace"

        function start(window: string): void {
            root.window = window;
            root.items = [];
            root.ids = new Map();
            root.last = [];
            root.frames = [];
            root.size = [];
            root.startedAt = Date.now();
            root.changedAt = root.startedAt;
            root.sample();
            ticker.restart();
        }
        // Milliseconds since something last changed.
        function idle(): int {
            return Date.now() - root.changedAt;
        }
        function stop(path: string): void {
            ticker.stop();
            file.path = path;
            file.setText(JSON.stringify({ window: root.window, startedAt: root.startedAt, items: root.items, frames: root.frames }));
        }
    }
}
