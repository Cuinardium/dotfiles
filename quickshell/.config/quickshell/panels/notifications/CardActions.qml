pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Services.Notifications
import qs.style

// Action pills, plus a "Reply" pill for notifications with an inline reply.
// The "default" action has no pill: clicking the card body runs it.
// Flow wraps buttons to the next line when they overflow the card width.
Flow {
    id: root

    required property Notification notification
    property bool replyOpen: false

    signal replyToggled()

    readonly property var actions: (root.notification?.actions ?? []).filter(a => a.identifier !== "default")
    readonly property bool hasReply: root.notification?.hasInlineReply ?? false

    visible: root.actions.length > 0 || root.hasReply
    spacing: Tokens.appearance.spacing.smaller

    Repeater {
        model: root.actions

        NotificationActionButton {
            required property NotificationAction modelData
            action: modelData
            iconMode: root.notification?.hasActionIcons ?? false
        }
    }

    NotificationActionButton {
        visible: root.hasReply
        label: qsTr("Reply")
        materialIcon: "reply"
        active: root.replyOpen
        onClicked: root.replyToggled()
    }
}
