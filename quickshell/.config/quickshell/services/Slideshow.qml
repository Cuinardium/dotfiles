pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Slideshow feeds and the windows showing them, for the picker.
 *
 * Everything goes through the `slideshow` CLI (~/Repos/slideshow): it is the
 * stable contract (socket discovery, error messages), the daemon's HTTP routes
 * are internal. There is no event stream, so sessions are polled, and only
 * while someone is looking (`watching`, set by the panel) or a start is
 * pending: nothing runs in the background otherwise.
 */
Singleton {
    id: root

    // [{ name, sources, interval_s, mode, crop }]
    property var feeds: []
    // [{ id, pid, feed, query, interval_s, paused, last_item, last_path,
    //    delivered, created_at, … }], oldest first.
    property var sessions: []
    // Feeds started from here whose window hasn't registered yet:
    // [{ feed, query, at }]. Dropped when a session for the feed created after
    // `at` shows up, or after `startTimeoutMs` (`slideshow start`'s own limit).
    property var starting: []
    readonly property int startTimeoutMs: 60000

    readonly property bool loading: feedsProc.running || listProc.running
    property string error: ""

    // Raw JSON of the last successful listing: comparing text avoids a
    // JSON.stringify of the whole array on every poll (and a view rebuild).
    property string _feedsText: ""
    property string _listText: ""

    // The panel holds this while open; the poll only runs then.
    property bool watching: false
    // `sessions` has been listed since the panel opened. Until then it is
    // whatever the last open saw: a window closed meanwhile has had its pool
    // files trimmed, so views hold off on thumbnails until this is true.
    property bool synced: false

    // Video items get an icon instead of a frame (Image can't decode them).
    function isVideo(path: string): bool {
        return /\.(mp4|webm|mkv|mov|gifv)$/i.test(path ?? "");
    }

    function openCount(feed: string): int {
        return root.sessions.filter(s => s.feed === feed).length;
    }

    // feeds: also re-read the feed list (it only changes with feeds.toml, so
    // the poll leaves it alone).
    function refresh(feeds: bool): void {
        if (feeds && !feedsProc.running)
            feedsProc.running = true;
        if (!listProc.running)
            listProc.running = true;
    }

    // opts: { mode, interval, monitor, query, crop }; only the ones set become flags,
    // so the feed's own defaults (and the focused monitor) win otherwise.
    function start(feed: string, opts: var): void {
        const o = opts ?? {};
        const args = ["slideshow", "start", feed];
        if (o.mode)
            args.push("--mode", o.mode);
        if (o.interval > 0)
            args.push("--interval", String(Math.round(o.interval)));
        if (o.monitor)
            args.push("--monitor", o.monitor);
        if (o.query)
            args.push("--q", o.query);
        // Both ways: --no-crop overrides a feed with `crop = true`.
        if (o.crop !== undefined)
            args.push(o.crop ? "--crop" : "--no-crop");
        // `start` blocks for the window's whole life: detached, so it outlives
        // the shell (hot reloads, restarts).
        Quickshell.execDetached(args);
        root.starting = root.starting.concat([{ feed: feed, query: o.query ?? "", at: Date.now() }]);
    }

    // Selects `feed` in the open picker (IPC `slideshow select`).
    signal selectRequested(string feed)

    readonly property var actions: ["next", "back", "pause", "keep", "stop"]

    // action: "next" | "back" | "pause" | "keep" | "stop"
    function control(id: string, action: string): void {
        if (!root.actions.includes(action)) {
            console.warn(`Slideshow: unknown action "${action}"`);
            return;
        }
        // Optimistic: the toggle and the removal show at once; the refresh
        // after the command confirms (or reverts) them.
        if (action === "pause")
            root.sessions = root.sessions.map(s => s.id === id ? Object.assign({}, s, { paused: !s.paused }) : s);
        else if (action === "stop")
            root.sessions = root.sessions.filter(s => s.id !== id);
        root._queue = root._queue.concat([[action, id]]);
        root._runNext();
    }

    // --- internals -----------------------------------------------------------

    // Controls run one at a time, in order: n-n-n is three images.
    property var _queue: []

    function _runNext(): void {
        if (controlProc.running || root._queue.length === 0)
            return;
        const [action, id] = root._queue[0];
        root._queue = root._queue.slice(1);
        controlProc.command = ["slideshow", action, id];
        controlProc.running = true;
    }

    function _pruneStarting(): void {
        const now = Date.now();
        const kept = root.starting.filter(p => now - p.at < root.startTimeoutMs && !root.sessions.some(s => s.feed === p.feed && Date.parse(s.created_at) >= p.at - 2000));
        if (kept.length !== root.starting.length)
            root.starting = kept;
    }

    function _parse(text: string, what: string): var {
        try {
            const v = JSON.parse(text);
            return Array.isArray(v) ? v : null;
        } catch (e) {
            console.warn(`Slideshow: bad ${what} output: ${e}`);
            return null;
        }
    }

    // Also while a start is pending (bounded by startTimeoutMs): otherwise a
    // start made with the picker closed (IPC, ↵ closes it) would leave its
    // "starting…" entry behind until the next open.
    Timer {
        // Each tick forks the Go CLI. 4s halves the forks/min while the panel
        // is open; controls still refresh at 600ms via `settle`.
        interval: 4000
        repeat: true
        running: root.watching || root.starting.length > 0
        triggeredOnStart: true
        onTriggered: root.refresh(false)
    }

    onWatchingChanged: {
        root.synced = false;
        if (root.watching)
            root.refresh(true);
    }

    // The window reacts to a control signal on its own time (next asks the
    // daemon for an image), so the refresh right after the command is often
    // too early; one more shortly after catches it.
    Timer {
        id: settle
        interval: 600
        onTriggered: {
            // Always take this listing: if the control did nothing, it is
            // byte-identical to the last one and the optimistic change would
            // stay.
            root._listText = "";
            root.refresh(false);
        }
    }

    Process {
        id: feedsProc
        command: ["slideshow", "feeds", "--json"]
        stdout: StdioCollector {
            id: feedsOut
        }
        stderr: StdioCollector {
            id: feedsErr
        }
        onExited: exitCode => {
            const list = exitCode === 0 ? root._parse(feedsOut.text, "feeds") : null;
            if (list) {
                // feeds.toml rarely changes: don't rebuild the feed tabs on open.
                if (feedsOut.text !== root._feedsText) {
                    root._feedsText = feedsOut.text;
                    root.feeds = list;
                }
                root.error = "";
            } else {
                root.error = feedsErr.text.trim().replace(/^error: /, "") || qsTr("slideshow feeds failed");
                console.warn("Slideshow: " + root.error);
            }
        }
    }

    Process {
        id: listProc
        command: ["slideshow", "list", "--json"]
        stdout: StdioCollector {
            id: listOut
        }
        onExited: exitCode => {
            const list = exitCode === 0 ? root._parse(listOut.text, "list") : null;
            if (list) {
                // Same data: keep the old array so views don't rebuild.
                if (listOut.text !== root._listText) {
                    root._listText = listOut.text;
                    root.sessions = list;
                }
            } else {
                console.warn("Slideshow: slideshow list --json failed");
            }
            if (root.watching)
                root.synced = true;
            root._pruneStarting();
        }
    }

    Process {
        id: controlProc
        stderr: StdioCollector {
            id: controlErr
        }
        onExited: exitCode => {
            if (exitCode !== 0) {
                root.error = controlErr.text.trim().replace(/^error: /, "") || qsTr("slideshow control failed");
                console.warn(`Slideshow: ${controlProc.command.join(" ")}: ${root.error}`);
            }
            // The immediate refresh is usually too early (the window acts on
            // the signal on its own time); settle at 600ms is enough. One less
            // CLI fork per control.
            settle.restart();
            root._runNext();
        }
    }
}
