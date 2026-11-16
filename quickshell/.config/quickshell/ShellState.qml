pragma Singleton
import QtQuick
import Quickshell

// What the shell shows: the bar, and which panel is open.
//
// Panels are named and at most one is open at a time: opening one closes the
// others. Every open, close and toggle goes through the functions below; the
// shortcuts, the bar, IPC and the panels themselves all speak this one
// interface instead of flipping flags.
Singleton {
    id: root

    property bool barVisible: true

    // Every panel the registry knows. A new panel adds its name here and its
    // instance in panels/Panels.qml.
    readonly property var panelNames: ["power", "run", "notifications", "quick", "wallpaper", "slideshow"]

    // The open panel's name, "" when none.
    readonly property string openPanel: root._open
    property string _open: ""

    // A panel is about to open (it was closed): the moment to pick its screen,
    // before anything bound to the open state reacts.
    signal aboutToOpen(string name)
    // A panel was opened, or asked to open again while open, with `arg` ("" when
    // none): a feed, a page... Each panel reads its own.
    signal opened(string name, string arg)

    function isOpen(name: string): bool {
        return root._open === name;
    }

    // `arg` reaches the panel through `opened`, also when it is already open.
    function open(name: string, arg: string): bool {
        if (!root.panelNames.includes(name)) {
            console.warn(`ShellState: unknown panel "${name}" (expected ${root.panelNames.join(" | ")})`);
            return false;
        }
        if (root._open !== name) {
            root.aboutToOpen(name);
            root._open = name;
        }
        root.opened(name, arg ?? "");
        return true;
    }

    // Only closes `name` if it's the open one: a stale close (a panel's focus
    // grab clearing after another panel took over) is a no-op.
    function close(name: string): void {
        if (root._open === name)
            root._open = "";
    }

    function toggle(name: string): void {
        if (root.isOpen(name))
            root.close(name);
        else
            root.open(name, "");
    }

    function closeAll(): void {
        root._open = "";
    }

    // {name: open} for every panel, e.g. {"run": true, "power": false, ...}.
    function state(): var {
        const result = {};
        for (const name of root.panelNames)
            result[name] = root._open === name;
        return result;
    }
}
