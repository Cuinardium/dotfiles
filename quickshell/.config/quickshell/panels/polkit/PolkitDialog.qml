pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland

import qs
import qs.components
import qs.services
import qs.style
import qs.style.motions

// The password dialog, centred on the monitor that had focus when the request
// came in. Not one of ShellState's panels: an app opens it, not the user, and
// it must not close (cancelling the request) because another panel opened or a
// click landed outside.
PanelWindow {
    id: dialog

    readonly property bool open: Polkit.active

    // 0 = hidden, 1 = shown. One animation drives the scale and the fade so
    // the window stays mapped until both have finished.
    property real shown: dialog.open ? 1 : 0
    Behavior on shown {
        Anim {
            id: shownAnim
            type: Anim.Popup
        }
    }
    readonly property bool settled: dialog.open && dialog.shown === 1 && !shownAnim.running

    // Taller than any card, so a growing one never reconfigures the surface.
    implicitWidth: 420
    implicitHeight: 480

    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: dialog.open || shownAnim.running

    WlrLayershell.layer: WlrLayer.Overlay
    // Nothing else gets the keys while a password is being typed. Constant:
    // changing it on a mapped surface makes Hyprland move focus.
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    // Over IPC it can be seen and cancelled (`polkit cancel`), never answered.
    UiWindow {
        name: "polkit"
        level: 9
        active: dialog.open
        settled: dialog.settled
        guarded: true
    }

    // A closing card takes no clicks.
    mask: Region {
        item: dialog.open ? card : null
    }

    Connections {
        target: Polkit

        function onRequested(): void {
            // An open panel's focus grab would keep the keyboard.
            ShellState.closeAll();
            content.reset();
        }
    }

    Rectangle {
        id: card

        anchors.centerIn: parent
        width: 400
        height: content.implicitHeight + Tokens.appearance.spacing.larger * 2
        radius: Surfaces.panel.radius
        color: Surfaces.panel.color
        border.width: 1
        border.color: Surfaces.panel.borderColor
        opacity: Math.max(0, Math.min(1, dialog.shown))
        scale: 0.94 + 0.06 * dialog.shown

        Behavior on height {
            enabled: dialog.settled
            Anim { type: Anim.Resize }
        }

        PolkitDialogContent {
            id: content
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: Tokens.appearance.spacing.larger
        }
    }
}
