pragma ComponentBehavior: Bound
import QtQuick
import qs.style
import qs.style.motions

// Round icon-only button.
Item {
    id: root

    property alias icon: glyph.text
    property alias fill: glyph.fill
    property alias iconColor: glyph.color
    property alias iconItem: glyph
    property alias iconSize: glyph.font.pointSize
    property real size: 28
    property string label: ""

    signal clicked()

    implicitWidth: root.size
    implicitHeight: root.size
    opacity: root.enabled ? 1 : 0.38

    Accessible.role: Accessible.Button
    Accessible.name: root.label

    MaterialIcon {
        id: glyph

        anchors.centerIn: parent
        color: Theme.primary
        font.pointSize: Tokens.appearance.fontSize.normal

        Behavior on fill {
            Anim { type: Anim.StandardSmall }
        }
    }

    StateLayer {
        anchors.fill: parent
        radius: Tokens.appearance.rounding.full
        effectColor: glyph.color
        onClicked: root.clicked()
    }
}
