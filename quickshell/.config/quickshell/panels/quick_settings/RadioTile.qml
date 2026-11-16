pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

import qs.components
import qs.style
import qs.style.motions

// Single-line toggle tile: the body toggles the radio, the chevron opens its
// page. Shows what it's connected to when there is something, else its name.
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

    implicitHeight: 40
    radius: Tokens.appearance.rounding.small
    color: Qt.alpha(Theme.primary, root.active ? 0.24 : 0.12)

    Accessible.role: Accessible.Button
    Accessible.name: root.title
    Accessible.description: root.detail

    StateLayer {
        anchors.fill: parent
        radius: root.radius
        effectColor: Theme.primary
        enabled: root.toggleable
        onClicked: root.toggled()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.appearance.padding.small
        anchors.rightMargin: 2
        spacing: Tokens.appearance.spacing.smaller

        MaterialIcon {
            id: tileIcon

            text: root.icon
            fill: root.active ? 1 : 0
            color: root.active ? Theme.primary : Theme.outline
            font.pointSize: Tokens.appearance.fontSize.normal

            SwapMotion on text {
                item: tileIcon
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

        IconButton {
            visible: root.hasPage
            icon: "chevron_right"
            iconColor: Theme.on_surface_variant
            label: qsTr("%1 settings").arg(root.title)
            onClicked: root.pageRequested()
        }
    }
}
