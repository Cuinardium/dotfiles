pragma ComponentBehavior: Bound
import Quickshell
import QtQuick
import qs.bar
import qs.panels

Scope {
    id: shell

    readonly property string primaryScreen: MachineConfig.primaryScreen

    Bar {
        primaryScreen: shell.primaryScreen
    }

    Panels {
        id: panels
        targetScreen: shell.primaryScreen
    }

    Shortcuts {
        id: shortcuts
    }

    Ipc {
        id: ipc
    }
}
