pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import Quickshell.Services.Notifications
import qs.style
import qs.services
import qs.components

// [app icon] [⚠?] [app name ···] [3m] [✕]
RowLayout {
    id: root

    required property Notification notification
    property bool isCritical: false

    signal closeClicked()

    readonly property string iconSource: Notifications.iconOf(root.notification)

    spacing: Tokens.appearance.spacing.snug

    Item {
        Layout.preferredWidth: Tokens.size.glyph
        Layout.preferredHeight: Tokens.size.glyph

        IconImage {
            id: appIcon
            anchors.fill: parent
            visible: root.iconSource !== "" && status === Image.Ready
            source: root.iconSource
            mipmap: true
        }

        MaterialIcon {
            anchors.centerIn: parent
            visible: !appIcon.visible
            text: "notifications"
            color: root.isCritical ? Theme.error : Theme.primary
            font.pointSize: Tokens.appearance.fontSize.small
        }
    }

    MaterialIcon {
        visible: root.isCritical
        text: "warning"
        color: Theme.error
        font.pointSize: Tokens.appearance.fontSize.small
    }

    StyledText {
        Layout.fillWidth: true
        text: root.notification?.appName ?? ""
        color: root.isCritical ? Theme.error : Theme.primary
        font.pointSize: Tokens.appearance.fontSize.smaller
        elide: Text.ElideRight
    }

    StyledText {
        text: root.notification ? Notifications.relativeTime(root.notification) : ""
        color: Theme.on_surface_variant
        font.pointSize: Tokens.appearance.fontSize.smaller
    }

    // Fixed 20×20 hit target around the close icon
    Item {
        Layout.preferredWidth: 20
        Layout.preferredHeight: 20

        MaterialIcon {
            anchors.centerIn: parent
            text: "close"
            color: Theme.error
            font.pointSize: Tokens.appearance.fontSize.small
        }

        StateLayer {
            radius: Tokens.appearance.rounding.full
            uiName: `Dismiss ${root.notification?.summary ?? ""}`
            onClicked: root.closeClicked()
        }
    }
}
