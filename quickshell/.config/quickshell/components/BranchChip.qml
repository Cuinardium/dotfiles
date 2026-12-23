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
    implicitHeight: 22
    radius: Tokens.appearance.rounding.full
    color: Qt.alpha(Theme.on_surface, 0.07)

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 3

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
            font.pointSize: 10
            elide: Text.ElideRight
        }
    }
}
