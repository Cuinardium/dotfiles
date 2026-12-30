pragma ComponentBehavior: Bound
import QtQuick

import qs.panels
import qs.services.launcher
import qs.style

PanelShell {
    id: panel

    name: "run"
    edge: "bottom"

    topPadding: Tokens.appearance.spacing.larger
    bottomPadding: Tokens.appearance.padding.normal
    leftPadding: Tokens.appearance.spacing.larger
    rightPadding: Tokens.appearance.spacing.larger

    cardLength: panel.pickerLength
    // The card grows with the results (up to 8 rows) inside a window sized
    // for the tallest.
    cardDepth: content.wantedHeight + panel.topPadding + panel.bottomPadding
    maxCardDepth: content.maxHeight + panel.topPadding + panel.bottomPadding

    uiInfo: ({ mode: Launcher.mode, step: Launcher.mode === "agents" ? AgentsLaunch.step : "" })

    onOpened: content.focusInput()

    content: RunPanelContent {
        id: content
        animate: panel.settled
    }
}
