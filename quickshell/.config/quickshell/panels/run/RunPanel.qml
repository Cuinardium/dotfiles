pragma ComponentBehavior: Bound
import QtQuick

import qs.panels

PanelShell {
    id: panel

    name: "run"
    edge: "bottom"

    topPadding: 32
    bottomPadding: 10
    leftPadding: 32
    rightPadding: 32

    cardLength: screen.width * 0.4
    // The card grows with the results (up to 8 rows) inside a window sized
    // for the tallest.
    cardDepth: content.wantedHeight + panel.topPadding + panel.bottomPadding
    maxCardDepth: content.maxHeight + panel.topPadding + panel.bottomPadding

    onOpened: content.focusInput()

    content: RunPanelContent {
        id: content
        animate: panel.settled
    }
}
