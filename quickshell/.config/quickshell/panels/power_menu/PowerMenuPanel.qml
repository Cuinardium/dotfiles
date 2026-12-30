pragma ComponentBehavior: Bound
import QtQuick

import qs.panels
import qs.style

PanelShell {
    id: panel

    name: "power"
    edge: "left"

    cardDepth: buttons.implicitWidth + 2 * Tokens.appearance.padding.small
    flareRadius: Math.min(33, Surfaces.edgeFlare)
    cornerRadius: Math.min(33, Surfaces.edgeFlare)
    cardLength: buttons.implicitHeight + panel.flareRadius * 2 + panel.cornerRadius

    content: Item {
        PowerMenuButtons {
            id: buttons
            anchors.centerIn: parent
        }
    }
}
