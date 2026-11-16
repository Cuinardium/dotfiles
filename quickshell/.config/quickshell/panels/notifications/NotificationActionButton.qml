pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications
import qs.style
import qs.style.motions
import qs.components

// One pill button: a notification action (invoked over D-Bus on click), or a
// plain labelled button when `action` is null (the "Reply" pill).
// With `iconMode` the action's identifier is a freedesktop icon name, shown
// instead of the label when the theme has it.
Item {
    id: root

    property NotificationAction action: null
    property string label: root.action?.text ?? ""
    property string materialIcon: ""
    property bool iconMode: false
    property bool active: false

    signal clicked()

    readonly property string iconSource: root.iconMode && root.action ? Quickshell.iconPath(root.action.identifier, true) : ""
    readonly property bool showsIcon: root.iconSource !== ""

    implicitHeight: 26
    implicitWidth: root.showsIcon ? 34 : row.implicitWidth + 16

    Accessible.role: Accessible.Button
    Accessible.name: root.label

    Rectangle {
        anchors.fill: parent
        radius: Tokens.appearance.rounding.small
        color: Qt.alpha(Theme.primary, root.active ? 0.28 : 0.15)

        Behavior on color {
            Anim { type: Anim.StandardSmall }
        }
    }

    IconImage {
        anchors.centerIn: parent
        implicitSize: 16
        visible: root.showsIcon
        source: root.iconSource
    }

    Row {
        id: row
        anchors.centerIn: parent
        visible: !root.showsIcon
        spacing: 4

        MaterialIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.materialIcon !== ""
            text: root.materialIcon
            color: Theme.primary
            font.pointSize: Tokens.appearance.fontSize.small
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: Theme.primary
            font.pointSize: Tokens.appearance.fontSize.smaller
        }
    }

    StateLayer {
        radius: Tokens.appearance.rounding.small
        onClicked: {
            if (root.action)
                root.action.invoke();
            root.clicked();
        }
    }
}
