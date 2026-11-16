pragma ComponentBehavior: Bound
import QtQuick

import qs.panels

PanelShell {
    id: panel

    name: "power"
    edge: "left"

    cardDepth: 64
    flareRadius: 33
    cornerRadius: 33
    cardLength: buttons.implicitHeight + panel.flareRadius * 2 + panel.cornerRadius

    content: Item {
        PowerMenuButtons {
            id: buttons
            anchors.centerIn: parent
        }
    }
}
