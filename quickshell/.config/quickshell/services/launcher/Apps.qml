pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

import "FuzzyMatch.js" as Fuzzy

// Desktop apps for the launcher: fuzzy search ranked with frecency.
Singleton {
    id: root

    // Searchable fields per app, lowercased once per DesktopEntries change
    // instead of on every keystroke.
    property var index: []

    // Bumped when the index or the history changes, so Launcher re-queries.
    property int revision: 0

    // A name hit should beat the same hit in a keyword or category.
    readonly property var fieldWeights: ({
            name: 1.0,
            genericName: 0.6,
            keywords: 0.5,
            command: 0.5,
            categories: 0.3
        })
    // Frecency is added on a log scale so a heavily used app gets a nudge
    // worth a couple of matched characters, not enough to outrank a clearly
    // better match.
    readonly property real frecencyWeight: 8
    // Among equal matches, shorter names are closer to what was typed.
    readonly property real lengthPenalty: 0.05
    readonly property int emptyQueryTop: 8

    readonly property int pruneMaxAgeDays: 90
    readonly property int pruneMaxEntries: 200
    property bool pruned: false

    FileView {
        id: cacheFile
        path: Quickshell.env("HOME") + "/.cache/launcher-frecency.json"

        watchChanges: false
        onFileChanged: reload()

        // Automatically save to disk when the adapter's properties change
        onAdapterUpdated: writeAdapter()

        JsonAdapter {
            id: frecencyData
            // { "<desktop id>": { launches, lastLaunch } }
            property var history: ({})
        }

        onLoaded: {
            root.revision++;
            pruneTimer.restart();
        }

        onLoadFailed: error => {
            root.ensureFileExists();
        }
    }

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            root.rebuildIndex();
            if (!root.pruned)
                pruneTimer.restart();
        }
    }

    // DesktopEntries fills in over several rescans at startup; pruning while
    // it is still partial would drop the history of apps not scanned yet.
    // Wait until it has been quiet for a while, and prune once per session.
    Timer {
        id: pruneTimer
        interval: 10000
        onTriggered: root.pruneHistory()
    }

    Component.onCompleted: rebuildIndex()

    // --- Public API ---

    // Rows for the launcher (see Launcher.qml for the shape), best first.
    function search(text: string): var {
        const terms = Fuzzy.terms(text);
        if (terms.length === 0)
            return emptyQuery().map(app => row(app, []));

        let results = [];
        for (const app of root.index) {
            let total = 0;
            let indices = [];
            let matched = true;
            for (const term of terms) {
                const m = matchTerm(term, app);
                if (!m) {
                    matched = false;
                    break;
                }
                total += m.score;
                indices = indices.concat(m.indices);
            }
            if (!matched)
                continue;
            total += root.frecencyWeight * Math.log1p(getFrecencyScore(app.id));
            total -= root.lengthPenalty * app.fields.name.text.length;
            results.push({
                app: app,
                indices: indices,
                score: total
            });
        }
        results.sort((a, b) => b.score - a.score);
        return results.map(r => row(r.app, r.indices));
    }

    // --- Internal Logic ---

    function row(app, indices): var {
        const entry = app.entry;
        return {
            key: "app:" + app.id,
            icon: app.icon,
            title: entry.name,
            titleIndices: indices,
            subtitle: entry.genericName || "",
            activate: () => {
                root.trackLaunch(entry);
                entry.execute();
            }
        };
    }

    // Most frecent first, then everything else alphabetically.
    function emptyQuery(): var {
        const scored = root.index.map(app => ({
                    app: app,
                    frecency: getFrecencyScore(app.id)
                }));
        const recent = scored.filter(s => s.frecency > 0.01).sort((a, b) => b.frecency - a.frecency).slice(0, root.emptyQueryTop);
        const recentIds = new Set(recent.map(s => s.app.id));
        const rest = scored.filter(s => !recentIds.has(s.app.id)).sort((a, b) => a.app.fields.name.lower.localeCompare(b.app.fields.name.lower));
        return recent.concat(rest).map(s => s.app);
    }

    function ensureFileExists() {
        try {
            let content = cacheFile.text();

            if (!content || content.trim() === "") {
                cacheFile.setText('{"history": {}}');
            }
        } catch (e) {
            cacheFile.setText('{"history": {}}');
        }
    }

    function trackLaunch(entry) {
        let appId = entry.id;
        let now = Date.now();

        // Copy so that reassigning triggers the change signal and the save.
        let updatedHistory = Object.assign({}, frecencyData.history);

        let appData = updatedHistory[appId] || {
            launches: 0,
            lastLaunch: now
        };
        appData.launches += 1;
        appData.lastLaunch = now;

        updatedHistory[appId] = appData;

        // This assignment triggers onAdapterUpdated -> writeAdapter()
        frecencyData.history = updatedHistory;
    }

    function getFrecencyScore(appId) {
        let data = frecencyData.history[appId];
        if (!data)
            return 0;

        let hoursSince = (Date.now() - data.lastLaunch) / (1000 * 60 * 60);
        return data.launches * Math.exp(-0.05 * hoursSince);
    }

    // Drops entries not launched in 90 days or whose app is gone, and keeps
    // the 200 most frecent, so the file doesn't grow forever.
    function pruneHistory() {
        const apps = root.index;
        if (apps.length === 0)
            return;
        root.pruned = true;

        const installed = new Set(apps.map(a => a.id));
        const cutoff = Date.now() - root.pruneMaxAgeDays * 24 * 60 * 60 * 1000;
        const history = frecencyData.history;
        let kept = Object.keys(history).filter(id => installed.has(id) && history[id].lastLaunch >= cutoff);
        if (kept.length > root.pruneMaxEntries) {
            kept.sort((a, b) => getFrecencyScore(b) - getFrecencyScore(a) || history[b].lastLaunch - history[a].lastLaunch);
            kept = kept.slice(0, root.pruneMaxEntries);
        }
        if (kept.length === Object.keys(history).length)
            return;

        let updated = {};
        for (const id of kept)
            updated[id] = history[id];
        console.info(`Apps: pruned ${Object.keys(history).length - kept.length} frecency entries`);
        frecencyData.history = updated;
    }

    // The binary to match on, skipping wrappers like `env FOO=1` so
    // "nvim" finds an entry whose Exec is `env TERM=… nvim`.
    function commandName(command) {
        if (!command)
            return "";
        for (const arg of command) {
            if (arg === "env" || arg.endsWith("/env") || arg.includes("="))
                continue;
            return arg.slice(arg.lastIndexOf("/") + 1);
        }
        return "";
    }

    function field(text) {
        return {
            text: text,
            lower: text.toLowerCase()
        };
    }

    // A generic glyph for an icon the theme doesn't have, instead of Qt's
    // magenta placeholder.
    function iconFor(name) {
        const source = !name ? "" : name.startsWith("/") ? "image://icon/" + name : Quickshell.iconPath(name, true);
        return source || "material:apps";
    }

    function rebuildIndex() {
        let result = [];
        // Quickshell ObjectModel::diffUpdate creates duplicates when QHash
        // iteration order changes between rescans — deduplicate by id here.
        let seenIds = new Set();
        for (const entry of DesktopEntries.applications.values) {
            if (seenIds.has(entry.id) || entry.noDisplay)
                continue;
            seenIds.add(entry.id);
            result.push({
                entry: entry,
                id: entry.id,
                icon: iconFor(entry.icon),
                fields: {
                    name: field(entry.name || ""),
                    genericName: field(entry.genericName || ""),
                    keywords: field((entry.keywords || []).join(" ")),
                    command: field(commandName(entry.command)),
                    categories: field((entry.categories || []).join(" "))
                }
            });
        }
        root.index = result;
        root.revision++;
    }

    // Best weighted score of one query term across an app's fields, or null.
    // Name indices are only kept when the name is the field that won, so the
    // highlight never shows scattered letters while a keyword did the work.
    function matchTerm(term, app) {
        let best = null;
        for (const key in root.fieldWeights) {
            const f = app.fields[key];
            if (!f.text)
                continue;
            const m = Fuzzy.match(term, f.text, f.lower);
            if (!m)
                continue;
            const score = m.score * root.fieldWeights[key];
            if (!best || score > best.score)
                best = {
                    score: score,
                    indices: key === "name" ? m.indices : []
                };
        }
        return best;
    }
}
