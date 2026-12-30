import QtQuick
import qs.style
import qs.style.motions
import qs.components
import qs.services
import qs

Item {
    id: root

    implicitWidth: 32
    implicitHeight: 32

    readonly property bool panelOpen: ShellState.openPanel === "notifications"
    readonly property bool hasNotifications: Notifications.hasNotifications

    Rectangle {
        anchors.fill: parent
        radius: Tokens.appearance.rounding.full
        color: root.panelOpen ? Qt.alpha(Theme.primary, 0.24) : Qt.alpha(Theme.background, 0.24)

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
        implicitWidth: Math.max(14, badgeLabel.implicitWidth + 6)
        implicitHeight: 14
        radius: Tokens.appearance.rounding.full
        color: Theme.primary

        StyledText {
            id: badgeLabel
            anchors.centerIn: parent
            text: Notifications.count > 99 ? "99+" : Notifications.count
            color: Theme.on_primary
            font.pointSize: Tokens.appearance.fontSize.smaller - 3
            font.weight: Font.DemiBold
        }
    }
}
