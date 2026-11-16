pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Wayland

import qs.panels
import qs.services

// Slideshow picker: open a feed and drive the windows already open.
PanelShell {
    id: panel

    name: "slideshow"
    edge: "bottom"

    topPadding: 28
    bottomPadding: 10
    leftPadding: 32
    rightPadding: 32

    cardLength: Math.max(screen.width * 0.4, 720)
    cardDepth: content.wantedHeight + panel.topPadding + panel.bottomPadding
    maxCardDepth: content.maxHeight + panel.topPadding + panel.bottomPadding

    // Exclusive, not on-demand, while open: every new image makes the
    // slideshow client resize/move its floating window, and Hyprland then
    // hands the keyboard to whatever is under the cursor, focus grab or not.
    // The picker's keys would land in that window instead.
    WlrLayershell.keyboardFocus: panel.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Sessions are polled only while the picker is up.
    Binding {
        target: Slideshow
        property: "watching"
        value: panel.open
    }

    onOpened: {
        content.reset();
        content.focusInput();
    }

    content: SlideshowPanelContent {
        id: content
        animate: panel.settled
    }
}
