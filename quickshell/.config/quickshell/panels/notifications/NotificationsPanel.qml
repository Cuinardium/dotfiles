pragma ComponentBehavior: Bound
import QtQuick

import qs.panels

PanelShell {
    id: panel

    name: "notifications"
    edge: "right"

    cardDepth: 320
    cardLength: Math.round(screen.height * 0.8)
    // Past the rounded corners on the left; a little air on the edge side.
    leftPadding: Math.max(panel.rightPadding, panel.cornerRadius)
    rightPadding: 14

    uiInfo: ({ keyboardActive: content.keyboardActive, current: content.currentGroup })

    onOpened: content.reset()
    onKeyPressed: event => content.handleKey(event)

    content: NotificationsPanelContent {
        id: content
    }
}
