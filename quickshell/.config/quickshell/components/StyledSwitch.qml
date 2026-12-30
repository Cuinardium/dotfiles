pragma ComponentBehavior: Bound
import QtQuick
import qs.style
import qs.style.motions

// Material 3 switch. `checked` is bound by the owner; the switch only asks to
// change it through `toggled`, so the binding survives a click.
Item {
    id: root

    property bool checked: false
    // See StateLayer.uiName.
    property string uiName: ""

    signal toggled()

    implicitWidth: 52
    implicitHeight: 32
    opacity: root.enabled ? 1 : 0.38

    Accessible.role: Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked: root.checked

    Rectangle {
        id: track

        anchors.fill: parent
        radius: Tokens.appearance.rounding.full
        color: root.checked ? Theme.primary : Qt.alpha(Theme.on_surface, 0.08)
        border.width: root.checked ? 0 : 2
        border.color: Theme.outline

        Behavior on color {
            Anim { type: Anim.StandardSmall }
        }

        Rectangle {
            id: thumb

            // Spec proportions at 52×32: 16px off, 24px on.
            readonly property real sizeOff: track.height / 2
            readonly property real sizeOn: track.height * 0.75
            property real size: root.checked ? thumb.sizeOn : thumb.sizeOff

            width: thumb.size
            height: thumb.size
            radius: thumb.size / 2
            anchors.verticalCenter: parent.verticalCenter
            // From the final sizes, so x doesn't retarget while the size animates.
            x: root.checked ? track.width - thumb.sizeOn - (track.height - thumb.sizeOn) / 2 : (track.height - thumb.sizeOff) / 2
            color: root.checked ? Theme.on_primary : Theme.outline

            Behavior on x {
                Anim { type: Anim.FastSpatial }
            }
            Behavior on size {
                Anim { type: Anim.FastSpatial }
            }
            Behavior on color {
                Anim { type: Anim.StandardSmall }
            }
        }
    }

    StateLayer {
        anchors.fill: parent
        radius: Tokens.appearance.rounding.full
        effectColor: root.checked ? Theme.on_primary : Theme.on_surface
        onClicked: root.toggled()
    }
}
