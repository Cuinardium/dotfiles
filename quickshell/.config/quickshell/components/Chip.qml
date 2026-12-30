pragma ComponentBehavior: Bound
import QtQuick

import qs.style

// One choice of a ChipGroup or a TabStrip. The mark under the selected one is
// theirs, so it can slide.
Item {
    id: root

    property string text: ""
    property string icon: ""
    property bool iconFilled: root.selected
    // The icon in colour though the chip isn't selected.
    property bool iconActive: false
    // An agent's glyph instead of an icon: its kind.
    property string agent: ""
    // After the text, dimmed: the key that types its way here.
    property string hint: ""
    property bool dot: false
    property bool selected: false
    // On a solid mark, rather than a tinted one.
    property bool solid: false
    // What it is called, when the text is short for it.
    property string name: root.text
    property alias acceptsWheel: layer.acceptsWheel

    readonly property real contentWidth: row.implicitWidth
    readonly property color ink: root.selected ? (root.solid ? Theme.on_primary : Theme.primary) : Theme.on_surface_variant

    signal clicked

    implicitWidth: row.implicitWidth + 2 * Tokens.appearance.padding.larger
    implicitHeight: Tokens.size.chip

    Accessible.role: Accessible.RadioButton
    Accessible.name: root.name
    Accessible.checked: root.selected

    // As wide as when selected, so selecting it doesn't nudge the others.
    TextMetrics {
        id: selectedText
        text: root.text
        font.family: label.font.family
        font.pointSize: label.font.pointSize
        font.weight: Font.DemiBold
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Tokens.appearance.spacing.snug

        MaterialIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.icon !== ""
            text: root.icon
            fill: root.iconFilled ? 1 : 0
            color: root.iconActive && !root.selected ? Theme.primary : root.ink
            font.pointSize: Tokens.appearance.fontSize.normal
        }
        Loader {
            anchors.verticalCenter: parent.verticalCenter
            active: root.agent !== ""
            visible: active
            sourceComponent: AgentIcon {
                kind: root.agent
                color: root.ink
                size: Tokens.size.glyph
            }
        }
        StyledText {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            width: Math.ceil(selectedText.advanceWidth)
            horizontalAlignment: Text.AlignHCenter
            text: root.text
            color: root.ink
            font.weight: root.selected ? Font.DemiBold : Font.Normal
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.hint !== ""
            text: root.hint
            color: root.ink
            opacity: Surfaces.dimOpacity
            font.weight: Font.DemiBold
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.dot
            width: 6
            height: 6
            radius: height / 2
            color: Theme.primary
        }
    }

    StateLayer {
        id: layer
        radius: Tokens.appearance.rounding.full
        effectColor: root.solid ? root.ink : Theme.primary
        uiName: root.name
        onClicked: root.clicked()
    }
}
