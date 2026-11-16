pragma ComponentBehavior: Bound
import QtQuick

import qs.components
import qs.style
import qs.style.motions

// A row of choices with one picked; a pill slides to it.
//
// `options` are strings, or {label, icon} for a leading icon; either way an
// option's value (what `current` holds and `picked` sends) is its label.
// `filled`: a segmented control instead (tinted track, solid pill, icons
// filled when picked).
Item {
    id: root

    required property var options
    property string current: ""
    property bool filled: false

    signal picked(string value)

    readonly property var _values: root.options.map(o => typeof o === "string" ? o : o.label)
    readonly property int currentIndex: root._values.indexOf(root.current)
    readonly property int pad: root.filled ? Tokens.appearance.padding.larger : Tokens.appearance.padding.large
    // Track padding around the chips, in filled mode.
    readonly property int inset: root.filled ? 4 : 0

    implicitHeight: 28
    implicitWidth: row.implicitWidth + 2 * root.inset

    Rectangle {
        anchors.fill: parent
        visible: root.filled
        radius: Tokens.appearance.rounding.full
        color: Qt.alpha(Theme.primary, 0.12)
    }

    Item {
        anchors.fill: parent
        anchors.margins: root.inset

        SlidingPill {
            // Through `count`: itemAt() doesn't notify when the chips are
            // (re)created, so the pill would stay unplaced.
            target: root.currentIndex >= 0 && root.currentIndex < repeater.count ? repeater.itemAt(root.currentIndex) : null
            height: parent.height
            color: root.filled ? Theme.primary : Qt.alpha(Theme.primary, 0.18)
        }

        Row {
            id: row
            height: parent.height
            spacing: root.filled ? 0 : 2

            Repeater {
                id: repeater
                model: root.options

                Item {
                    id: chip
                    required property var modelData
                    required property int index
                    readonly property bool selected: chip.index === root.currentIndex
                    readonly property string label: root._values[chip.index] ?? ""
                    readonly property string icon: typeof chip.modelData === "string" ? "" : chip.modelData.icon ?? ""
                    readonly property color ink: chip.selected ? (root.filled ? Theme.on_primary : Theme.primary) : Theme.on_surface_variant

                    width: content.implicitWidth + 2 * root.pad
                    height: row.height

                    Row {
                        id: content
                        anchors.centerIn: parent
                        spacing: 6

                        MaterialIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: chip.icon !== ""
                            text: chip.icon
                            fill: chip.selected ? 1 : 0
                            color: chip.ink
                            font.pointSize: Tokens.appearance.fontSize.normal
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: chip.label
                            color: chip.ink
                            font.pointSize: Tokens.appearance.fontSize.small
                            font.weight: chip.selected && !root.filled ? Font.DemiBold : Font.Normal
                        }
                    }

                    StateLayer {
                        radius: Tokens.appearance.rounding.full
                        effectColor: Theme.primary
                        onClicked: root.picked(chip.label)
                    }
                }
            }
        }
    }
}
