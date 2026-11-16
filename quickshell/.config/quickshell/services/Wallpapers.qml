pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs

/**
 * Wallpaper library and what is on screen, for the picker.
 *
 * Every change goes through the `wallpaper` CLI (scripts/.local/bin), which is
 * also what the binds use. Feeds are the slideshow daemon's: the CLI takes
 * images from it into ~/.cache/wallpaper/feed/<feed>/ without applying, and
 * the picker lists those like any folder. That cache is emptied at every boot
 * (user-tmpfiles.d + a boot_id check in the CLI): slideshow only leases its
 * pool, so a feed copy is a holding area for `keep`, not state.
 * What is on screen is read back from hyprpaper.conf,
 * the CLI's single source of truth, so applies from a bind show up here too.
 */
Singleton {
    id: root

    readonly property string confPath: Quickshell.env("HOME") + "/.config/hypr/hyprpaper.conf"

    // { monitorName: imagePath }
    property var monitors: ({})

    // The theme always follows the primary monitor (same rule as the CLI).
    readonly property string primary: MachineConfig.primaryScreen
    readonly property string themeSource: root.monitors[root.primary] ?? ""

    // [{ name, images: [{ path, width, height }] }]
    property var folders: []
    // Same shape, newest image first; one per slideshow feed.
    property var feeds: []
    // Where the feed copies live, as reported by `wallpaper library`: the CLI
    // owns that path (tmpfs), so this never duplicates it. No trailing slash.
    property string feedCache: ""
    property bool libraryLoading: false
    property string _libraryText: ""

    readonly property bool busy: worker.running
    // Feeds being fetched into (empty when idle). Separate from `busy`: a cold
    // pool takes 10-20s and shouldn't block applying something else meanwhile.
    // One fetch per feed, but different feeds run side by side: the daemon
    // refills each pool on its own worker, and the CLI's fetch takes no lock.
    property var fetching: []
    // { feed: Process } for the fetches in flight.
    property var _fetchers: ({})

    function isFetching(feed: string): bool {
        return root.fetching.includes(feed);
    }

    // { feed: { asked, got } } while it fetches: the picker shows `asked - got`
    // placeholders and the tab a got/asked count.
    property var fetchProgress: ({})

    function fetchPending(feed: string): int {
        const p = root.fetchProgress[feed];
        return p ? Math.max(0, p.asked - p.got) : 0;
    }

    // Last time a fetch of `feed` came back with nothing (error or a dry
    // pool), so automatic fetches can back off; an explicit one never does.
    property var fetchFailedAt: ({})

    property string error: ""

    // Command queued while another apply runs: only the latest one matters,
    // so arrowing through the grid with Enter held never builds a backlog.
    property var _pending: null

    // Monitors showing `path` (for the "current" badge).
    function monitorsShowing(path: string): var {
        return Object.keys(root.monitors).filter(m => root.monitors[m] === path);
    }

    function isPortrait(image: var): bool {
        return image.height > image.width;
    }

    // A refresh asked for mid-listing runs once more after it: the files that
    // prompted it may have landed after the running listing read the folder.
    property bool _libraryAgain: false

    // The scan forks `find`/`file`/`identify`; skip it when the panel is just
    // reopened. Fetches insert their paths into the model as they arrive, so
    // closing and reopening within this window still shows everything.
    property int _lastLibraryMs: 0
    readonly property int libraryStaleMs: 30000

    function refreshLibraryIfStale(prune: bool): void {
        if (Date.now() - root._lastLibraryMs < root.libraryStaleMs)
            return;
        root.refreshLibrary(prune);
    }

    // prune: trim the feed caches first (only on panel open; see the CLI).
    function refreshLibrary(prune: bool): void {
        if (library.running) {
            root._libraryAgain = true;
            return;
        }
        root.libraryLoading = true;
        library.command = prune ? ["wallpaper", "library", "--prune-feeds"] : ["wallpaper", "library"];
        library.running = true;
    }

    // Emitted once per listing that changed anything (folders and feeds are
    // both set by then).
    signal libraryUpdated()

    // Right before the models change: views snapshot their selection here.
    signal libraryAboutToUpdate()

    // targets: monitor names; empty means every monitor.
    // seed: candidate index to pin, "auto" to drop the pin, or -1/undefined to
    //       leave it as it is.
    function apply(path: string, targets: var, seed: var): void {
        const args = ["set", path].concat(root._targetArgs(targets));
        if (seed === "auto" || (typeof seed === "number" && seed >= 0)) {
            args.push("--seed", String(seed));
            // The pin changes what `inspect` reports: fetch it again.
            root._forgetPalette(path);
        }
        root._run(args);
    }

    // No fetch can outlive this: the daemon is local and the CLI already caps
    // takes at 60s, so anything longer means it is hung, and an unending
    // fetcher would keep its feed marked as fetching forever.
    readonly property int fetchTimeoutMs: 150000

    Timer {
        interval: 5000
        repeat: true
        running: root.fetching.length > 0
        onTriggered: {
            const now = Date.now();
            for (const feed of Object.keys(root._fetchers)) {
                const f = root._fetchers[feed];
                if (now < f.deadline)
                    continue;
                console.warn("Wallpapers: fetch timed out: " + f.command.join(" "));
                root.error = qsTr("Fetch timed out");
                f.running = false;
                f.done(1);
            }
        }
    }

    // --- palettes ------------------------------------------------------------

    // { path: { chosen, auto, pinned, reason, candidates: [{ index, seed, hue,
    //   usable, primary, secondary, tertiary, surface }] } }
    // from `set-theme inspect --json`, cached for the session.
    property var palettes: ({})
    readonly property bool paletteLoading: inspector.running ?? false

    property string _paletteWanted: ""

    // Only the latest request matters (the selection moves faster than
    // matugen answers), so a newer one replaces any queued one.
    function requestPalette(path: string): void {
        if (!path || root.palettes[path] !== undefined)
            return;
        root._paletteWanted = path;
        if (!inspector.running)
            root._inspectNext();
    }

    function _inspectNext(): void {
        const path = root._paletteWanted;
        root._paletteWanted = "";
        if (!path || root.palettes[path] !== undefined)
            return;
        inspector.path = path;
        inspector.command = ["set-theme", "inspect", path, "--json"];
        inspector.running = true;
    }

    function _forgetPalette(path: string): void {
        const copy = Object.assign({}, root.palettes);
        delete copy[path];
        root.palettes = copy;
    }

    Process {
        id: inspector

        property string path: ""

        stdout: StdioCollector {
            id: inspectorOut
        }

        onExited: (exitCode, exitStatus) => {
            const copy = Object.assign({}, root.palettes);
            if (exitCode === 0) {
                try {
                    copy[inspector.path] = JSON.parse(inspectorOut.text);
                } catch (e) {
                    console.warn("Wallpapers: bad inspect output for " + inspector.path + ": " + e);
                    copy[inspector.path] = null;
                }
            } else {
                // null = tried and failed; don't retry it on every selection.
                console.warn("Wallpapers: set-theme inspect failed for " + inspector.path);
                copy[inspector.path] = null;
            }
            root.palettes = copy;
            root._inspectNext();
        }
    }

    // folder: a library folder name; the CLI resolves it against the root.
    function isFeedImage(path: string): bool {
        return root.feedCache.length > 0 && path.startsWith(root.feedCache + "/");
    }

    // Takes `count` images per ratio from the feed, without applying them.
    // One fetch per feed: a second request for a feed already fetching is
    // dropped (the trigger that fired it will fire again once the grid grows).
    // Other feeds fetch in parallel.
    function fetch(feed: string, ratios: var, count: int): void {
        if (!root.isFetching(feed))
            root._startFetch(feed, ratios, count);
    }

    function _startFetch(feed: string, ratios: var, count: int): void {
        let command = ["wallpaper", "fetch", feed, "--count", String(count), "--dims"];
        for (const r of ratios)
            command.push("--ratio", r);
        const f = fetcherComponent.createObject(root, { feed: feed, command: command });
        if (!f) {
            console.warn("Wallpapers: could not create a fetcher for " + feed);
            return;
        }
        root.error = "";
        root._fetchers = Object.assign({}, root._fetchers, { [feed]: f });
        root.fetching = root.fetching.concat([feed]);
        root.fetchProgress = Object.assign({}, root.fetchProgress, { [feed]: { asked: count * ratios.length, got: 0 } });
        f.running = true;
    }

    // One image landed ("path\tw\th" from `fetch --dims`): it goes into the
    // feed's listing right away, so the grid shows it without waiting for the
    // rest of the fetch or a re-listing (which later finds the same file).
    function _fetchArrived(feed: string, line: string): void {
        const [path, w, h] = line.split("\t");
        if (!path)
            return;
        const p = root.fetchProgress[feed];
        if (p)
            root.fetchProgress = Object.assign({}, root.fetchProgress, { [feed]: { asked: p.asked, got: p.got + 1 } });
        const image = { path: path, width: parseInt(w) || 0, height: parseInt(h) || 0 };
        const feeds = root.feeds.slice();
        const i = feeds.findIndex(f => f.name === feed);
        if (i < 0) {
            feeds.push({ name: feed, images: [image] });
        } else {
            if (feeds[i].images.some(img => img.path === path))
                return;
            // Listings read oldest→newest: a new image goes last.
            feeds[i] = Object.assign({}, feeds[i], { images: feeds[i].images.concat([image]) });
        }
        root.feeds = feeds;
    }

    function _fetchDone(feed: string, got: int): void {
        const copy = Object.assign({}, root._fetchers);
        delete copy[feed];
        root._fetchers = copy;
        root.fetching = root.fetching.filter(f => f !== feed);
        const progress = Object.assign({}, root.fetchProgress);
        delete progress[feed];
        root.fetchProgress = progress;
        const failed = Object.assign({}, root.fetchFailedAt);
        if (got > 0)
            delete failed[feed];
        else
            failed[feed] = Date.now();
        root.fetchFailedAt = failed;
    }

    // Fetch one per orientation the targets need, and apply it.
    function applyFromFeed(feed: string, targets: var): void {
        root._run(["feed", feed].concat(root._targetArgs(targets)));
    }

    // Copy a feed image into the library's rotation folder.
    function keep(path: string): void {
        root._run(["keep", path]);
    }

    function random(folder: string, targets: var): void {
        root._run(["random", folder, "--per-orientation"].concat(root._targetArgs(targets)));
    }

    function _targetArgs(targets: var): var {
        const args = [];
        for (const m of targets ?? [])
            args.push("--monitor", m);
        return args;
    }

    function _run(args: var): void {
        const command = ["wallpaper"].concat(args);
        if (worker.running) {
            root._pending = command;
            return;
        }
        root.error = "";
        worker.command = command;
        worker.running = true;
    }

    // Listed at startup so the first open only waits on image decodes.
    Component.onCompleted: root.refreshLibrary(false)

    // hyprpaper.conf blocks: wallpaper { monitor = X  path = Y  ... }
    function _parseConf(text: string): var {
        const result = {};
        const blocks = text.match(/wallpaper\s*\{[^}]*\}/g) ?? [];
        for (const block of blocks) {
            const monitor = block.match(/^\s*monitor\s*=\s*(.*?)\s*$/m);
            const path = block.match(/^\s*path\s*=\s*(.*?)\s*$/m);
            if (monitor && path)
                result[monitor[1]] = path[1];
        }
        return result;
    }

    FileView {
        id: conf
        path: root.confPath
        watchChanges: true
        // The CLI replaces the file (write + rename), which drops the watch on
        // the old inode; reloading re-arms it on the new one.
        onFileChanged: reload()
        onLoaded: root.monitors = root._parseConf(conf.text())
    }

    Process {
        id: worker

        stderr: StdioCollector {
            id: workerErr
        }

        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                root.error = workerErr.text.trim().split("\n").pop() || `wallpaper exited with ${exitCode}`;
                console.warn("Wallpapers: " + worker.command.join(" ") + ": " + root.error);
            }
            // New files: kept into the library, or fetched by `feed`.
            if (["keep", "feed"].includes(worker.command[1]))
                root.refreshLibrary(false);
            // A palette fetched while the pin was being written may be stale.
            if (worker.command.includes("--seed"))
                root._forgetPalette(worker.command[2]);
            if (root._pending) {
                worker.command = root._pending;
                root._pending = null;
                worker.running = true;
            }
        }
    }

    // One per fetch in flight (see _startFetch); destroyed once it is done.
    Component {
        id: fetcherComponent

        Process {
            id: fetcher

            property string feed: ""
            property double deadline: 0
            // A timed-out fetch is killed and finished by the timer; the exit
            // that follows the kill must not finish it again.
            property bool finished: false
            property var paths: []

            // Line by line: the CLI prints each image as soon as it lands.
            stdout: SplitParser {
                onRead: line => {
                    if (fetcher.finished || !line.length)
                        return;
                    fetcher.paths = fetcher.paths.concat([line.split("\t")[0]]);
                    root._fetchArrived(fetcher.feed, line);
                }
            }
            stderr: StdioCollector {
                id: fetcherErr
            }

            onRunningChanged: if (running) deadline = Date.now() + root.fetchTimeoutMs

            onExited: (exitCode, exitStatus) => fetcher.done(exitCode)

            function done(exitCode: int): void {
                if (fetcher.finished)
                    return;
                fetcher.finished = true;
                if (exitCode !== 0) {
                    const text = fetcherErr.text.trim();
                    if (text.length)
                        root.error = text.split("\n").pop();
                }
                root._fetchDone(fetcher.feed, fetcher.paths.length);
                root.fetched(fetcher.feed, fetcher.paths);
                // The listing reconciles what was inserted line by line (and
                // anything a line was lost for).
                root.refreshLibrary(false);
                fetcher.destroy();
            }
        }
    }

    // After a fetch: the new image paths (possibly fewer than asked, or none).
    signal fetched(string feed, var paths)

    Process {
        id: library
        command: ["wallpaper", "library"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    // Re-read on every open: only swap the model when something
                    // actually changed, or every open would rebuild the grid.
                    if (this.text !== root._libraryText) {
                        root._libraryText = this.text;
                        const data = JSON.parse(this.text);
                        root.libraryAboutToUpdate();
                        root.feedCache = (data.feedDir ?? "").replace(/\/+$/, "");
                        root.folders = data.folders;
                        root.feeds = data.feeds ?? [];
                        root.libraryUpdated();
                    }
                } catch (e) {
                    console.warn("Wallpapers: bad library output: " + e);
                }
                root._lastLibraryMs = Date.now();
                root.libraryLoading = false;
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                console.warn("Wallpapers: `wallpaper library` exited with " + exitCode);
                root.libraryLoading = false;
            }
            if (root._libraryAgain) {
                root._libraryAgain = false;
                root.refreshLibrary(false);
            }
        }
    }
}
