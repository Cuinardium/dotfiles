import QtQuick
import qs.services

// Declared inside a window, makes it reachable by `qs ipc call ui ...`
// (services/UiDriver.qml). Draws nothing.
Item {
    id: root

    // How IPC callers name the window: "run", "bar:DP-1", "menu:agents"...
    required property string name
    // Its input is refused and its fields are never read (the polkit dialog).
    property bool guarded: false
    // Higher wins when a caller doesn't name a window: menus over panels, over
    // the bar.
    property int level: 1

    // False while closed or on its way out, though still mapped.
    property bool active: true
    // Done sliding in: before that, elements may still be out of view.
    property bool settled: true
    // What the window is showing, for whoever reads the tree.
    property var info: ({})

    // The event sender UiDriver hangs here.
    property var _sender: null

    Component.onCompleted: UiDriver.register(root)
    Component.onDestruction: UiDriver.unregister(root)
}
