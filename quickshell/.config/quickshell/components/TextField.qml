pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

import qs.style
import qs.style.motions

// Every one-line field: a pill with an optional icon, the text, and whatever
// is declared inside it (buttons) at the end.
StyledRect {
    id: root

    property alias text: input.text
    property alias inputActive: input.activeFocus
    property string placeholder: ""
    // What it is for, when the placeholder doesn't tell.
    property string label: root.placeholder
    property string icon: ""
    // The main thing on its panel, rather than a detail of a row.
    property bool large: false
    property bool readOnly: false
    // A password: hidden unless `revealed`.
    property bool secret: false
    property bool revealed: false

    default property alias trailing: extras.data

    signal accepted
    // Every key, before the field uses it: accept the event to keep it.
    signal keyPressed(var event)

    function focusInput(): void {
        input.forceActiveFocus();
    }

    implicitHeight: root.large ? Tokens.size.controlLarge : Tokens.size.control
    color: Surfaces.tonal

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.large ? Tokens.appearance.padding.larger : Tokens.appearance.padding.large
        // As far from the end as from the top, for a round button.
        anchors.rightMargin: extras.implicitWidth > 0 ? (root.height - extras.implicitHeight) / 2 : anchors.leftMargin
        spacing: Tokens.appearance.spacing.smaller

        MaterialIcon {
            id: glyph
            visible: root.icon !== ""
            text: root.icon
            color: Theme.primary
            font.pointSize: root.large ? Tokens.appearance.fontSize.large : Tokens.appearance.fontSize.normal

            SwapMotion on text {
                item: glyph
            }
        }

        TextInput {
            id: input

            Layout.fillWidth: true
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            readOnly: root.readOnly
            opacity: root.readOnly ? Surfaces.dimOpacity : 1
            echoMode: root.secret && !root.revealed ? TextInput.Password : TextInput.Normal
            passwordCharacter: "•"
            inputMethodHints: root.secret ? Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase : Qt.ImhNone
            color: Theme.on_surface
            selectionColor: Surfaces.textSelection
            font.pointSize: root.large ? Tokens.appearance.fontSize.normal : Tokens.appearance.fontSize.small
            font.family: Tokens.appearance.fontFamily.sans

            Accessible.role: Accessible.EditableText
            Accessible.passwordEdit: input.echoMode === TextInput.Password
            Accessible.name: root.label

            onAccepted: root.accepted()
            Keys.onPressed: event => root.keyPressed(event)

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                text: root.placeholder
                color: Theme.on_surface_variant
                font.pointSize: input.font.pointSize
                elide: Text.ElideRight
                visible: !input.text
            }
        }

        RowLayout {
            id: extras
            spacing: Tokens.appearance.spacing.smaller
        }
    }
}
