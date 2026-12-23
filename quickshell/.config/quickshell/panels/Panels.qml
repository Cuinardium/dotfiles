pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs
import qs.services
import qs.panels.power_menu
import qs.panels.run
import qs.panels.notifications
import qs.panels.quick_settings
import qs.panels.wallpaper
import qs.panels.slideshow
import qs.panels.polkit

Item {
    id: panelsRoot

    // Fallback screen (MachineConfig.primaryScreen) for when Hyprland hasn't
    // reported a focused monitor yet.
    property string targetScreen: ""

    readonly property var fallbackScreen: Quickshell.screens.find(s => s.name === panelsRoot.targetScreen) ?? Quickshell.screens[0]

    // Panels open on the monitor that has focus at the moment they open. The
    // screen is latched on open (not bound) so an open panel never jumps to the
    // other monitor when focus follows the mouse across.
    function focusedScreen(): var {
        const name = Hyprland.focusedMonitor?.name ?? "";
        return Quickshell.screens.find(s => s.name === name) ?? panelsRoot.fallbackScreen;
    }

    // Every registered panel, by its ShellState name.
    readonly property var panels: [powerMenuPanel, runPanel, notificationsPanel, quickSettingsPanel, wallpaperPanel, slideshowPanel]

    Connections {
        target: ShellState

        // Before the panel sees itself open, so it already knows its screen.
        function onAboutToOpen(name: string): void {
            const panel = panelsRoot.panels.find(p => p.name === name);
            if (panel)
                panel.screen = panelsRoot.focusedScreen();
        }
    }

    Connections {
        target: Toasts

        // Only retarget a toast stack that is not already on screen.
        function onToastsChanged() {
            if (Toasts.toasts.length > 0 && !notificationToast.visible)
                notificationToast.screen = panelsRoot.focusedScreen();
        }
    }

    Connections {
        target: Polkit

        // A queued request keeps the dialog where it already is.
        function onRequested(): void {
            if (!polkitDialog.visible)
                polkitDialog.screen = panelsRoot.focusedScreen();
        }
    }

    PowerMenuPanel {
        id: powerMenuPanel
        screen: panelsRoot.fallbackScreen
    }

    RunPanel {
        id: runPanel
        screen: panelsRoot.fallbackScreen
    }

    NotificationsPanel {
        id: notificationsPanel
        screen: panelsRoot.fallbackScreen
    }

    QuickSettingsPanel {
        id: quickSettingsPanel
        screen: panelsRoot.fallbackScreen
    }

    WallpaperPanel {
        id: wallpaperPanel
        screen: panelsRoot.fallbackScreen
    }

    SlideshowPanel {
        id: slideshowPanel
        screen: panelsRoot.fallbackScreen
    }

    PolkitDialog {
        id: polkitDialog
        screen: panelsRoot.fallbackScreen
    }

    NotificationToast {
        id: notificationToast
        screen: panelsRoot.fallbackScreen
    }
}
