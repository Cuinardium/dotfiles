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

    // Taller than any card, so a growing one never reconfigures the surface.
    implicitWidth: 420
    implicitHeight: 480

    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: dialog.open || card.opacity > 0

    WlrLayershell.layer: WlrLayer.Overlay
    // Nothing else gets the keys while a password is being typed. Constant:
    // changing it on a mapped surface makes Hyprland move focus.
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    // Over IPC it can be seen and cancelled (`polkit cancel`), never answered.
    UiWindow {
        name: "polkit"
        level: 9
        active: dialog.open
        guarded: true
    }

    mask: Region {
        item: card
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
        radius: Tokens.appearance.rounding.large
        color: Qt.alpha(Theme.background, 0.48)
        border.width: 1
        border.color: Qt.alpha(Theme.outline, 0.2)
        opacity: dialog.open ? 1 : 0
        scale: dialog.open ? 1 : 0.94

        Behavior on opacity {
            Anim { type: Anim.StandardSmall }
        }
        Behavior on scale {
            Anim { type: Anim.FastSpatial }
        }
        Behavior on height {
            enabled: card.opacity === 1
            Anim { type: Anim.DefaultSpatial }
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
