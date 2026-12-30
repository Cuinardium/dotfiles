pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Wayland

import qs
import qs.panels
import qs.services
import qs.style

// Slideshow picker: open a feed and drive the windows already open.
PanelShell {
    id: panel

    name: "slideshow"
    edge: "bottom"

    topPadding: Tokens.appearance.spacing.larger
    bottomPadding: Tokens.appearance.padding.normal
    leftPadding: Tokens.appearance.spacing.larger
    rightPadding: Tokens.appearance.spacing.larger

    cardLength: panel.pickerLength
    cardDepth: content.wantedHeight + panel.topPadding + panel.bottomPadding
    maxCardDepth: content.maxHeight + panel.topPadding + panel.bottomPadding

    // Exclusive, not on-demand, while open: every new image makes the
    // slideshow client resize/move its floating window, and Hyprland then
    // hands the keyboard to whatever is under the cursor, focus grab or not.
    // The picker's keys would land in that window instead.
    // Held through the slide out when nothing replaces it: switching it on a
    // mapped surface makes Hyprland move focus, which clears the grab of a
    // reopen that lands mid-slide (and closes it again). Dropped at once when
    // another panel opens, so that one gets the keyboard.
    readonly property bool _holdKeyboard: panel.open || (panel.isVisibleOrAnimating && ShellState.openPanel === "")
    WlrLayershell.keyboardFocus: panel._holdKeyboard ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Sessions are polled only while the picker is up.
    Binding {
        target: Slideshow
        property: "watching"
        value: panel.open
    }

    uiInfo: ({
            area: content.area,
            feed: content.feedName,
            session: content.currentSession,
            mode: content.mode,
            interval: content.interval,
            crop: content.crop
        })

    onOpened: {
        content.reset();
        content.focusInput();
    }

    content: SlideshowPanelContent {
        id: content
        animate: panel.settled
    }
}
