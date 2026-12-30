import QtQuick

import qs.components
import qs.style

// A git branch, small.
Rectangle {
    id: root

    required property string branch
    property real maxTextWidth: 150

    visible: root.branch !== ""
    implicitWidth: row.implicitWidth + 2 * Tokens.appearance.padding.small
    implicitHeight: Tokens.size.tag
    radius: Tokens.appearance.rounding.full
    color: Surfaces.neutral

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Tokens.appearance.spacing.tiny

        MaterialIcon {
            anchors.verticalCenter: parent.verticalCenter
            text: "graph_1"
            color: Theme.on_surface_variant
            font.pointSize: Tokens.appearance.fontSize.smaller
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.maxTextWidth)
            text: root.branch
            color: Theme.on_surface_variant
            font.pointSize: Tokens.appearance.fontSize.tiny
            elide: Text.ElideRight
        }
    }
}
