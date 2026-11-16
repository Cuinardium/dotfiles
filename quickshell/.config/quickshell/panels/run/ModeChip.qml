pragma ComponentBehavior: Bound
import QtQuick

import qs.components
import qs.style
import qs.style.motions

// The search pill's leading icon. In apps mode it's the plain search glyph;
// other modes grow it into a tinted chip with the mode's name.
Item {
    id: root

    // "apps" | "calc" | "clipboard" | "agents"
    required property string mode

    readonly property bool chip: root.mode !== "apps"
    readonly property var icons: ({
            apps: "search",
            calc: "calculate",
            clipboard: "content_paste",
            agents: "smart_toy"
        })
    readonly property var labels: ({
            apps: "",
            calc: "Calc",
            clipboard: "Clipboard",
            agents: "Agents"
        })

    readonly property int pad: Tokens.appearance.padding.normal

    implicitHeight: 30
    implicitWidth: root.chip ? row.implicitWidth + 2 * root.pad : icon.implicitWidth
    clip: true

    Behavior on implicitWidth {
        Anim {
            type: Anim.DefaultSpatial
        }
    }

    StyledRect {
        anchors.fill: parent
        radius: Tokens.appearance.rounding.full
        color: Qt.alpha(Theme.primary, 0.18)
        opacity: root.chip ? 1 : 0

        Behavior on opacity {
            Anim {
                type: Anim.StandardSmall
            }
        }
    }

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        x: root.chip ? root.pad : 0
        spacing: Tokens.appearance.spacing.smaller / 2

        Behavior on x {
            Anim {
                type: Anim.DefaultSpatial
            }
        }

        MaterialIcon {
            id: icon
            anchors.verticalCenter: parent.verticalCenter
            text: root.icons[root.mode] ?? "search"
            color: Theme.primary
            fill: root.chip ? 1 : 0

            SwapMotion on text {
                item: icon
            }
        }

        StyledText {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            // Keeps the last label while the chip shrinks back to the icon.
            property string shown: ""
            text: label.shown
            color: Theme.primary
            font.pointSize: Tokens.appearance.fontSize.small
            font.weight: Font.DemiBold
            opacity: root.chip ? 1 : 0

            Binding on shown {
                when: root.chip
                value: root.labels[root.mode] ?? ""
                restoreMode: Binding.RestoreNone
            }
            Behavior on opacity {
                Anim {
                    type: Anim.StandardSmall
                }
            }
        }
    }
}
