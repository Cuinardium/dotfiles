pragma ComponentBehavior: Bound
import QtQuick

import qs.components
import qs.services.launcher
import qs.style

// The launcher's modes, each with the prefix that types its way there.
Item {
    id: root

    signal picked

    readonly property var modes: [
        { mode: "apps", icon: "apps", label: qsTr("Apps"), prefix: "" },
        { mode: "agents", icon: "smart_toy", label: qsTr("Agents"), prefix: ">" },
        { mode: "clipboard", icon: "content_paste", label: qsTr("Clipboard"), prefix: ";" },
        { mode: "calc", icon: "calculate", label: qsTr("Calc"), prefix: "=" }
    ]

    function cycle(step: int): void {
        const n = root.modes.length;
        const i = root.modes.findIndex(m => m.mode === Launcher.mode);
        Launcher.setMode(root.modes[(i + step + n) % n].mode);
    }

    implicitWidth: row.implicitWidth
    implicitHeight: 32

    SlidingPill {
        readonly property int index: root.modes.findIndex(m => m.mode === Launcher.mode)
        target: index >= 0 && index < repeater.count ? repeater.itemAt(index) : null
        height: root.height
    }

    Row {
        id: row
        height: root.height
        spacing: 2

        Repeater {
            id: repeater
            model: root.modes

            Item {
                id: tab
                required property var modelData
                readonly property bool selected: tab.modelData.mode === Launcher.mode
                readonly property color ink: tab.selected ? Theme.primary : Theme.on_surface_variant

                width: content.implicitWidth + 2 * Tokens.appearance.padding.large
                height: row.height

                Accessible.role: Accessible.PageTab
                Accessible.name: tab.modelData.label

                Row {
                    id: content
                    anchors.centerIn: parent
                    spacing: 5

                    MaterialIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: tab.modelData.icon
                        fill: tab.selected ? 1 : 0
                        color: tab.ink
                        font.pointSize: Tokens.appearance.fontSize.normal
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: tab.modelData.label
                        color: tab.ink
                        font.pointSize: Tokens.appearance.fontSize.smaller
                        font.weight: Font.Medium
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: tab.modelData.prefix !== ""
                        text: tab.modelData.prefix
                        color: tab.ink
                        opacity: 0.6
                        font.pointSize: Tokens.appearance.fontSize.smaller
                        font.weight: Font.DemiBold
                    }
                }

                StateLayer {
                    radius: Tokens.appearance.rounding.full
                    effectColor: Theme.primary
                    uiName: tab.modelData.label
                    onClicked: {
                        if (!tab.selected)
                            Launcher.setMode(tab.modelData.mode);
                        root.picked();
                    }
                }
            }
        }
    }
}
