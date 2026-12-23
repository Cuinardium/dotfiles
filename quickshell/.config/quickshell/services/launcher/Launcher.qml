pragma Singleton
import QtQuick
import Quickshell

import qs
import "Calc.js" as Calc
import "../../util/KeyedSync.js" as KeyedSync

// The launcher's state: mode, query and results. The panel only renders
// `model` and forwards input here.
//
// Every result row has the same shape, so one delegate renders all modes:
//   { key, icon, title, titleIndices, subtitle, activate }
// plus, optionally, `branch` and `running` (agent projects) and `preview`
// ({ image, text, info }: clipboard entries).
// `icon` is "image://icon/<name>", "material:<symbol>" or "file://<path>";
// `activate` is null for rows that only inform (a calc error).
Singleton {
    id: root

    // "apps" | "calc" | "clipboard" | "agents"
    property string mode: "apps"
    property string query: ""
    property var results: []
    // The view's current row, mirrored here for IPC.
    property int selected: -1

    // Mirrors `results` for the view, updated by diff (by key) so rows that
    // stay keep their delegate and add/remove/move transitions make sense.
    property ListModel model: ListModel {}
    // True while the model is replaced wholesale (open, mode switch): the
    // view skips its transitions, which only read well for small changes.
    property bool resetting: false

    // Typed as the first character in apps mode, they switch mode.
    readonly property var prefixes: ({
            "=": "calc",
            ";": "clipboard",
            ">": "agents"
        })

    // Mode to open in, consumed when the panel opens; "" means apps.
    property string pendingMode: ""

    // Apps show as a grid until something is typed.
    readonly property bool grid: root.mode === "apps" && root.query === ""

    readonly property bool open: ShellState.openPanel === "run"

    // The query was reset from here (panel opened, mode switched by a
    // shortcut): the search field must drop its text.
    signal cleared
    // Text to put in the search field as if typed (IPC, scripts).
    signal typed(string text)

    onOpenChanged: {
        if (!root.open)
            return;
        root.mode = root.pendingMode || "apps";
        root.pendingMode = "";
        root.query = "";
        if (root.mode === "agents")
            AgentsLaunch.begin();
        root.refresh(true);
        root.cleared();
    }

    Timer {
        id: resetEnd
        interval: 100
        onTriggered: root.resetting = false
    }

    Connections {
        target: Apps
        function onRevisionChanged() {
            if (root.open && root.mode === "apps")
                root.refresh();
        }
    }

    Connections {
        target: Clipboard
        function onRevisionChanged() {
            if (root.open && root.mode === "clipboard")
                root.refresh();
        }
    }

    Connections {
        target: AgentsLaunch
        function onRevisionChanged() {
            if (root.open && root.mode === "agents")
                root.refresh();
        }

        // Step 1 -> step 2 (or back): different rows, and the field goes from
        // "which project" to "first message".
        function onStepChanged() {
            if (!root.open || root.mode !== "agents")
                return;
            root.refresh(true);
            root.cleared();
        }
    }

    // --- Public API ---

    // Opens in `mode`, switches to it if open in another one, closes if
    // already showing it (so one key both opens and dismisses).
    function toggle(mode: string): void {
        if (root.open && root.mode === mode) {
            ShellState.close("run");
        } else if (root.open) {
            root.setMode(mode);
        } else {
            root.pendingMode = mode;
            ShellState.open("run", "");
        }
    }

    function show(mode: string): void {
        if (root.open)
            root.setMode(mode);
        else {
            root.pendingMode = mode;
            ShellState.open("run", "");
        }
    }

    // Takes the search field's text and returns what the field should show:
    // a leading prefix switches mode from apps (or is eaten when already in
    // that mode), so the prefix itself never reaches the search.
    function input(text: string): string {
        const mode = text.length > 0 ? (root.prefixes[text[0]] ?? "") : "";
        // A prefix typed in apps switches mode. The same prefix typed while
        // already in that mode (a pasted or IPC query) is a stray character:
        // eat it instead of letting it become part of the search. The agent
        // flow's first message is free text, so there it stays.
        const freeText = root.mode === "agents" && AgentsLaunch.step === "prompt";
        if (mode !== "" && !freeText && (root.mode === "apps" || root.mode === mode)) {
            // The panel may have been closed at the prompt step: start over.
            // Before the mode changes, so onStepChanged doesn't refresh too.
            if (mode === "agents")
                AgentsLaunch.begin();
            root.mode = mode;
            text = text.slice(1);
            root.query = text;
            root.refresh(true);
            return text;
        }
        // Grid to list (or back) swaps the view: no row transitions.
        const wasGrid = root.grid;
        root.query = text;
        root.refresh(root.grid !== wasGrid);
        return text;
    }

    // Backspace on an empty query: one step back in the agent flow, else to apps.
    function leaveMode(): bool {
        if (root.mode === "apps")
            return false;
        if (root.mode === "agents" && AgentsLaunch.back())
            return true;
        root.setMode("apps");
        return true;
    }

    function setMode(mode: string): void {
        root.mode = mode;
        root.query = "";
        if (mode === "agents")
            AgentsLaunch.begin();
        root.refresh(true);
        root.cleared();
    }

    // Runs a row's action and closes; false (panel stays) when it has none.
    // A row can ask to stay open (the agent flow's project step hands over to
    // its prompt step instead of launching).
    function activate(index: int): bool {
        const row = root.results[index];
        if (!row || !row.activate)
            return false;
        if (!row.keepOpen)
            ShellState.close("run");
        row.activate();
        return true;
    }

    // --- Internal ---

    function calcRow(expression: string): var {
        const r = Calc.evaluate(expression);
        if (!r.ok)
            return {
                key: "calc",
                icon: "material:calculate",
                title: expression.trim() === "" ? "Type an expression" : r.error,
                titleIndices: [],
                subtitle: expression.trim(),
                activate: null
            };
        return {
            key: "calc",
            icon: "material:calculate",
            title: r.text,
            titleIndices: [],
            subtitle: expression.trim(),
            activate: () => Quickshell.execDetached(["wl-copy", "--", r.text])
        };
    }

    function refresh(reset = false): void {
        let rows;
        if (root.mode === "calc") {
            rows = [root.calcRow(root.query)];
        } else if (root.mode === "clipboard") {
            // Only on open / mode switch: a keystroke doesn't change what is
            // selected, and the revision bump would re-enter this function.
            if (reset)
                Clipboard.refresh();
            rows = Clipboard.search(root.query);
        } else if (root.mode === "agents") {
            // zoxide is only worth re-reading for the project step.
            if (reset && AgentsLaunch.step === "dir")
                AgentsLaunch.refresh();
            rows = AgentsLaunch.search(root.query);
        } else {
            rows = Apps.search(root.query);
            if (Calc.looksLikeMath(root.query))
                rows.unshift(root.calcRow(root.query));
        }
        root.results = rows;
        // The view lays out on its next polish, after this returns, so keep
        // the flag up until then.
        if (reset) {
            root.resetting = true;
            resetEnd.restart();
        }
        root.sync(rows);
    }

    function modelRow(row): var {
        return {
            key: row.key,
            icon: row.icon,
            title: row.title,
            titleIndices: row.titleIndices.join(","),
            subtitle: row.subtitle,
            actionable: !!row.activate,
            branch: row.branch ?? "",
            running: row.running ?? ""
        };
    }

    function sync(rows): void {
        KeyedSync.sync(root.model, rows, r => r.key, row => row.key, root.modelRow, (i, row) => {
            // Same row: only touch what changed (the calc row's title does
            // on every keystroke, app rows mostly don't).
            const r = root.modelRow(row);
            const cur = root.model.get(i);
            for (const role of ["icon", "title", "titleIndices", "subtitle", "actionable", "branch", "running"])
                if (cur[role] !== r[role])
                    root.model.setProperty(i, role, r[role]);
        });
    }
}
