import QtQuick

import Quickshell
import qs
import qs.style
import qs.components
import qs.services

Column {
    id: column
    spacing: Tokens.appearance.spacing.smaller

    Repeater {
        // ── Acciones sin repetir el close ──────────────────────
        model: [
            {
                name: "Lock",
                icon: "lock",
                action: Session.lock
            },
            {
                name: "Suspend",
                icon: "bedtime",
                action: Session.suspend
            },
            {
                name: "Reboot",
                icon: "restart_alt",
                action: Session.reboot
            },
            {
                name: "Power off",
                icon: "power_settings_new",
                action: Session.poweroff
            },
        ].concat(Session.canRebootToFirmware ? [
            {
                // Reboot into the UEFI/BIOS setup
                name: "Reboot to firmware",
                icon: "developer_board",
                action: Session.rebootToFirmware
            },
        ] : [])

        // ── Rectangle como raíz directa, sin Item wrapper ──────
        delegate: Rectangle {
            required property var modelData

            implicitWidth: icon.implicitWidth + Tokens.appearance.padding.larger
            implicitHeight: icon.implicitHeight + Tokens.appearance.padding.larger
            radius: Tokens.appearance.rounding.full
            color: Surfaces.tonal

            MaterialIcon {
                id: icon
                anchors.centerIn: parent
                text: modelData.icon
                color: Theme.primary
                font.pointSize: Tokens.appearance.fontSize.heading
            }

            StateLayer {
                anchors.fill: parent
                radius: Tokens.appearance.rounding.full
                uiName: modelData.name
                onClicked: {
                    modelData.action();
                    ShellState.close("power");
                }
            }
        }
    }
}
