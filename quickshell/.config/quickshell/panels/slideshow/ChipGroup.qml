pragma ComponentBehavior: Bound
import QtQuick

import qs.components
import qs.style
import qs.style.motions

// A row of text choices with one picked; the tinted pill slides to it.
Item {
    id: root

    required property var options
    property string current: ""

    signal picked(string value)

    readonly property int currentIndex: root.options.indexOf(root.current)
    readonly property int pad: Tokens.appearance.padding.large

    implicitHeight: 28
    implicitWidth: row.implicitWidth

    Rectangle {
        id: pill
        readonly property Item target: root.currentIndex >= 0 ? repeater.itemAt(root.currentIndex) : null
        // No slide on the first placement (the pill would fly in from 0).
        property bool animate: false

        visible: pill.target !== null
        x: pill.target?.x ?? 0
        width: pill.target?.width ?? 0
        height: root.height
        radius: Tokens.appearance.rounding.full
        color: Qt.alpha(Theme.primary, 0.18)

        onTargetChanged: Qt.callLater(() => pill.animate = pill.target !== null)

        Behavior on x {
            enabled: pill.animate
            Anim {
                type: Anim.FastSpatial
            }
        }
        Behavior on width {
            enabled: pill.animate
            Anim {
                type: Anim.FastSpatial
            }
        }
    }

    Row {
        id: row
        height: root.height
        spacing: 2

        Repeater {
            id: repeater
            model: root.options

            Item {
                id: chip
                required property string modelData
                required property int index
                readonly property bool selected: chip.index === root.currentIndex

                width: label.implicitWidth + 2 * root.pad
                height: row.height

                StyledText {
                    id: label
                    anchors.centerIn: parent
                    text: chip.modelData
                    color: chip.selected ? Theme.primary : Theme.on_surface_variant
                    font.pointSize: Tokens.appearance.fontSize.small
                    font.weight: chip.selected ? Font.DemiBold : Font.Normal
                }

                StateLayer {
                    radius: Tokens.appearance.rounding.full
                    effectColor: Theme.primary
                    onClicked: root.picked(chip.modelData)
                }
            }
        }
    }
}
