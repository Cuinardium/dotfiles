pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts

import qs.bar.widgets.workspace
import qs.bar.widgets
import qs.components
import qs.style
import qs

Scope {
    required property string primaryScreen

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: bar
            visible: ShellState.barVisible;

            required property var modelData
            readonly property bool isPrimary: modelData.name === primaryScreen

            readonly property var hyprland_monitor: {
                // If the screen data isn't fully loaded yet, wait.
                if (!modelData || !modelData.name)
                    return null;

                return Hyprland.monitors.values.find(m => {
                    // If Hyprland hasn't fully broadcast this monitor yet, skip it.
                    if (!m || !m.name)
                        return false;

                    // Strip hyphens to ensure a perfect match (e.g., DP-1 vs DP1)
                    let hName = m.name.replace(/-/g, "").toLowerCase();
                    let qName = modelData.name.replace(/-/g, "").toLowerCase();
                    return hName === qName;
                }) || null;
            }

            screen: modelData
            anchors {
                top: true
                left: true
                right: true
            }
            implicitHeight: Tokens.size.bar
            color: "transparent"

            UiWindow {
                name: `bar:${bar.modelData?.name ?? ""}`
                level: 0
            }

            Loader {
                anchors.fill: parent
                // Matches Hyprland's gaps_out (left/right = 10) so the outer pills
                // line up with the window borders.
                anchors.leftMargin: Tokens.appearance.padding.normal
                anchors.rightMargin: Tokens.appearance.padding.normal

                sourceComponent: isPrimary ? primaryBarContent : secondaryBarContent
                property var monitorBridge: bar.hyprland_monitor
            }
        }
    }

    // ==========================================
    // 🎨 LAYOUT DEFINITIONS
    // ==========================================

    Component {
        id: primaryBarContent

        Item {
            id: primaryRoot

            property var localMonitor: parent.monitorBridge

            RowLayout {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.appearance.spacing.larger

                PowerButton {
                }
                ResourcesWidget {
                }
                StereoWidget {}

                // Voice typing + agents: same semantic group, so they sit closer
                RowLayout {
                    spacing: Tokens.appearance.spacing.smaller

                    VocalinuxWidget {}
                    AgentWidget {}
                }
            }


            WorkspacesWidget {
                anchors.centerIn: parent
                monitor: primaryRoot.localMonitor
            }

            RowLayout {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                spacing: Tokens.appearance.spacing.small

                PrivacyWidget {}
                ConnectivityWidget {}
                NotificationButton {}
                ClockWidget {}
            }
        }
    }

    Component {
        id: secondaryBarContent

        Item {
            id: secondaryRoot

            property var localMonitor: parent.monitorBridge

            WorkspacesWidget {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                monitor: secondaryRoot.localMonitor
            }

            ClockWidget {
                showDate: false
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
}
