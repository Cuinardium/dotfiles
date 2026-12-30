pragma ComponentBehavior: Bound
import QtQuick

import qs.panels
import qs.style

// Wallpaper picker: glued to the bottom edge like the launcher, but wider.
PanelShell {
    id: panel

    name: "wallpaper"
    edge: "bottom"

    // Portrait screens are narrow: take more of the width there.
    readonly property bool portraitScreen: panel.screen.height > panel.screen.width
    cardLength: panel.screen.width * (panel.portraitScreen ? 0.94 : 0.7)
    cardDepth: panel.screen.height * (panel.portraitScreen ? 0.4 : 0.5)

    topPadding: Tokens.appearance.spacing.larger
    bottomPadding: Tokens.appearance.padding.normal
    leftPadding: Tokens.appearance.spacing.larger
    rightPadding: Tokens.appearance.spacing.larger

    // arg: a feed to land on ("" = the current wallpaper's folder).
    uiInfo: ({
            tab: content.folderKey,
            selected: content.selectedPath,
            target: content.target?.id ?? "",
            seed: content.shownSeed
        })

    onOpened: arg => content.opened(arg)

    content: WallpaperPanelContent {
        id: content
        screenName: panel.screen.name
        open: panel.open
    }
}
