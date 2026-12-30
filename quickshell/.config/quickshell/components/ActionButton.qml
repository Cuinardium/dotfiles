pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Widgets

import qs.components
import qs.style
import qs.style.motions

// A button with words on it: solid for the main action of its panel, `tonal`
// for the others, and `compact` for the ones inside a card.
Item {
    id: root

    property string icon: ""
    property string text: ""
    // A themed icon to show instead of the text.
    property string image: ""
    property bool tonal: false
    property bool compact: false
    // What it opens is open.
    property bool active: false
    // Something it started is still running: the icon pulses.
    property bool busy: false

    readonly property color ink: root.tonal ? Theme.primary : Theme.on_primary

    signal clicked

    implicitHeight: root.compact ? Tokens.size.controlSmall : Tokens.size.control
    implicitWidth: (root.image !== "" ? Tokens.size.glyph : row.implicitWidth) + 2 * (root.compact ? Tokens.appearance.padding.normal : Tokens.appearance.spacing.large)
    opacity: root.enabled ? 1 : Surfaces.disabledOpacity

    Accessible.role: Accessible.Button
    Accessible.name: root.text

    StyledRect {
        anchors.fill: parent
        radius: Tokens.appearance.rounding.full
        color: !root.tonal ? Theme.primary : root.active ? Surfaces.active : Surfaces.tonal
    }

    IconImage {
        anchors.centerIn: parent
        implicitSize: Tokens.size.glyph
        visible: root.image !== ""
        source: root.image
    }

    Row {
        id: row
        anchors.centerIn: parent
        visible: root.image === ""
        spacing: root.compact ? Tokens.appearance.spacing.extraSmall : Tokens.appearance.spacing.snug

        MaterialIcon {
            id: glyph
            anchors.verticalCenter: parent.verticalCenter
            visible: text !== ""
            text: root.busy ? "progress_activity" : root.icon
            fill: 1
            color: root.ink
            font.pointSize: root.compact ? Tokens.appearance.fontSize.small : Tokens.appearance.fontSize.normal

            BusyPulse {
                target: glyph
                running: root.busy
            }
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: root.ink
            font.pointSize: root.compact ? Tokens.appearance.fontSize.smaller : Tokens.appearance.fontSize.small
            font.weight: root.compact ? Font.Normal : Font.DemiBold
        }
    }

    StateLayer {
        radius: Tokens.appearance.rounding.full
        effectColor: root.ink
        onClicked: root.clicked()
    }
}
