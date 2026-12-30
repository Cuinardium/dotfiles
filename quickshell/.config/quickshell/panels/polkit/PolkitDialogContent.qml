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

    property bool revealed: false

    implicitHeight: column.implicitHeight

    function reset(): void {
        input.text = "";
        root.revealed = false;
        input.forceActiveFocus();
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
            root.revealed = false;
            input.forceActiveFocus();
            shake.restart();
        }

        // Answered: don't keep the password around while fading out.
        function onActiveChanged(): void {
            if (!Polkit.active)
                input.text = "";
        }
    }

    component Pill: StyledRect {
        id: pill

        property alias label: pillText.text
        property bool filled: false

        signal clicked

        implicitWidth: pillText.implicitWidth + Tokens.appearance.spacing.larger * 2
        implicitHeight: 36
        color: pill.filled ? Theme.primary : Qt.alpha(Theme.primary, 0.12)
        opacity: pill.enabled ? 1 : 0.38

        Accessible.role: Accessible.Button
        Accessible.name: pill.label

        StyledText {
            id: pillText
            anchors.centerIn: parent
            color: pill.filled ? Theme.on_primary : Theme.primary
            font.weight: Font.DemiBold
        }

        StateLayer {
            radius: Tokens.appearance.rounding.full
            effectColor: pillText.color
            onClicked: pill.clicked()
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

            // Busy: the same scale pulse as the bar's widgets.
            SequentialAnimation on scale {
                running: Polkit.checking
                loops: Animation.Infinite
                alwaysRunToEnd: true
                NumberAnimation { to: 0.85; duration: 450; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: 450; easing.type: Easing.InOutSine }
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

        StyledRect {
            id: field

            Layout.fillWidth: true
            Layout.topMargin: Tokens.appearance.spacing.smaller
            implicitHeight: 44
            color: Qt.alpha(Theme.primary, 0.12)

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

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Tokens.appearance.spacing.normal
                anchors.rightMargin: Tokens.appearance.spacing.smaller
                spacing: Tokens.appearance.spacing.smaller

                TextInput {
                    id: input

                    Layout.fillWidth: true
                    verticalAlignment: TextInput.AlignVCenter
                    focus: true
                    clip: true
                    readOnly: Polkit.checking
                    echoMode: root.revealed || Polkit.responseVisible ? TextInput.Normal : TextInput.Password
                    passwordCharacter: "•"
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    color: Theme.on_surface
                    opacity: Polkit.checking ? 0.5 : 1
                    selectionColor: Qt.alpha(Theme.primary, 0.4)
                    font.pointSize: Tokens.appearance.fontSize.normal
                    font.family: Tokens.appearance.fontFamily.sans

                    Accessible.role: Accessible.EditableText
                    Accessible.passwordEdit: input.echoMode === TextInput.Password
                    Accessible.name: placeholder.text

                    onAccepted: root.submit()

                    StyledText {
                        id: placeholder
                        anchors.verticalCenter: parent.verticalCenter
                        text: Polkit.prompt || qsTr("Password")
                        color: Theme.on_surface_variant
                        visible: !input.text
                    }
                }

                IconButton {
                    visible: !Polkit.responseVisible
                    icon: root.revealed ? "visibility_off" : "visibility"
                    label: root.revealed ? qsTr("Hide password") : qsTr("Show password")
                    onClicked: root.revealed = !root.revealed
                }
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
                implicitHeight: 36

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

            Pill {
                label: qsTr("Cancel")
                onClicked: Polkit.cancel()
            }

            Pill {
                label: qsTr("Authenticate")
                filled: true
                enabled: input.text !== "" && !Polkit.checking
                onClicked: root.submit()
            }
        }
    }
}
