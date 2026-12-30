pragma ComponentBehavior: Bound
import QtQuick

import qs.components
import qs.services
import qs.services.launcher
import qs.style

// Which agent to start: Claude Code, OpenCode or pi.
Rectangle {
    id: root

    signal picked

    implicitWidth: row.implicitWidth + 6
    implicitHeight: 34
    radius: Tokens.appearance.rounding.full
    color: Qt.alpha(Theme.primary, 0.1)

    Item {
        anchors.fill: parent
        anchors.margins: 3

        SlidingPill {
            readonly property int index: Agents.kinds.indexOf(AgentsLaunch.kind)
            // Through `count`: itemAt() doesn't notify.
            target: index >= 0 && index < repeater.count ? repeater.itemAt(index) : null
            height: parent.height
            color: Theme.primary
        }

        Row {
            id: row
            height: parent.height

            Repeater {
                id: repeater
                model: Agents.kinds

                Item {
                    id: chip
                    required property string modelData
                    readonly property bool selected: chip.modelData === AgentsLaunch.kind
                    readonly property color ink: chip.selected ? Theme.on_primary : Theme.on_surface_variant

                    width: content.implicitWidth + 2 * Tokens.appearance.padding.normal
                    height: row.height

                    Accessible.role: Accessible.RadioButton
                    Accessible.name: Agents.kindNames[chip.modelData]
                    Accessible.checked: chip.selected

                    Row {
                        id: content
                        anchors.centerIn: parent
                        spacing: 4

                        AgentIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            kind: chip.modelData
                            color: chip.ink
                            size: 15
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: chip.modelData === "claude" ? "Claude" : Agents.kindNames[chip.modelData]
                            color: chip.ink
                            font.pointSize: Tokens.appearance.fontSize.smaller
                            font.weight: Font.Medium
                        }
                    }

                    StateLayer {
                        radius: Tokens.appearance.rounding.full
                        effectColor: chip.ink
                        uiName: Agents.kindNames[chip.modelData]
                        onClicked: {
                            AgentsLaunch.pick(chip.modelData);
                            root.picked();
                        }
                    }
                }
            }
        }
    }
}
