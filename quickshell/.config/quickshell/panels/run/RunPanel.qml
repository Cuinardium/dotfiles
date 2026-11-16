pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland

import qs
import qs.style
import qs.style.motions
import qs.components

PanelWindow {
    id: panel

    screen: Quickshell.screens[0]

    anchors.bottom: true

    readonly property bool open: ShellState.menus.runMenu

    // Insets from the card's edges to the content: the flares and corner
    // radius on the sides, breathing room on top, and the bottom kept clear of
    // the screen edge.
    readonly property int flareRadius: 64
    readonly property int cornerRadius: 32
    readonly property int sideInset: panel.flareRadius + panel.cornerRadius
    readonly property int topInset: 32
    readonly property int bottomInset: 20
    // Part of the bottom inset that sits below the screen edge, so the
    // slide's overshoot doesn't open a gap under the card.
    readonly property int overshoot: 10

    readonly property int totalWidth: screen.width * 0.4
    readonly property real chrome: panel.topInset + panel.bottomInset
    // The window is sized for the tallest card (8 rows) and the card grows
    // inside it, so resizing never reconfigures the layer surface.
    readonly property real maxHeight: content.maxHeight + panel.chrome - panel.overshoot

    property real cardHeight: content.wantedHeight + panel.chrome
    // Content changes resize the card; opening doesn't (it starts at size).
    Behavior on cardHeight {
        enabled: panel.open && !slideAnim.running
        Anim {
            type: Anim.DefaultSpatial
        }
    }

    // 0 = hidden below the edge, 1 = shown. Driven separately from the
    // height so a resize mid-slide doesn't restart the slide.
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
    color: "transparent"
    visible: panel.isVisibleOrAnimating

    // Clicks above the card go through to whatever is under it (and count as
    // outside for the grab).
    mask: Region {
        item: card
    }

    HyprlandFocusGrab {
        active: panel.open
        windows: [panel]
        onCleared: ShellState.menus.runMenu = false
    }

    onOpenChanged: {
        if (panel.open)
            content.focusInput();
    }

    Item {
        anchors.fill: parent
        clip: true
        focus: true

        Keys.onEscapePressed: ShellState.menus.runMenu = false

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

            RunPanelContent {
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
