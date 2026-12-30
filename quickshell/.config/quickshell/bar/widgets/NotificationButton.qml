import QtQuick
import qs.style
import qs.style.motions
import qs.components
import qs.services
import qs

Item {
    id: root

    implicitWidth: Tokens.size.barPill
    implicitHeight: Tokens.size.barPill

    readonly property bool panelOpen: ShellState.openPanel === "notifications"
    readonly property bool hasNotifications: Notifications.hasNotifications

    Rectangle {
        anchors.fill: parent
        radius: Tokens.appearance.rounding.full
        color: root.panelOpen ? Surfaces.active : Surfaces.pill.color

        MaterialIcon {
            id: icon

            anchors.centerIn: parent
            text: "notifications"
            fill: root.panelOpen ? 1 : 0

            Binding {
                target: icon
                property: "color"
                value: Theme.primary
                when: !beepMotion.running
                restoreMode: Binding.RestoreBinding
            }

            BeepMotion {
                id: beepMotion
                running: root.hasNotifications
                target: icon
            }
        }

        StateLayer {
            anchors.fill: parent
            radius: Tokens.appearance.rounding.full
            uiName: "Notifications"
            onClicked: ShellState.toggle("notifications")
        }
    }

    // Count badge once there's more than one; the beep already says "some".
    Rectangle {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: -2
        anchors.topMargin: -2
        visible: Notifications.count > 1
        implicitWidth: Math.max(Tokens.size.counter, badgeLabel.implicitWidth + 2 * Tokens.appearance.spacing.tiny)
        implicitHeight: Tokens.size.counter
        radius: Tokens.appearance.rounding.full
        color: Theme.primary

        StyledText {
            id: badgeLabel
            anchors.centerIn: parent
            text: Notifications.count > 99 ? "99+" : Notifications.count
            color: Theme.on_primary
            font.pointSize: Tokens.appearance.fontSize.tiny
            font.weight: Font.DemiBold
        }
    }
}
