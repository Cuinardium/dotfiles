pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland

import qs
import qs.style
import qs.style.motions
import qs.components

// An edge-attached panel: one of ShellState's named panels, a flared card glued
// to a screen edge that slides out of it on open. Owns the window lifecycle
// (slide, collapse when closed, focus grab, Esc, focus on open) so a panel only
// declares its size and its content.
//
//     PanelShell {
//         id: panel
//         name: "run"; edge: "bottom"
//         cardLength: screen.width * 0.4
//         cardDepth: content.wantedHeight + topPadding + bottomPadding
//         onOpened: arg => content.focusInput()
//         content: RunPanelContent { id: content }
//     }
//
// Esc closes the panel unless `back` (a function returning bool) handles it
// first: a panel with layers peels one per press.
PanelWindow {
    id: shell

    required property string name
    // "left" | "right" | "bottom"
    required property string edge

    // The card's visible size, overshoot excluded: `cardLength` runs along the
    // edge, `cardDepth` away from it. Depth changes animate while open.
    property real cardLength: 0
    property real cardDepth: 0
    // The window is sized for the deepest card, so a card that grows never
    // reconfigures the layer surface.
    property real maxCardDepth: shell.cardDepth

    property real flareRadius: Surfaces.edgeFlare
    property real cornerRadius: Surfaces.edgeRadius
    // Part of the card past the screen edge, so the slide's overshoot never
    // opens a gap between the card and the edge.
    readonly property real overshoot: 10

    // `cardLength` for the pickers: a share of the screen, but never too narrow
    // for a footer's controls (40% of a 1080p screen is) nor wider than the
    // screen itself (a portrait one).
    readonly property real pickerLength: Math.min(shell.screen.width * 0.94, Math.max(920, Math.min(shell.screen.width * 0.4, 1040)) * Math.max(1, StyleConfig.textSize))

    // Space between the shape's straight body (flares and overshoot already
    // excluded) and the content.
    property real topPadding: 0
    property real bottomPadding: 0
    property real leftPadding: 0
    property real rightPadding: 0

    property Item content: null
    // Optional: function(): bool, true when it consumed an Esc.
    property var back: null
    // Extra windows that count as inside for the focus grab (popups).
    property var grabWindows: []

    // What the panel is showing, for `qs ipc call ui tree` to report.
    property var uiInfo: ({})

    UiWindow {
        name: shell.name
        level: 2
        active: shell.open
        settled: shell.settled
        info: shell.uiInfo
    }

    readonly property bool open: ShellState.openPanel === shell.name
    // Fully slid in: content can start its own animations.
    readonly property bool settled: shell.open && shell.shown === 1
    // Tied to the slide running, not to `shown` > 0: the curve overshoots and
    // comes back, so `shown` pops above 0 again just before a close ends. That
    // would remap the window for a frame, and Hyprland moving focus on the
    // unmap clears whatever panel's grab is up by then (closing it).
    readonly property bool isVisibleOrAnimating: shell.open || slideAnim.running

    // The panel opened (or was asked to open again) with ShellState's `arg`.
    // Emitted after the screen is latched and focus is in the panel.
    signal opened(string arg)
    // Keys other than Esc that nothing focused inside the content took.
    signal keyPressed(var event)

    readonly property bool _vertical: shell.edge === "left" || shell.edge === "right"

    // 0 = hidden past the edge, 1 = shown. Separate from the depth so a resize
    // mid-slide doesn't restart the slide.
    property real shown: shell.open ? 1 : 0
    Behavior on shown {
        Anim {
            id: slideAnim
            type: Anim.Panel
        }
    }

    // Content changes resize the card; opening doesn't (it starts at size).
    Behavior on cardDepth {
        enabled: shell.open && !slideAnim.running
        Anim {
            type: Anim.Resize
        }
    }

    readonly property real _windowDepth: shell.isVisibleOrAnimating ? shell.maxCardDepth : 0

    anchors.left: shell.edge === "left"
    anchors.right: shell.edge === "right"
    anchors.bottom: shell.edge === "bottom"

    implicitWidth: shell._vertical ? shell._windowDepth : shell.cardLength
    implicitHeight: shell._vertical ? shell.cardLength : shell._windowDepth

    exclusionMode: ExclusionMode.Ignore
    focusable: true
    color: "transparent"
    visible: shell.isVisibleOrAnimating

    // Clicks beside the card go through to whatever is under it (and count as
    // outside for the grab).
    mask: Region {
        item: shell.open ? card : null
    }

    HyprlandFocusGrab {
        active: shell.open
        windows: [shell].concat(shell.grabWindows)
        onCleared: ShellState.close(shell.name)
    }

    Connections {
        target: ShellState

        function onOpened(name: string, arg: string): void {
            if (name !== shell.name)
                return;
            keyRoot.forceActiveFocus();
            shell.opened(arg);
        }
    }

    onContentChanged: {
        if (!shell.content)
            return;
        shell.content.parent = body;
        shell.content.anchors.fill = body;
    }

    Item {
        id: keyRoot
        anchors.fill: parent
        clip: true
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                event.accepted = true;
                if (!(shell.back && shell.back()))
                    ShellState.close(shell.name);
                return;
            }
            shell.keyPressed(event);
        }

        Item {
            id: card

            readonly property real depth: shell.cardDepth + shell.overshoot
            readonly property real travel: shell.shown * shell.cardDepth

            width: shell._vertical ? card.depth : shell.cardLength
            height: shell._vertical ? shell.cardLength : card.depth
            x: shell.edge === "left" ? card.travel - card.depth
                : shell.edge === "right" ? parent.width - card.travel
                : (parent.width - card.width) / 2
            y: shell.edge === "bottom" ? parent.height - card.travel : (parent.height - card.height) / 2

            FlaredBackground {
                anchors.fill: parent
                edge: shell.edge
                flareRadius: shell.flareRadius
                cornerRadius: shell.cornerRadius
                overshoot: shell.overshoot
                color: Surfaces.panel.color
            }

            // The shape's straight body, minus the padding: where content goes.
            Item {
                id: body
                anchors.fill: parent
                anchors.topMargin: (shell._vertical ? shell.flareRadius : 0) + shell.topPadding
                anchors.bottomMargin: (shell._vertical ? shell.flareRadius : shell.overshoot) + shell.bottomPadding
                anchors.leftMargin: (shell.edge === "left" ? shell.overshoot : shell._vertical ? 0 : shell.flareRadius) + shell.leftPadding
                anchors.rightMargin: (shell.edge === "right" ? shell.overshoot : shell._vertical ? 0 : shell.flareRadius) + shell.rightPadding
            }
        }
    }
}
