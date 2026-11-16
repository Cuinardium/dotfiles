pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Hyprland
import qs
import qs.services
import qs.services.launcher

Item {
    id: shortcutsRoot

    GlobalShortcut {
        name: "toggle-bar"
        description: "Toggle the bar visibility"
        onPressed: {
            ShellState.barVisible = !ShellState.barVisible
        }
    }

    GlobalShortcut {
        name: "toggle-power-menu"
        description: "Open the power menu"
        onPressed: ShellState.toggle("power")
    }

    GlobalShortcut {
        name: "toggle-run-menu"
        description: "Open the app launcher"
        onPressed: Launcher.toggle("apps")
    }

    GlobalShortcut {
        name: "toggle-clipboard"
        description: "Open the launcher on the clipboard history"
        onPressed: Launcher.toggle("clipboard")
    }

    GlobalShortcut {
        name: "toggle-agents-launcher"
        description: "Open the launcher's agent picker"
        onPressed: Launcher.toggle("agents")
    }

    GlobalShortcut {
        name: "toggle-notifications"
        description: "Open the notifications panel"
        onPressed: ShellState.toggle("notifications")
    }

    GlobalShortcut {
        name: "toggle-quick-settings"
        description: "Open the quick settings panel"
        onPressed: ShellState.toggle("quick")
    }

    GlobalShortcut {
        name: "toggle-wallpaper"
        description: "Open the wallpaper picker"
        onPressed: ShellState.toggle("wallpaper")
    }

    GlobalShortcut {
        name: "toggle-slideshow"
        description: "Open the slideshow picker"
        onPressed: ShellState.toggle("slideshow")
    }

    GlobalShortcut {
        name: "clear-notifications"
        description: "Dismiss every notification"
        onPressed: Notifications.clearAll()
    }
}
