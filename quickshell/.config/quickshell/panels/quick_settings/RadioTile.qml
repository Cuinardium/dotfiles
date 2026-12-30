pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

import qs.components
import qs.style
import qs.style.motions

// Single-line radio tile: the body opens its page (a big, harmless target), the
// round icon on the left switches the radio. Shows what it's connected to when
// there is something, else its name.
StyledRect {
    id: root

    property string icon
    property string title
    property string detail: ""
    property bool active: false
    property bool toggleable: true
    property bool hasPage: true

    signal toggled()
    signal pageRequested()

    implicitHeight: Tokens.size.controlLarge
    radius: Surfaces.inner(Surfaces.panel.radius, Tokens.appearance.padding.normal)
    color: root.active ? Surfaces.active : Surfaces.neutral

    Accessible.role: Accessible.Button
    Accessible.name: root.hasPage ? qsTr("%1 settings").arg(root.title) : root.title
    Accessible.description: root.detail

    StateLayer {
        anchors.fill: parent
        radius: root.radius
        effectColor: Theme.primary
        enabled: root.hasPage
        uiName: qsTr("%1 settings").arg(root.title)
        onClicked: root.pageRequested()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.appearance.padding.smaller
        anchors.rightMargin: Tokens.appearance.spacing.tiny
        spacing: Tokens.appearance.spacing.smaller

        StyledRect {
            implicitWidth: Tokens.size.controlSmall
            implicitHeight: Tokens.size.controlSmall
            radius: Tokens.appearance.rounding.full
            // Filled only when it is a switch: a wired status has nothing to press.
            color: !root.toggleable ? "transparent" : root.active ? Theme.primary : Surfaces.tint(Theme.primary)

            Accessible.role: Accessible.CheckBox
            Accessible.name: root.active ? qsTr("Turn off %1").arg(root.title) : qsTr("Turn on %1").arg(root.title)
            Accessible.checked: root.active
            Accessible.ignored: !root.toggleable

            MaterialIcon {
                id: tileIcon

                anchors.centerIn: parent
                text: root.icon
                fill: root.active ? 1 : 0
                color: !root.active ? Theme.outline : root.toggleable ? Theme.on_primary : Theme.primary
                font.pointSize: Tokens.appearance.fontSize.normal

                SwapMotion on text {
                    item: tileIcon
                }
            }

            StateLayer {
                anchors.fill: parent
                radius: Tokens.appearance.rounding.full
                effectColor: tileIcon.color
                enabled: root.toggleable
                uiName: qsTr("Toggle %1").arg(root.title)
                onClicked: root.toggled()
            }
        }

        StyledText {
            Layout.fillWidth: true
            text: root.detail.length > 0 ? root.detail : root.title
            color: root.active ? Theme.on_surface : Theme.on_surface_variant
            font.pointSize: Tokens.appearance.fontSize.small
            font.weight: Font.Medium
            elide: Text.ElideRight
        }

        // Only a hint: the whole tile opens the page.
        MaterialIcon {
            visible: root.hasPage
            text: "chevron_right"
            color: Theme.on_surface_variant
            font.pointSize: Tokens.appearance.fontSize.normal
        }
    }
}
