pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

import qs
import qs.style
import qs.style.motions
import qs.components
import qs.services

// Slideshow picker: open a feed (with optional mode/interval/monitor/query)
// and drive the windows already open. Same skeleton as the run panel.
PanelWindow {
    id: panel

    screen: Quickshell.screens[0]

    anchors.bottom: true

    readonly property bool open: ShellState.menus.slideshow

    readonly property int flareRadius: 64
    readonly property int cornerRadius: 32
    readonly property int sideInset: panel.flareRadius + panel.cornerRadius
    readonly property int topInset: 28
    readonly property int bottomInset: 20
    // Part of the bottom inset below the screen edge, so the slide's
    // overshoot doesn't open a gap under the card.
    readonly property int overshoot: 10

    readonly property int totalWidth: Math.max(screen.width * 0.4, 720)
    readonly property real chrome: panel.topInset + panel.bottomInset
    // Sized for the tallest card; the card grows inside it so resizing never
    // reconfigures the layer surface.
    readonly property real maxHeight: content.maxHeight + panel.chrome - panel.overshoot

    property real cardHeight: content.wantedHeight + panel.chrome
    Behavior on cardHeight {
        enabled: panel.open && !slideAnim.running
        Anim {
            type: Anim.DefaultSpatial
        }
    }

    property real shown: panel.open ? 1 : 0
    Behavior on shown {
        Anim {
            id: slideAnim
            type: Anim.SlowSpatial
        }
    }

    readonly property bool isVisibleOrAnimating: panel.open || panel.shown > 0

    implicitWidth: panel.totalWidth
    implicitHeight: panel.isVisibleOrAnimating ? panel.maxHeight : 0

    exclusionMode: ExclusionMode.Ignore
    focusable: true
    // Exclusive, not on-demand, while open: every new image makes the
    // slideshow client resize/move its floating window, and Hyprland then
    // hands the keyboard to whatever is under the cursor, focus grab or not.
    // The picker's keys would land in that window instead.
    WlrLayershell.keyboardFocus: panel.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    color: "transparent"
    visible: panel.isVisibleOrAnimating

    mask: Region {
        item: card
    }

    // Sessions are polled only while the picker is up.
    Binding {
        target: Slideshow
        property: "watching"
        value: panel.open
    }

    HyprlandFocusGrab {
        active: panel.open
        windows: [panel]
        onCleared: ShellState.menus.slideshow = false
    }

    onOpenChanged: {
        if (panel.open) {
            content.reset();
            content.focusInput();
        }
    }

    Item {
        anchors.fill: parent
        clip: true
        focus: true

        Keys.onEscapePressed: ShellState.menus.slideshow = false

        Item {
            id: card
            width: panel.totalWidth
            height: panel.cardHeight
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height - panel.shown * (panel.cardHeight - panel.overshoot)

            BottomFlaredBackground {
                anchors.fill: parent
                flareRadius: panel.flareRadius
                cornerRadius: panel.cornerRadius
                effectColor: Theme.background
                alpha: 0.48
            }

            SlideshowPanelContent {
                id: content
                animate: panel.open && panel.shown === 1
                anchors.fill: parent
                anchors.leftMargin: panel.sideInset
                anchors.rightMargin: panel.sideInset
                anchors.topMargin: panel.topInset
                anchors.bottomMargin: panel.bottomInset
            }
        }
    }
}
