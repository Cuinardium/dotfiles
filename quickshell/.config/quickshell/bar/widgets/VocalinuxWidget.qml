pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

import qs.bar.widgets.vocalinux
import qs.components
import qs.services
import qs.style
import qs.style.motions

StyledRect {
    id: root

    Layout.alignment: Qt.AlignVCenter
    implicitWidth: Tokens.size.barPill
    implicitHeight: Tokens.size.barPill
    visible: Vocalinux.running

    property bool menuOpen: false

    color: Vocalinux.active ? Surfaces.active : Surfaces.pill.color

    Accessible.role: Accessible.Button
    Accessible.name: qsTr("Voice typing")

    MaterialIcon {
        id: icon

        anchors.centerIn: parent
        text: Vocalinux.processing ? "graphic_eq" : "mic"
        color: Vocalinux.active ? Theme.primary : Theme.outline
        fill: Vocalinux.listening ? 1 : 0

        Behavior on color {
            Anim { type: Anim.Tint }
        }

        SwapMotion on text {
            item: icon
        }
    }

    // SwapMotion already owns icon.opacity, so the busy pulse drives scale.
    BusyPulse {
        target: icon
        running: Vocalinux.processing
    }

    StateLayer {
        anchors.fill: parent
        radius: Tokens.appearance.rounding.full
        effectColor: Theme.primary
        uiName: "Voice typing"
        onClicked: Vocalinux.toggle()
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        // Right clicks land here, on top of the layer above.
        readonly property string uiName: "Voice typing menu"

        onPressed: root.menuOpen = !root.menuOpen
    }

    VocalinuxMenu {
        anchorItem: root
        open: root.menuOpen
        onCloseRequested: root.menuOpen = false
    }
}
