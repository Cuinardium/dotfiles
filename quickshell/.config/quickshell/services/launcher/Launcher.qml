pragma Singleton
import QtQuick
import Quickshell

import qs
import "Calc.js" as Calc

// The launcher's state: mode, query and results. The panel only renders
// `model` and forwards input here.
//
// Every result row has the same shape, so one delegate renders all modes:
//   { key, icon, title, titleIndices, subtitle, activate }
// `icon` is "image://icon/<name>", "material:<symbol>" or "file://<path>";
// `activate` is null for rows that only inform (a calc error).
Singleton {
    id: root

    // "apps" | "calc" | "clipboard"
    property string mode: "apps"
    property string query: ""
    property var results: []
    // The view's current row, mirrored here for IPC.
    property int selected: -1

    // Mirrors `results` for the view, updated by diff (by key) so rows that
    // stay keep their delegate and add/remove/move transitions make sense.
    property ListModel model: ListModel {}
    // Keys in model order, so the diff doesn't call model.get() in a loop.
    property var modelKeys: []
    // True while the model is replaced wholesale (open, mode switch): the
    // view skips its transitions, which only read well for small changes.
    property bool resetting: false

    // Typed as the first character in apps mode, they switch mode.
    readonly property var prefixes: ({
            "=": "calc",
            ";": "clipboard"
        })

    // Mode to open in, consumed when the panel opens; "" means apps.
    property string pendingMode: ""

    readonly property bool open: ShellState.menus.runMenu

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

    // --- Public API ---

    // Opens in `mode`, switches to it if open in another one, closes if
    // already showing it (so one key both opens and dismisses).
    function toggle(mode: string): void {
        if (root.open && root.mode === mode) {
            ShellState.menus.runMenu = false;
        } else if (root.open) {
            root.setMode(mode);
        } else {
            root.pendingMode = mode;
            ShellState.menus.runMenu = true;
        }
    }

    function show(mode: string): void {
        if (root.open)
            root.setMode(mode);
        else {
            root.pendingMode = mode;
            ShellState.menus.runMenu = true;
        }
    }

    // Takes the search field's text and returns what the field should show:
    // a leading prefix in apps mode switches mode and is eaten.
    function input(text: string): string {
        if (root.mode === "apps" && text.length > 0 && root.prefixes[text[0]]) {
            root.mode = root.prefixes[text[0]];
            text = text.slice(1);
            root.query = text;
            root.refresh(true);
            return text;
        }
        root.query = text;
        root.refresh();
        return text;
    }

    // Backspace on an empty query: back to apps.
    function leaveMode(): bool {
        if (root.mode === "apps")
            return false;
        root.setMode("apps");
        return true;
    }

    function setMode(mode: string): void {
        root.mode = mode;
        root.query = "";
        root.refresh(true);
        root.cleared();
    }

    // Runs a row's action and closes; false (panel stays) when it has none.
    function activate(index: int): bool {
        const row = root.results[index];
        if (!row || !row.activate)
            return false;
        ShellState.menus.runMenu = false;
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
            actionable: !!row.activate
        };
    }

    function sync(rows): void {
        const m = root.model;
        const keys = root.modelKeys;
        const wanted = new Set(rows.map(r => r.key));

        for (let i = keys.length - 1; i >= 0; i--) {
            if (!wanted.has(keys[i])) {
                m.remove(i);
                keys.splice(i, 1);
            }
        }
        for (let i = 0; i < rows.length; i++) {
            const r = root.modelRow(rows[i]);
            if (keys[i] !== r.key) {
                const from = keys.indexOf(r.key, i + 1);
                if (from >= 0) {
                    m.move(from, i, 1);
                    keys.splice(from, 1);
                    keys.splice(i, 0, r.key);
                } else {
                    m.insert(i, r);
                    keys.splice(i, 0, r.key);
                    continue;
                }
            }
            // Same row: only touch what changed (the calc row's title does
            // on every keystroke, app rows mostly don't).
            const cur = m.get(i);
            for (const role of ["icon", "title", "titleIndices", "subtitle", "actionable"])
                if (cur[role] !== r[role])
                    m.setProperty(i, role, r[role]);
        }
        root.modelKeys = keys;
    }
}
