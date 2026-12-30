pragma ComponentBehavior: Bound
import QtQuick

import qs.panels
import qs.style

PanelShell {
    id: panel

    name: "notifications"
    edge: "right"

    cardDepth: Tokens.size.sidePanel
    cardLength: Math.round(screen.height * 0.8)
    // Past the rounded corners on the left; a little air on the edge side.
    leftPadding: Math.max(panel.rightPadding, panel.cornerRadius)
    rightPadding: Tokens.appearance.padding.larger

    uiInfo: ({ keyboardActive: content.keyboardActive, current: content.currentGroup })

    onOpened: content.reset()
    onKeyPressed: event => content.handleKey(event)

    content: NotificationsPanelContent {
        id: content
    }
}
