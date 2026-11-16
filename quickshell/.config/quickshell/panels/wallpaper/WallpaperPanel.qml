pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland

import qs
import qs.style
import qs.style.motions
import qs.components

// Wallpaper picker: glued to the bottom edge like the launcher, but wider.
PanelWindow {
    id: panel

    screen: Quickshell.screens[0]

    anchors.bottom: true

    readonly property bool open: ShellState.menus.wallpaper
    readonly property bool isVisibleOrAnimating: panel.open || slidingContainer.y < panel.totalHeight

    // Portrait screens are narrow: take more of the width there.
    readonly property bool portraitScreen: panel.screen.height > panel.screen.width
    property int totalWidth: panel.screen.width * (panel.portraitScreen ? 0.94 : 0.7)
    property int totalHeight: panel.screen.height * (panel.portraitScreen ? 0.4 : 0.5) + 10
    implicitWidth: totalWidth
    implicitHeight: panel.open || slideAnim.running ? totalHeight : 0

    exclusionMode: ExclusionMode.Ignore
    focusable: true
    color: "transparent"
    visible: isVisibleOrAnimating

    HyprlandFocusGrab {
        active: panel.open
        windows: [panel]
        onCleared: ShellState.menus.wallpaper = false
    }

    Item {
        anchors.fill: parent
        clip: true

        Item {
            id: slidingContainer
            width: panel.totalWidth
            height: panel.totalHeight
            anchors.horizontalCenter: parent.horizontalCenter
            // Slides up from below; 10px down so the overshoot never shows a gap.
            y: panel.open ? 10 : panel.totalHeight

            Behavior on y {
                Anim {
                    id: slideAnim
                    type: Anim.SlowSpatial
                }
            }

            BottomFlaredBackground {
                anchors.fill: parent
                flareRadius: 64
                cornerRadius: 32
                effectColor: Theme.background
                alpha: 0.48
            }

            WallpaperPanelContent {
                anchors.fill: parent
                anchors.leftMargin: 64 + 24
                anchors.rightMargin: 64 + 24
                anchors.topMargin: 24
                anchors.bottomMargin: 20
                screenName: panel.screen.name
                open: panel.open
            }
        }
    }
}
