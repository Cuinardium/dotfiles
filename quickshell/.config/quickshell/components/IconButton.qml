pragma ComponentBehavior: Bound
import QtQuick
import qs.style
import qs.style.motions

// Round icon-only button; `tonal` gives it a background and `active` a solid
// one, for something switched on.
Item {
    id: root

    property alias icon: glyph.text
    property alias fill: glyph.fill
    property alias iconColor: glyph.color
    property alias iconItem: glyph
    property alias iconSize: glyph.font.pointSize
    property real size: Tokens.size.controlSmall
    property bool tonal: false
    property bool active: false
    property color backdrop: root.active ? Theme.primary : root.tonal ? Surfaces.tonal : "transparent"
    property string label: ""

    signal clicked()

    implicitWidth: root.size
    implicitHeight: root.size
    opacity: root.enabled ? 1 : Surfaces.disabledOpacity

    Accessible.role: Accessible.Button
    Accessible.name: root.label

    StyledRect {
        anchors.fill: parent
        radius: Tokens.appearance.rounding.full
        color: root.backdrop
    }

    MaterialIcon {
        id: glyph

        anchors.centerIn: parent
        fill: root.active ? 1 : 0
        color: root.active ? Theme.on_primary : Theme.primary
        font.pointSize: Tokens.appearance.fontSize.normal

        Behavior on fill {
            Anim { type: Anim.Fade }
        }
    }

    StateLayer {
        anchors.fill: parent
        radius: Tokens.appearance.rounding.full
        effectColor: glyph.color
        onClicked: root.clicked()
    }
}
