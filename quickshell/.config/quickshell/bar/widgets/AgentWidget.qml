pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

import Quickshell

import qs.bar.widgets.agents
import qs.components
import qs.services
import qs.style
import qs.style.motions

// Robot + one glyph per running agent. The robot toggles the agents
// workspace and beeps while any agent needs you; each glyph shows what its
// agent is doing and jumps to it. Right click anywhere: list + "New agent".
StyledRect {
    id: root

    readonly property int maxGlyphs: 5
    readonly property var shown: Agents.agents.slice(0, root.maxGlyphs)
    readonly property int overflow: Math.max(0, Agents.agents.length - root.maxGlyphs)

    property bool menuOpen: false

    Layout.alignment: Qt.AlignVCenter
    implicitHeight: Tokens.size.barPill
    implicitWidth: row.implicitWidth
    clip: true
    // The whole pill lights up while the workspace is open, like the robot
    // alone used to.
    color: Agents.workspaceOpen ? Surfaces.active : Surfaces.pill.color

    Behavior on implicitWidth {
        Anim { type: Anim.Resize }
    }

    Row {
        id: row

        anchors.verticalCenter: parent.verticalCenter
        // With glyphs every icon sits in a 24px slot; the padding keeps the
        // ends as far from the pill's edge as the icons are from each other.
        leftPadding: root.shown.length > 0 ? Tokens.appearance.spacing.tiny : 0
        rightPadding: root.shown.length > 0 ? Tokens.appearance.spacing.extraSmall : 0

        // The robot: unchanged look and behaviour, always there as the entry
        // point (toggle / launch), even with no agent running.
        Item {
            // A 32px circle alone; next to glyphs it takes the same 24px slot
            // they do, so all the gaps between icons match.
            implicitWidth: root.shown.length > 0 ? Tokens.size.controlTiny : Tokens.size.barPill
            implicitHeight: Tokens.size.barPill

            Behavior on implicitWidth {
                Anim { type: Anim.Resize }
            }

            MaterialIcon {
                id: robot

                readonly property bool beeping: Agents.needsAttention || Agents.workspaceUrgent

                anchors.centerIn: parent
                text: "robot_2"
                color: Theme.primary
                fill: Agents.workspaceOpen ? 1 : 0

                BeepMotion {
                    running: robot.beeping
                    target: robot
                }
            }

            StateLayer {
                anchors.fill: parent
                effectColor: Theme.primary
                radius: Tokens.appearance.rounding.full
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                uiName: "Agents"

                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton)
                        root.menuOpen = !root.menuOpen;
                    else
                        Agents.toggleWorkspace();
                }
            }
        }

        Repeater {
            // Keyed by address so a state change updates the glyph in place
            // instead of recreating it (and replaying its entry animation).
            model: ScriptModel {
                values: root.shown
                objectProp: "address"
            }

            AgentGlyph {
                onMenuRequested: root.menuOpen = !root.menuOpen
            }
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.overflow > 0
            leftPadding: Tokens.appearance.padding.smaller
            text: `+${root.overflow}`
            color: Theme.outline
            font.pointSize: Tokens.appearance.fontSize.small
        }
    }

    Connections {
        target: Agents

        function onMenuRequested(): void {
            root.menuOpen = !root.menuOpen;
        }
    }

    AgentsMenu {
        anchorItem: root
        open: root.menuOpen
        onCloseRequested: root.menuOpen = false
    }
}
