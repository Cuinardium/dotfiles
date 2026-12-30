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
//   2. prompt — type the first message (optional: Enter on an empty field
//               launches without one).
Singleton {
    id: root

    readonly property var kindAliases: ({
        c: "claude", claude: "claude",
        p: "pi", pi: "pi",
        o: "opencode", opencode: "opencode"
    })
    readonly property string home: Quickshell.env("HOME") ?? ""

    // "dir" | "prompt"
    property string step: "dir"
    // The project picked in step 1 (one of `entries`).
    property var pendingEntry: null
    // The agent to start: picked in the selector or typed as a prefix, else
    // the last one used.
    readonly property string kind: root._picked || root.lastKind
    property string _picked: ""
    // The alias typed last. Only a change in it picks a kind, so the selector
    // can still override a prefix that stays in the field.
    property string _typedAlias: ""

    // dir -> git branch (or short commit), for the dirs in a repo.
    property var branches: ({})

    // [{ key, dir, title, text, lower, zscore, running, frecency }]
    property var entries: []
    property int revision: 0
    property string lastKind: cache.lastKind || "pi"
    property bool queued: false

    // Assigning `step` is the transition: the Launcher listens to its change
    // signal, rebuilds the rows and clears the field.

    // Projects come back after days, not hours, so agent launches fade slower
    // than the apps' frecency.
    readonly property real halfLifeDays: 10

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

    // Back to the project step (entering the launcher mode, and after a launch).
    function begin(): void {
        root.pendingEntry = null;
        root._picked = "";
        root._typedAlias = "";
        root.step = "dir";
    }

    // One step back: the prompt returns to the projects. False when there is
    // nowhere left to go, so the Launcher pops out of the mode.
    function back(): bool {
        if (root.step !== "prompt")
            return false;
        root.step = "dir";
        return true;
    }

    function pick(kind: string): void {
        root._picked = kind;
    }

    function cycle(step: int): void {
        const n = Agents.kinds.length;
        root.pick(Agents.kinds[(Agents.kinds.indexOf(root.kind) + step + n) % n]);
    }

    function shortPath(dir: string): string {
        return dir === root.home || dir.startsWith(root.home + "/") ? "~" + dir.slice(root.home.length) : dir;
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
        if (parsed.alias !== root._typedAlias) {
            root._typedAlias = parsed.alias;
            root._picked = parsed.alias;
        }
        if (parsed.terms.length === 0)
            return root.emptyQuery().map(e => root.dirRow(e, []));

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
            total += 8 * Math.log1p(e.frecency);
            if (e.running)
                total += 12;
            results.push({ entry: e, indices: indices, score: total });
        }
        results.sort((a, b) => b.score - a.score);
        return results.map(r => root.dirRow(r.entry, r.indices));
    }

    function dirRow(e, indices): var {
        return {
            key: e.key,
            icon: e.dir === root.home ? "material:home" : "material:folder",
            title: e.title,
            titleIndices: indices.filter(i => i < e.title.length),
            subtitle: root.shortPath(e.dir),
            branch: root.branches[e.dir] ?? "",
            // One of each kind already working there.
            running: Agents.kinds.filter(k => Agents.agents.some(a => a.dir === e.dir && a.kind === k)).join(","),
            // Step 1 hands over to step 2: the panel stays open.
            keepOpen: true,
            activate: () => root.choose(e)
        };
    }

    function choose(e): void {
        root.pendingEntry = e;
        // Kept through the message, whatever the prefix was.
        root._picked = root.kind;
        root.step = "prompt";
    }

    // Empty query: the last dir used, else $HOME (also when that dir is gone),
    // first; then the usual order.
    function emptyQuery(): var {
        const list = root.entries.slice();
        list.sort((a, b) => (b.frecency - a.frecency)
            || (Number(b.running) - Number(a.running))
            || (b.zscore - a.zscore));
        let i = list.findIndex(e => e.dir === root.lastDir);
        if (i < 0)
            i = list.findIndex(e => e.dir === root.home);
        if (i > 0)
            list.unshift(list.splice(i, 1)[0]);
        return list;
    }

    // --- Step 2: first message ---

    // A single row: the field holds the message, not a search.
    function promptRows(text: string): var {
        return [{
            key: "prompt:launch",
            icon: "material:smart_toy",
            title: root.pendingEntry?.title ?? "",
            titleIndices: [],
            subtitle: root.shortPath(root.pendingEntry?.dir ?? ""),
            activate: () => root.launch(text)
        }];
    }

    function launch(text: string): void {
        if (!root.pendingEntry)
            return;
        const dir = root.pendingEntry.dir;
        const kind = root.kind;
        root.trackLaunch(dir, kind);
        Agents.launch(kind, dir, text);
        // The panel closes on activation; a later open starts over at step 1.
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
        // Never drop $HOME, a dir with a running agent or one agents were
        // started in before, even past the cap: zoxide may score them near 0.
        const kept = list.filter((e, i) => i < root.maxDirs || running[e.dir]
            || e.dir === root.home || cache.history[e.dir]);
        root.entries = kept.map(e => {
            // Two projects called "front": show enough path to tell them apart.
            const title = counts[root.titleOf(e.dir)] > 1
                ? e.dir.replace(/\/+$/, "").split("/").slice(-2).join("/")
                : root.titleOf(e.dir);
            // Matching the path lets "repo/front" find a project whose basename
            // alone wouldn't (the short one: "home" would match every path);
            // indices past the title are dropped by dirRow().
            const haystack = title + " " + root.shortPath(e.dir);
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
        branchProc.command = ["sh", "-c", root.branchScript, "sh"].concat(root.entries.map(e => e.dir));
        branchProc.running = true;
    }

    // Reads .git/HEAD instead of running git 120 times: no forks per dir.
    // Walks up to the repo's root; a worktree's .git is a file pointing to it.
    readonly property string branchScript: `
        for d; do
            r=$d
            while [ -n "$r" ] && [ ! -e "$r/.git" ]; do r=\${r%/*}; done
            [ -n "$r" ] || continue
            g=$r/.git
            if [ -f "$g" ]; then
                read -r _ g < "$g"
                case $g in /*) ;; *) g=$r/$g ;; esac
            fi
            { read -r h < "$g/HEAD"; } 2>/dev/null || continue
            case $h in
                "ref: refs/heads/"*) h=\${h#ref: refs/heads/} ;;
                *) h=$(printf %.7s "$h") ;;
            esac
            printf '%s\t%s\n' "$d" "$h"
        done`

    Process {
        id: branchProc
        stdout: StdioCollector {
            id: branchOut
        }
        onExited: {
            const found = ({});
            for (const line of branchOut.text.split("\n")) {
                const tab = line.lastIndexOf("\t");
                if (tab > 0)
                    found[line.slice(0, tab)] = line.slice(tab + 1);
            }
            root.branches = found;
            root.revision++;
        }
    }

    // A leading kind alias (`c`, `p`, `o` or the full name) picks the agent.
    function parseQuery(text: string): var {
        let rest = text.trim();
        const first = rest.split(/\s+/)[0]?.toLowerCase() ?? "";
        const alias = root.kindAliases[first];
        let kind = "";
        // typeof guards against Object.prototype keys ("constructor" is a fn).
        if (typeof alias === "string") {
            kind = alias;
            rest = rest.slice(first.length).trim();
        }
        return { terms: Fuzzy.terms(rest), alias: kind };
    }

    function titleOf(dir: string): string {
        if (dir === root.home)
            return "Home";
        return dir.replace(/\/+$/, "").split("/").pop() || dir;
    }

    function frecencyOf(dir: string): real {
        const data = cache.history[dir];
        if (!data)
            return 0;
        const days = (Date.now() - data.lastLaunch) / 86400000;
        return data.launches * Math.pow(0.5, days / root.halfLifeDays);
    }

    function trackLaunch(dir: string, kind: string): void {
        // Finish loading first: saving the empty defaults over the file would lose history.
        cacheFile.waitForJob();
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
