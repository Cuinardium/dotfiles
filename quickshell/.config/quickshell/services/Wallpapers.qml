pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import "../util/StableOrder.js" as StableOrder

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
 *
 * The picker only renders and reports what the user did: which sources and
 * images to show (placeholders included), when a fetch may go and how big it
 * is, which seed an apply pins and what a target means are all decided here.
 */
Singleton {
    id: root

    readonly property string confPath: Quickshell.env("HOME") + "/.config/hypr/hyprpaper.conf"

    // { monitorName: imagePath }
    property var monitors: ({})

    // The theme always follows the primary monitor (same rule as the CLI).
    readonly property string primary: MachineConfig.primaryScreen

    // [{ name, images: [{ path, width, height }] }]
    property var folders: []
    // Same shape, oldest image first; one per slideshow feed.
    property var feeds: []
    // Where the feed copies live, as reported by `wallpaper library`: the CLI
    // owns that path, so this never duplicates it. No trailing slash.
    property string feedCache: ""
    property bool libraryLoading: false
    property string _libraryText: ""

    property string error: ""

    // Emitted once per listing that changed anything (folders and feeds are
    // both set by then).
    signal libraryUpdated()

    // --- sources -------------------------------------------------------------

    // Library folders, then feeds, as one list of { key, name, feed, images }.
    // `key` tells them apart: a folder and a feed can share a name.
    readonly property var sources: root.folders.map(f => Object.assign({ feed: false, key: "dir:" + f.name }, f))
        .concat(root.feeds.map(f => Object.assign({ feed: true, key: root.feedKey(f.name) }, f)))

    function feedKey(feed: string): string {
        return "feed:" + feed;
    }

    // The feed a source key is for, or "" for a folder.
    function feedOf(key: string): string {
        return key.startsWith("feed:") ? key.slice(5) : "";
    }

    // A source key's folder or feed name.
    function sourceName(key: string): string {
        return key.slice(key.indexOf(":") + 1);
    }

    // What a source's grid shows: its images, then a placeholder
    // ({ skeleton: i }) for each image a fetch still has on its way. Each
    // arrival takes the first placeholder's place.
    function imagesOf(source: var): var {
        const real = source?.images ?? [];
        const pending = source?.feed ? root.fetchPending(source.name) : 0;
        const skeletons = [];
        for (let i = 0; i < pending; i++)
            skeletons.push({ skeleton: i });
        return real.concat(skeletons);
    }

    // Monitors showing `path` (for the "current" badge).
    function monitorsShowing(path: string): var {
        return Object.keys(root.monitors).filter(m => root.monitors[m] === path);
    }

    function orientationOf(size: var): string {
        return size.height > size.width ? "portrait" : "landscape";
    }

    function isFeedImage(path: string): bool {
        return root.feedCache.length > 0 && path.startsWith(root.feedCache + "/");
    }

    // --- targets -------------------------------------------------------------

    // Where an apply goes: { id: "monitor" | "landscape" | "portrait" | "all",
    // label, icon, monitors: [names] }. `monitors` is informational (fetch
    // sizing, the theme rule); the CLI resolves orientations and "all" itself.

    // The choices for a picker on `screenName`. Orientation entries only when
    // the setup mixes orientations; nothing to choose on a single screen.
    function targetsFor(screenName: string): var {
        const screens = Quickshell.screens;
        const list = [root.targetFor(screenName)];
        if (screens.length < 2)
            return list;
        const by = { landscape: [], portrait: [] };
        for (const s of screens)
            by[root.orientationOf(s)].push(s.name);
        if (by.landscape.length && by.portrait.length) {
            list.push({ id: "landscape", label: qsTr("Landscape"), icon: "crop_landscape", monitors: by.landscape });
            list.push({ id: "portrait", label: qsTr("Portrait"), icon: "crop_portrait", monitors: by.portrait });
        }
        list.push(root.targetFor(""));
        return list;
    }

    // One monitor, or every one for "".
    function targetFor(monitor: string): var {
        if (monitor)
            return { id: "monitor", label: qsTr("This monitor"), icon: "monitor", monitors: [monitor] };
        return { id: "all", label: qsTr("All"), icon: "select_all", monitors: Quickshell.screens.map(s => s.name) };
    }

    // The orientation a target is, or "" when it mixes both.
    function targetOrientation(target: var): string {
        if (target.id === "landscape" || target.id === "portrait")
            return target.id;
        const kinds = new Set(Quickshell.screens
            .filter(s => target.monitors.includes(s.name))
            .map(s => root.orientationOf(s)));
        return kinds.size === 1 ? [...kinds][0] : "";
    }

    // Whether applying to `target` re-themes the desktop.
    function rethemes(target: var): bool {
        return target.id === "all" || target.monitors.includes(root.primary);
    }

    function _targetArgs(target: var): var {
        if (target.id === "monitor")
            return ["--monitor", target.monitors[0]];
        if (target.id === "landscape" || target.id === "portrait")
            return ["--orientation", target.id];
        return ["--all"];
    }

    // --- applying ------------------------------------------------------------

    // seedChoice: the palette candidate picked for `path`, or -1 for none. It
    // is pinned only when it differs from what set-theme would pick now (back
    // to automatic when it is that candidate).
    function apply(path: string, target: var, seedChoice: int): void {
        const args = ["set", path].concat(root._targetArgs(target));
        const seeded = root.seedChanges(path, seedChoice);
        if (seeded) {
            const palette = root.palettes[path];
            args.push("--seed", seedChoice === palette.auto ? "auto" : String(seedChoice));
            // The pin changes what `inspect` reports: fetch it again.
            root._forgetPalette(path);
        }
        root._run({ args: args, path: path, seeded: seeded });
    }

    // On a feed: a fresh image per orientation the target needs, applied.
    function applyFromFeed(feed: string, target: var): void {
        root._run({ args: ["feed", feed].concat(root._targetArgs(target)), refresh: true });
    }

    // folder: a library folder name; the CLI resolves it against the root.
    function random(folder: string, target: var): void {
        root._run({ args: ["random", folder, "--per-orientation"].concat(root._targetArgs(target)) });
    }

    // Copy a feed image into the library's rotation folder.
    function keep(path: string): void {
        root._run({ args: ["keep", path], keep: true, refresh: true });
    }

    readonly property bool busy: worker.running

    // An apply queued while another runs: only the latest one matters, so
    // arrowing through the grid with Enter held never builds a backlog.
    property var _pending: null
    // Keeps queued meanwhile: each copies a file, nothing supersedes one.
    property var _keeps: []

    function _run(job: var): void {
        if (worker.running) {
            if (job.keep)
                root._keeps = root._keeps.concat([job]);
            else
                root._pending = job;
            return;
        }
        root._start(job);
    }

    function _start(job: var): void {
        root.error = "";
        worker.job = job;
        worker.command = ["wallpaper"].concat(job.args);
        worker.running = true;
    }

    // --- palettes ------------------------------------------------------------

    // { path: { chosen, auto, pinned, reason, candidates: [{ index, seed, hue,
    //   usable, primary, secondary, tertiary, surface }] } }
    // from `set-theme inspect --json`, cached for the session. An entry is
    // undefined while set-theme is still answering, null if it failed.
    property var palettes: ({})

    // Whether picking candidate `choice` for `path` changes what an apply
    // does (a pin, or dropping one).
    function seedChanges(path: string, choice: int): bool {
        const palette = root.palettes[path];
        return !!palette && choice >= 0 && choice !== palette.chosen;
    }

    // The picker shows `path`'s palette: asked for once the selection settles
    // (arrowing through the grid shouldn't queue a matugen run per image), and
    // again whenever a pin drops the cached entry.
    function showPalette(path: string): void {
        root._paletteShown = path;
        paletteDelay.restart();
    }

    property string _paletteShown: ""
    // Only the latest request matters (the selection moves faster than
    // matugen answers), so a newer one replaces any queued one.
    property string _paletteWanted: ""

    Timer {
        id: paletteDelay
        interval: 180
        onTriggered: root._requestPalette(root._paletteShown)
    }

    function _requestPalette(path: string): void {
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
        if (path === root._paletteShown)
            paletteDelay.restart();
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

    // --- fetching from feeds -------------------------------------------------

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

    // { feed: { asked, got } } while it fetches.
    property var fetchProgress: ({})

    function fetchPending(feed: string): int {
        const p = root.fetchProgress[feed];
        return p ? Math.max(0, p.asked - p.got) : 0;
    }

    // Share of a running fetch that landed, 0..1 (0 when idle).
    function fetchFraction(feed: string): real {
        const p = root.fetchProgress[feed];
        return p && p.asked > 0 ? p.got / p.asked : 0;
    }

    // How long an automatic fetch waits after one that brought nothing (an
    // error, or a dry pool), so scrolling around the end of a dry feed doesn't
    // hammer the daemon. An explicit fetch never waits.
    readonly property int autoFetchBackoffMs: 20000

    // { feed: ms } of the last fetch that came back empty.
    property var _failedAt: ({})
    // Date.now() isn't reactive: a clock ticks while some feed is waiting.
    property double _now: Date.now()
    readonly property bool _anyBackingOff: Object.values(root._failedAt).some(t => root._now - t < root.autoFetchBackoffMs)

    Timer {
        interval: 1000
        repeat: true
        running: root._anyBackingOff
        onTriggered: root._now = Date.now()
    }

    function backingOff(feed: string): bool {
        return root._now - (root._failedAt[feed] ?? 0) < root.autoFetchBackoffMs;
    }

    // Asks `feed` for about two rows' worth (`columns` per row) of images for
    // `target`'s orientation, split evenly when it mixes both; nothing is
    // applied. `auto`: a trigger the user didn't ask for by name (reaching the
    // end, switching to an empty feed), which waits out a recent empty fetch.
    // One fetch per feed at a time. Returns whether one started.
    function fetchMore(feed: string, target: var, columns: int, auto: bool): bool {
        if (root.isFetching(feed) || (auto && root.backingOff(feed)))
            return false;
        const orientation = root.targetOrientation(target);
        const ratios = orientation ? [orientation] : ["landscape", "portrait"];
        const total = Math.max(4, columns * 2);
        return root._startFetch(feed, ratios, Math.ceil(total / ratios.length));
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

    function _startFetch(feed: string, ratios: var, count: int): bool {
        let command = ["wallpaper", "fetch", feed, "--count", String(count), "--dims"];
        for (const r of ratios)
            command.push("--ratio", r);
        const f = fetcherComponent.createObject(root, { feed: feed, command: command });
        if (!f) {
            console.warn("Wallpapers: could not create a fetcher for " + feed);
            return false;
        }
        root.error = "";
        root._fetchers = Object.assign({}, root._fetchers, { [feed]: f });
        root.fetching = root.fetching.concat([feed]);
        root.fetchProgress = Object.assign({}, root.fetchProgress, { [feed]: { asked: count * ratios.length, got: 0 } });
        f.running = true;
        return true;
    }

    // One image landed ("path\tw\th" from `fetch --dims`): it goes into the
    // feed's listing right away, so the grid shows it without waiting for the
    // rest of the fetch or a re-listing (which later finds the same file).
    function _fetchArrived(feed: string, path: string, width: int, height: int): void {
        const p = root.fetchProgress[feed];
        if (p)
            root.fetchProgress = Object.assign({}, root.fetchProgress, { [feed]: { asked: p.asked, got: p.got + 1 } });
        const image = { path: path, width: width, height: height };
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
        const failed = Object.assign({}, root._failedAt);
        if (got > 0)
            delete failed[feed];
        else
            failed[feed] = Date.now();
        root._now = Date.now();
        root._failedAt = failed;
    }

    // --- library -------------------------------------------------------------

    // A refresh asked for mid-listing runs once more after it: the files that
    // prompted it may have landed after the running listing read the folder.
    property bool _libraryAgain: false

    // The scan forks `find`/`file`/`identify`; skip it when the panel is just
    // reopened. Fetches insert their paths into the model as they arrive, so
    // closing and reopening within this window still shows everything.
    property int _lastLibraryMs: 0
    readonly property int libraryStaleMs: 30000

    // On picker open: re-read unless the last listing is recent, trimming the
    // feed caches first (only then: see the CLI's --prune-feeds).
    function refreshForPicker(): void {
        if (Date.now() - root._lastLibraryMs >= root.libraryStaleMs)
            root._refreshLibrary(true);
    }

    function _refreshLibrary(prune: bool): void {
        if (library.running) {
            root._libraryAgain = true;
            return;
        }
        root.libraryLoading = true;
        library.command = prune ? ["wallpaper", "library", "--prune-feeds"] : ["wallpaper", "library"];
        library.running = true;
    }

    // Listed at startup so the first open only waits on image decodes.
    Component.onCompleted: root._refreshLibrary(false)

    // A re-listing in the order the grid already shows: the CLI lists feed
    // images by mtime, but a fetch appends them as they land (parallel takes
    // finish out of order), so swapping the listing in as is moved images
    // under the selection. Images keep their place; new ones go last. (Tabs
    // follow their key, so the sources themselves can take the new order.)
    function _keepOrder(previous: var, next: var): var {
        const old = new Map(previous.map(s => [s.name, s]));
        return next.map(s => {
            const before = old.get(s.name);
            return before ? Object.assign({}, s, { images: StableOrder.merge(before.images, s.images, img => img.path) }) : s;
        });
    }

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

        // What is running: { args, path?, seeded?, keep?, refresh? }.
        property var job: null

        stderr: StdioCollector {
            id: workerErr
        }

        onExited: (exitCode, exitStatus) => {
            const job = worker.job;
            if (exitCode !== 0) {
                root.error = workerErr.text.trim().split("\n").pop() || `wallpaper exited with ${exitCode}`;
                console.warn("Wallpapers: " + worker.command.join(" ") + ": " + root.error);
            }
            // New files: kept into the library, or fetched by `feed`.
            if (job.refresh)
                root._refreshLibrary(false);
            // A palette fetched while the pin was being written may be stale.
            if (job.seeded)
                root._forgetPalette(job.path);
            if (root._keeps.length) {
                const next = root._keeps[0];
                root._keeps = root._keeps.slice(1);
                root._start(next);
            } else if (root._pending) {
                const next = root._pending;
                root._pending = null;
                root._start(next);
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
            property int got: 0

            // Line by line: the CLI prints each image as soon as it lands.
            stdout: SplitParser {
                onRead: line => {
                    if (fetcher.finished || !line.length)
                        return;
                    const [path, w, h] = line.split("\t");
                    if (!path)
                        return;
                    fetcher.got++;
                    root._fetchArrived(fetcher.feed, path, parseInt(w) || 0, parseInt(h) || 0);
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
                root._fetchDone(fetcher.feed, fetcher.got);
                // The listing reconciles what was inserted line by line (and
                // anything a line was lost for).
                root._refreshLibrary(false);
                fetcher.destroy();
            }
        }
    }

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
                        root.feedCache = (data.feedDir ?? "").replace(/\/+$/, "");
                        root.folders = root._keepOrder(root.folders, data.folders ?? []);
                        root.feeds = root._keepOrder(root.feeds, data.feeds ?? []);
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
                root._refreshLibrary(false);
            }
        }
    }
}
