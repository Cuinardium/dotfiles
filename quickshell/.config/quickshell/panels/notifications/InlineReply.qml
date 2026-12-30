pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Services.Notifications
import qs.components

// Reply field that unfolds under the actions. The window hosting the card has
// to hand it keyboard focus while it's open (see NotificationToast).
Expander {
    id: root

    required property Notification notification

    signal closeRequested()

    onOpenChanged: {
        if (root.open)
            input.focusInput();
        else
            input.text = "";
    }

    function send(): void {
        const text = input.text.trim();
        if (text === "" || !root.notification)
            return;
        root.notification.sendInlineReply(text);
        input.text = "";
        root.closeRequested();
    }

    TextField {
        id: input

        width: parent.width
        placeholder: root.notification?.inlineReplyPlaceholder || qsTr("Reply")
        onAccepted: root.send()
        onKeyPressed: event => {
            if (event.key !== Qt.Key_Escape)
                return;
            root.closeRequested();
            event.accepted = true;
        }

        IconButton {
            icon: "send"
            label: qsTr("Send")
            enabled: input.text.trim().length > 0
            onClicked: root.send()
        }
    }
}
