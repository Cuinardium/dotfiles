pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

import qs
import qs.components
import qs.services
import qs.style
import qs.style.motions

// "Background apps": the hidden system tray. Rarely used, so it lives at the
// bottom of quick settings instead of in the bar, collapsed to a single row.
ColumnLayout {
    id: root

    property bool expanded: false
    readonly property bool resizing: grid.resizing

    signal menuRequested(Item tile, var item)
    // An app was activated (its window usually comes up): the panel gets out
    // of the way.
    signal dismissRequested()

    visible: Tray.items.length > 0
    spacing: Tokens.appearance.spacing.smaller

    // Collapsed by default every time the panel opens.
    Connections {
        target: ShellState

        function onAboutToOpen(name: string): void {
            if (name === "quick")
                root.expanded = false;
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 28

        StateLayer {
            anchors.fill: parent
            radius: Tokens.appearance.rounding.small
            effectColor: Theme.primary
            uiName: "Background apps"
            onClicked: root.expanded = !root.expanded
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Tokens.appearance.padding.small
            anchors.rightMargin: Tokens.appearance.padding.small
            spacing: Tokens.appearance.spacing.smaller

            StyledText {
                text: qsTr("Background apps")
                color: Theme.on_surface_variant
                font.pointSize: Tokens.appearance.fontSize.smaller
                font.weight: Font.Medium
            }

            StyledText {
                text: Tray.items.length
                color: Theme.outline
                font.pointSize: Tokens.appearance.fontSize.smaller
            }

            Item {
                Layout.fillWidth: true
            }

            MaterialIcon {
                text: "expand_more"
                color: Theme.on_surface_variant
                font.pointSize: Tokens.appearance.fontSize.normal
                rotation: root.expanded ? 180 : 0

                Behavior on rotation {
                    Anim { type: Anim.DefaultSpatial }
                }
            }
        }

        Accessible.role: Accessible.Button
        Accessible.name: root.expanded ? qsTr("Collapse background apps") : qsTr("Expand background apps")
    }

    TrayGrid {
        id: grid

        Layout.fillWidth: true
        Layout.preferredHeight: implicitHeight
        items: Tray.items
        expanded: root.expanded
        labelFor: item => Tray.label(item)

        onMenuRequested: (tile, item) => root.menuRequested(tile, item)
        onItemActivated: root.dismissRequested()
    }
}
