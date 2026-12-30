pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

import qs.components
import qs.services
import qs.style
import qs.style.motions

// What is being asked and by which action, the password field, and the answer.
FocusScope {
    id: root


    implicitHeight: column.implicitHeight

    function reset(): void {
        input.text = "";
        input.revealed = false;
        input.focusInput();
    }

    function submit(): void {
        // An empty attempt would still count towards PAM's lockout.
        if (input.text !== "")
            Polkit.submit(input.text);
    }

    Keys.onEscapePressed: Polkit.cancel()

    Connections {
        target: Polkit

        function onFailed(): void {
            input.text = "";
            input.revealed = false;
            input.focusInput();
            shake.restart();
        }

        // Answered: don't keep the password around while fading out.
        function onActiveChanged(): void {
            if (!Polkit.active)
                input.text = "";
        }
    }

    ColumnLayout {
        id: column

        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Tokens.appearance.spacing.small

        MaterialIcon {
            id: lock

            Layout.alignment: Qt.AlignHCenter
            text: "lock"
            fill: 1
            color: Theme.primary
            font.pointSize: Tokens.appearance.fontSize.extraLarge

            BusyPulse {
                target: lock
                running: Polkit.checking
            }
        }

        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: qsTr("Authentication required")
            font.pointSize: Tokens.appearance.fontSize.large
            font.weight: Font.DemiBold
        }

        // The requester's own words, as plain text (StyledText never renders markup).
        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 6
            elide: Text.ElideRight
            text: Polkit.message
            color: Theme.on_surface_variant
        }

        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideMiddle
            text: Polkit.actionId
            color: Theme.outline
            font.pointSize: Tokens.appearance.fontSize.smaller
        }

        TextField {
            id: input

            Layout.fillWidth: true
            Layout.topMargin: Tokens.appearance.spacing.smaller
            large: true
            readOnly: Polkit.checking
            secret: !Polkit.responseVisible
            placeholder: Polkit.prompt || qsTr("Password")
            onAccepted: root.submit()

            transform: Translate {
                id: offset
            }

            SequentialAnimation {
                id: shake
                NumberAnimation { target: offset; property: "x"; to: -8; duration: 50 }
                NumberAnimation { target: offset; property: "x"; to: 8; duration: 80 }
                NumberAnimation { target: offset; property: "x"; to: -4; duration: 70 }
                NumberAnimation { target: offset; property: "x"; to: 0; duration: 60 }
            }

            IconButton {
                visible: !Polkit.responseVisible
                icon: input.revealed ? "visibility_off" : "visibility"
                label: input.revealed ? qsTr("Hide password") : qsTr("Show password")
                onClicked: input.revealed = !input.revealed
            }
        }

        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
            visible: text !== ""
            text: Polkit.checking ? qsTr("Checking…") : Polkit.notice
            color: !Polkit.checking && Polkit.noticeIsError ? Theme.error : Theme.on_surface_variant
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.appearance.spacing.smaller
            spacing: Tokens.appearance.spacing.smaller

            // Whose password. A click moves to the next one when there are more.
            Item {
                Layout.fillWidth: true
                implicitHeight: Tokens.size.row

                StyledText {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    text: Polkit.userName
                    color: Polkit.canSwitchUser ? Theme.primary : Theme.on_surface_variant
                }

                StateLayer {
                    visible: Polkit.canSwitchUser
                    radius: Tokens.appearance.rounding.small
                    onClicked: {
                        Polkit.switchUser();
                        root.reset();
                    }
                }
            }

            ActionButton {
                tonal: true
                text: qsTr("Cancel")
                onClicked: Polkit.cancel()
            }

            ActionButton {
                text: qsTr("Authenticate")
                enabled: input.text !== "" && !Polkit.checking
                onClicked: root.submit()
            }
        }
    }
}
