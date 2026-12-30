pragma ComponentBehavior: Bound
import QtQuick

import qs.components
import qs.style

// A row of choices with one picked; a mark slides to it.
//
// `options` are strings, or {label, value, name, icon, agent, hint}: `value` is
// what `current` holds and `picked` sends (the label if missing), the rest is
// as in Chip.
// `filled`: a segmented control instead (tinted track, solid mark).
Item {
    id: root

    required property var options
    property string current: ""
    property bool filled: false

    signal picked(string value)

    readonly property var _values: root.options.map(o => typeof o === "string" ? o : o.value ?? o.label)
    readonly property int currentIndex: root._values.indexOf(root.current)
    // Track padding around the chips, in filled mode.
    readonly property int inset: root.filled ? Tokens.appearance.spacing.extraSmall : 0

    implicitHeight: Tokens.size.chip
    implicitWidth: row.implicitWidth + 2 * root.inset

    Rectangle {
        anchors.fill: parent
        visible: root.filled
        radius: Tokens.appearance.rounding.full
        color: Surfaces.tonal
    }

    Item {
        anchors.fill: parent
        anchors.margins: root.inset

        SelectionMark {
            // Through `count`: itemAt() doesn't notify when the chips are
            // (re)created, so the mark would stay unplaced.
            target: root.currentIndex >= 0 && root.currentIndex < repeater.count ? repeater.itemAt(root.currentIndex) : null
            ink: root.filled ? Theme.primary : Surfaces.selected
        }

        Row {
            id: row
            height: parent.height
            spacing: root.filled ? 0 : Tokens.appearance.spacing.tiny

            Repeater {
                id: repeater
                model: root.options

                Chip {
                    id: chip
                    required property var modelData
                    required property int index
                    readonly property var option: typeof chip.modelData === "string" ? { label: chip.modelData } : chip.modelData

                    height: row.height
                    text: chip.option.label
                    name: chip.option.name ?? chip.option.label
                    icon: chip.option.icon ?? ""
                    agent: chip.option.agent ?? ""
                    hint: chip.option.hint ?? ""
                    selected: chip.index === root.currentIndex
                    solid: root.filled
                    onClicked: root.picked(root._values[chip.index])
                }
            }
        }
    }
}
