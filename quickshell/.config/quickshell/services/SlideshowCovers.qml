pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

import qs.services

/**
 * One small cover per slideshow feed, for the picker's cards: the last image
 * seen in one of its windows. The daemon trims its pool as soon as a window
 * closes, so a cover is a thumbnail of our own.
 *
 * Only feeds declared in feeds.toml get one. The daemon can also serve feeds
 * that aren't in that file; those are private: nothing of theirs is written to
 * disk. If the file can't be read, no feed is public.
 */
Singleton {
    id: root

    readonly property string dir: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/slideshow-covers"

    property var publicFeeds: []

    function isPrivate(feed: string): bool {
        return !root.publicFeeds.includes(feed);
    }
    // Hidden by the user, from the picker.
    function isHidden(feed: string): bool {
        return state.hidden.includes(feed);
    }

    // "" when there is nothing to show. The query only busts the image cache.
    function urlFor(feed: string): string {
        const stamp = state.covers[feed];
        if (!stamp || root.isPrivate(feed) || root.isHidden(feed))
            return "";
        return `file://${root.dir}/${encodeURIComponent(root._fileName(feed))}?${stamp}`;
    }

    // Hiding also deletes the image: hidden means not kept either.
    function toggleHidden(feed: string): void {
        if (root.isPrivate(feed))
            return;
        if (root.isHidden(feed)) {
            state.hidden = state.hidden.filter(f => f !== feed);
            root._sync();
            return;
        }
        state.hidden = state.hidden.concat([feed]);
        root._drop(feed);
    }

    // --- internals -----------------------------------------------------------

    function _fileName(feed: string): string {
        return encodeURIComponent(feed) + ".jpg";
    }

    function _drop(feed: string): void {
        const covers = Object.assign({}, state.covers);
        delete covers[feed];
        state.covers = covers;
        const taken = Object.assign({}, root._taken);
        delete taken[feed];
        root._taken = taken;
        Quickshell.execDetached(["rm", "-f", "--", `${root.dir}/${root._fileName(feed)}`]);
    }

    // { feed: path } of the image each cover was last made from (or tried).
    property var _taken: ({})
    property string _making: ""

    function _wants(feed: string): bool {
        return !root.isPrivate(feed) && !root.isHidden(feed);
    }

    function _sync(): void {
        if (thumb.running)
            return;
        const s = Slideshow.sessions.find(s => s.last_path && !Slideshow.isVideo(s.last_path)
            && root._wants(s.feed)
            // Two windows on one feed must not take turns forever.
            && !Slideshow.sessions.some(o => o.feed === s.feed && o.last_path === root._taken[s.feed]));
        if (!s)
            return;
        root._taken = Object.assign({}, root._taken, { [s.feed]: s.last_path });
        root._making = s.feed;
        thumb.command = ["sh", "-c",
            'mkdir -p -m 700 "$1" && magick "$2[0]" -auto-orient -thumbnail "360x520^" -gravity center -extent 360x520 -quality 85 "$1/.tmp.jpg" && mv -f "$1/.tmp.jpg" "$1/$3"',
            "sh", root.dir, s.last_path, root._fileName(s.feed)];
        thumb.running = true;
    }

    Process {
        id: thumb
        onExited: exitCode => {
            const feed = root._making;
            root._making = "";
            // Hidden while it was being made.
            if (!root._wants(feed))
                root._drop(feed);
            else if (exitCode === 0)
                state.covers = Object.assign({}, state.covers, { [feed]: Date.now() });
            Qt.callLater(root._sync);
        }
    }

    Connections {
        target: Slideshow
        function onSessionsChanged() {
            root._sync();
        }
        // Sessions are only polled while the picker is up, and opening a feed
        // closes it: keep listing until a feed without a cover shows its
        // first image.
        function onStartingChanged() {
            const feed = Slideshow.starting.find(p => root._wants(p.feed) && !state.covers[p.feed])?.feed;
            if (feed) {
                root._waitingFor = feed;
                root._waitUntil = Date.now() + Slideshow.startTimeoutMs;
            }
        }
    }

    property string _waitingFor: ""
    property real _waitUntil: 0

    Timer {
        interval: 4000
        repeat: true
        running: root._waitingFor !== ""
        onTriggered: {
            if (state.covers[root._waitingFor] || Date.now() > root._waitUntil)
                root._waitingFor = "";
            else
                Slideshow.refresh(false);
        }
    }

    FileView {
        id: feedsFile
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/slideshow/feeds.toml"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const names = [];
            for (const line of feedsFile.text().split("\n")) {
                const m = line.match(/^\s*\[feed\.([^\]]+)\]/);
                if (m)
                    names.push(m[1].trim().replace(/^"(.*)"$/, "$1"));
            }
            root.publicFeeds = names;
            root._sync();
        }
        onLoadFailed: root.publicFeeds = []
    }

    // State, not cache: clearing the cache must not bring a hidden cover back.
    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/slideshow-picker.json"
        printErrors: false
        blockLoading: true
        onAdapterUpdated: writeAdapter()

        JsonAdapter {
            id: state
            // feed -> when its cover was made
            property var covers: ({})
            property var hidden: []
        }
    }
}
