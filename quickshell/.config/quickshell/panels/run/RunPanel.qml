pragma ComponentBehavior: Bound
import QtQuick

import qs.panels

PanelShell {
    id: panel

    name: "run"
    edge: "bottom"

    topPadding: 24
    bottomPadding: 10
    leftPadding: 24
    rightPadding: 24

    cardLength: panel.pickerLength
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
