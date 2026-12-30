pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import qs.style
import qs.components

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

        ActionButton {
            required property NotificationAction modelData
            tonal: true
            compact: true
            text: modelData?.text ?? ""
            // The action's identifier is then an icon's name, if the theme has it.
            image: root.notification?.hasActionIcons ? Quickshell.iconPath(modelData?.identifier ?? "", true) : ""
            onClicked: modelData?.invoke()
        }
    }

    ActionButton {
        visible: root.hasReply
        tonal: true
        compact: true
        text: qsTr("Reply")
        icon: "reply"
        active: root.replyOpen
        onClicked: root.replyToggled()
    }
}
