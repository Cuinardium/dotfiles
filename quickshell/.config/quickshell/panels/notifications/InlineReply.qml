pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Notifications
import qs.style
import qs.style.motions
import qs.components

// Reply field that unfolds under the actions. The window hosting the card has
// to hand it keyboard focus while it's open (see NotificationToast).
Item {
    id: root

    required property Notification notification
    property bool open: false

    signal closeRequested()

    implicitHeight: root.open ? 36 : 0
    clip: true
    visible: implicitHeight > 0

    Behavior on implicitHeight {
        Anim { type: Anim.DefaultSpatial }
    }

    onOpenChanged: {
        if (root.open)
            input.forceActiveFocus();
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

    StyledRect {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 36
        radius: Tokens.appearance.rounding.full
        color: Qt.alpha(Theme.primary, 0.12)

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Tokens.appearance.padding.normal
            anchors.rightMargin: 2
            spacing: Tokens.appearance.spacing.smaller

            TextInput {
                id: input

                Layout.fillWidth: true
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.on_surface
                font.pointSize: Tokens.appearance.fontSize.small
                font.family: Tokens.appearance.fontFamily.sans
                clip: true

                Accessible.role: Accessible.EditableText
                Accessible.name: placeholder.text

                StyledText {
                    id: placeholder
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.notification?.inlineReplyPlaceholder || qsTr("Reply")
                    color: Theme.on_surface_variant
                    visible: !parent.text
                }

                onAccepted: root.send()
                Keys.onEscapePressed: root.closeRequested()
            }

            IconButton {
                icon: "send"
                label: qsTr("Send")
                enabled: input.text.trim().length > 0
                onClicked: root.send()
            }
        }
    }
}
