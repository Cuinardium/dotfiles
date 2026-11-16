pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

import qs.services

import "FuzzyMatch.js" as Fuzzy

// Two-step "new agent" flow for the launcher (`>` mode, SUPER + CTRL + A).
//
//   1. dir    — pick the project: zoxide's `cd` ranking, plus the dirs of
//               running agents (the bar launches without a shell, so zoxide
//               never saw those) and $HOME. Empty query defaults to the dir an
//               agent was started in last, else $HOME.
//   2. prompt — type the first message and, if you already know it, the 0rwx
//               mode the session starts in. Both are optional: Enter on the
//               first row launches without either.
//
// The mode is never remembered between launches: the 0rwx contract has every
// session start in UNSET and only the user setting it, so the picker offers
// the choices per launch instead of choosing for you (a remembered EXECUTE
// would be the tool silently raising your permission, which §1 and §4 forbid).
// It travels as the first message ("modo READ: …"), which the contract
// accepts; nothing is written to disk to carry it.
Singleton {
    id: root

    readonly property var kindAliases: ({
        c: "claude", claude: "claude",
        p: "pi", pi: "pi",
        o: "opencode", opencode: "opencode"
    })
    readonly property var kindNames: ({
        claude: "Claude Code", opencode: "OpenCode", pi: "pi"
    })
    // Room for home, which is added even when zoxide never saw it.
    readonly property var modes: ["ZER0", "READ", "WRITE", "EXECUTE"]
    // Glyphs this Material Symbols build actually ships (a missing name renders
    // as nothing, silently): visibility = you see the work, edit = you fix it,
    // terminal = it runs on its own.
    readonly property var modeIcons: ({
        ZER0: "visibility_off",
        READ: "visibility",
        WRITE: "edit",
        EXECUTE: "terminal"
    })
    readonly property var modeNotes: ({
        ZER0: "no lee ni escribe tu trabajo: conversación",
        READ: "lee todo, no modifica nada",
        WRITE: "edita archivos, revisás cada diff",
        EXECUTE: "ciclo completo: comandos, tests, commits"
    })
    readonly property string home: Quickshell.env("HOME") ?? ""

    // "dir" | "prompt"
    property string step: "dir"
    property string pendingDir: ""
    property string pendingKind: "pi"

    // [{ key, dir, title, text, lower, zscore, running, frecency }]
    property var entries: []
    property int revision: 0
    property string lastKind: cache.lastKind || "pi"
    property bool queued: false

    // `stepChanged()` (the property's own signal) is the transition signal: the
    // Launcher rebuilds the rows and clears the field.

    // Beyond this the zoxide scores are noise; the panel shows 8 rows anyway.
    readonly property int maxDirs: 120

    // "El último": the dir an agent was started in most recently, from the
    // cache (window tags die with the window, this doesn't).
    readonly property string lastDir: {
        let best = "";
        let at = -1;
        for (const dir in cache.history) {
            const when = cache.history[dir]?.lastLaunch ?? 0;
            if (when > at) {
                at = when;
                best = dir;
            }
        }
        return best;
    }

    // Agent launches never `cd`, so zoxide alone can't learn which projects
    // matter here. Same shape as the apps' frecency, but keyed by full path.
    FileView {
        id: cacheFile

        path: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/launcher-agents.json"
        // A missing cache is the normal first-run state: the adapter's defaults
        // are used until the first launch writes it, so don't log it as an error.
        printErrors: false
        watchChanges: false
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()

        JsonAdapter {
            id: cache

            property string lastKind: "pi"
            // dir -> { launches, lastLaunch }
            property var history: ({})
        }
    }

    Component.onCompleted: root.refresh()

    // --- Public API ---

    // Back to the project step (mode entry, and after a launch).
    function begin(): void {
        root.pendingDir = "";
        if (root.step === "dir")
            return;
        root.step = "dir";
        root.stepChanged();
    }

    // One step back: the prompt returns to the projects. False when there is
    // nowhere left to go, so the Launcher pops out of the mode.
    function back(): bool {
        if (root.step !== "prompt")
            return false;
        root.step = "dir";
        root.stepChanged();
        return true;
    }

    // Re-read zoxide. Called when the project step is entered (like Clipboard).
    function refresh(): void {
        if (listProc.running) {
            root.queued = true;
            return;
        }
        listProc.running = true;
    }

    function search(text: string): var {
        return root.step === "prompt" ? root.promptRows(text) : root.dirRows(text);
    }

    // --- Step 1: the project ---

    function dirRows(text: string): var {
        const parsed = root.parseQuery(text);
        if (parsed.terms.length === 0)
            return root.emptyQuery().map(e => root.dirRow(e, [], parsed));

        const results = [];
        for (const e of root.entries) {
            let total = 0;
            let indices = [];
            let matched = true;
            for (const term of parsed.terms) {
                const m = Fuzzy.match(term, e.text, e.lower);
                if (!m) {
                    matched = false;
                    break;
                }
                total += m.score;
                indices = indices.concat(m.indices);
            }
            if (!matched)
                continue;
            total += 4 * Math.log1p(Math.max(0, e.zscore));
            total += 8 * e.frecency;
            if (e.running)
                total += 12;
            results.push({ entry: e, indices: indices, score: total });
        }
        results.sort((a, b) => b.score - a.score);
        return results.map(r => root.dirRow(r.entry, r.indices, parsed));
    }

    function dirRow(e, indices, parsed): var {
        return {
            key: e.key,
            icon: "material:smart_toy",
            title: e.title,
            titleIndices: indices.filter(i => i < e.title.length),
            subtitle: e.dir + "  ·  " + (root.kindNames[parsed.kind] ?? parsed.kind),
            // Step 1 hands over to step 2: the panel stays open.
            keepOpen: true,
            activate: () => root.choose(e, parsed.kind)
        };
    }

    function choose(e, kind: string): void {
        root.pendingDir = e.dir;
        root.pendingKind = kind;
        root.step = "prompt";
        root.stepChanged();
    }

    // Empty query: the last dir used, else $HOME, first; then the usual order.
    function emptyQuery(): var {
        const list = root.entries.slice();
        list.sort((a, b) => (b.frecency - a.frecency)
            || (Number(b.running) - Number(a.running))
            || (b.zscore - a.zscore));
        const lead = root.lastDir !== "" ? root.lastDir : root.home;
        const i = list.findIndex(e => e.dir === lead);
        if (i > 0)
            list.unshift(list.splice(i, 1)[0]);
        return list;
    }

    // --- Step 2: first message + 0rwx mode ---

    // The rows don't depend on the query (the field holds the message), so the
    // Launcher leaves the selection alone while you type.
    function promptRows(text: string): var {
        const kind = root.kindNames[root.pendingKind] ?? root.pendingKind;
        const task = text.trim();
        const rows = [{
            key: "prompt:launch",
            icon: "material:smart_toy",
            title: root.titleOf(root.pendingDir),
            titleIndices: [],
            subtitle: root.pendingDir + "  ·  " + kind + (task === "" ? "" : "  ·  \"" + task + "\""),
            // No mode chosen: the agent starts in UNSET and asks, as always.
            activate: () => root.launch("", text)
        }];
        for (const mode of root.modes) {
            rows.push({
                key: "prompt:mode:" + mode,
                icon: "material:" + root.modeIcons[mode],
                title: mode,
                titleIndices: [],
                subtitle: root.modeNotes[mode],
                activate: () => root.launch(mode, text)
            });
        }
        return rows;
    }

    function launch(mode: string, text: string): void {
        root.trackLaunch(root.pendingDir, root.pendingKind);
        Agents.launch(root.pendingKind, root.pendingDir, text, mode);
        // The panel closes on activation; a later open starts over at step 1.
        root.pendingDir = "";
        root.step = "dir";
    }

    // --- Internal ---

    // "<score> <path>", highest first. A missing zoxide is not an error worth
    // shouting about: running agents' dirs and $HOME still make a usable list.
    function parse(text: string): void {
        const seen = ({});
        const list = [];
        for (const line of text.split("\n")) {
            const trimmed = line.trim();
            if (trimmed === "")
                continue;
            const space = trimmed.indexOf(" ");
            if (space < 0)
                continue;
            const dir = trimmed.slice(space + 1).trim();
            const score = parseFloat(trimmed.slice(0, space));
            if (!dir.startsWith("/") || seen[dir])
                continue;
            seen[dir] = true;
            list.push({ dir: dir, zscore: isFinite(score) ? score : 0 });
        }

        if (root.home !== "" && !seen[root.home]) {
            seen[root.home] = true;
            list.push({ dir: root.home, zscore: 0 });
        }

        const running = ({});
        for (const agent of Agents.agents) {
            if (agent.dir === "")
                continue;
            running[agent.dir] = true;
            if (!seen[agent.dir]) {
                seen[agent.dir] = true;
                list.push({ dir: agent.dir, zscore: 0 });
            }
        }

        list.sort((a, b) => b.zscore - a.zscore);
        const counts = ({});
        for (const e of list) {
            const name = root.titleOf(e.dir);
            counts[name] = (counts[name] || 0) + 1;
        }
        // Never drop a dir with a running agent, even past the cap.
        const kept = list.filter((e, i) => i < root.maxDirs || running[e.dir]);
        root.entries = kept.map(e => {
            // Two projects called "front": show enough path to tell them apart.
            const title = counts[root.titleOf(e.dir)] > 1
                ? e.dir.replace(/\/+$/, "").split("/").slice(-2).join("/")
                : root.titleOf(e.dir);
            // Matching the path lets "repo/front" find a project whose basename
            // alone wouldn't; indices past the title are dropped by dirRow().
            const haystack = title + " " + e.dir;
            return {
                key: "agent-dir:" + e.dir,
                dir: e.dir,
                title: title,
                text: haystack,
                lower: haystack.toLowerCase(),
                zscore: e.zscore,
                running: !!running[e.dir],
                frecency: root.frecencyOf(e.dir)
            };
        });
        root.revision++;
    }

    // A leading kind alias (`c`, `p`, `o` or the full name) overrides the last
    // used kind.
    function parseQuery(text: string): var {
        let rest = text.trim();
        const first = rest.split(/\s+/)[0]?.toLowerCase() ?? "";
        const alias = root.kindAliases[first];
        let kind = root.lastKind;
        // typeof guards against Object.prototype keys ("constructor" is a fn).
        if (typeof alias === "string") {
            kind = alias;
            rest = rest.slice(first.length).trim();
        }
        return { terms: Fuzzy.terms(rest), kind: kind };
    }

    function titleOf(dir: string): string {
        if (dir === root.home)
            return "~";
        return dir.replace(/\/+$/, "").split("/").pop() || dir;
    }

    function frecencyOf(dir: string): real {
        const data = cache.history[dir];
        if (!data)
            return 0;
        const hours = (Date.now() - data.lastLaunch) / 3600000;
        return data.launches * Math.exp(-0.05 * hours);
    }

    function trackLaunch(dir: string, kind: string): void {
        const history = Object.assign({}, cache.history);
        const data = history[dir] || { launches: 0, lastLaunch: Date.now() };
        history[dir] = { launches: data.launches + 1, lastLaunch: Date.now() };
        cache.history = history;
        cache.lastKind = kind;
    }

    Process {
        id: listProc

        command: ["zoxide", "query", "--list", "--score"]
        stdout: StdioCollector {
            id: listOut
        }

        onExited: (exitCode, exitStatus) => {
            root.parse(exitCode === 0 ? listOut.text : "");
            if (root.queued) {
                root.queued = false;
                Qt.callLater(root.refresh);
            }
        }
    }
}
