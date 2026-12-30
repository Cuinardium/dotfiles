pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland

import qs
import qs.components
import qs.services
import qs.style
import qs.style.motions

// Floating card dropping down from under the connectivity pill. Not
// edge-attached: the bar's zone keeps it off the screen edge, so flares would
// end in mid-air.
PanelWindow {
    id: panel

    screen: Quickshell.screens[0]

    anchors.top: true
    anchors.right: true
    margins.right: Tokens.appearance.padding.larger
    margins.top: Tokens.appearance.padding.smaller - panel.headroom

    // Respects the bar's zone (so it opens below it) without reserving one.
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0

    readonly property string name: "quick"
    readonly property bool open: ShellState.openPanel === panel.name

    readonly property int padding: Tokens.appearance.padding.normal
    readonly property int totalWidth: 320
    readonly property int maxHeight: Math.round(screen.height * 0.7)
    // How far the card travels while dropping in.
    readonly property int dropDistance: 16
    // Window above the card's resting place, or the drop would start cut off.
    readonly property int headroom: panel.dropDistance

    // "main" | "wifi" | "bluetooth"
    property string page: "main"
    // The last sub-page stays loaded while it slides back out.
    property string subPage: ""

    readonly property real pageHeight: panel.page === "main" ? mainPage.implicitHeight : (subLoader.item?.implicitHeight ?? 0)
    property real bodyHeight: Math.min(panel.pageHeight, panel.maxHeight - panel.padding * 2)

    // 0 = hidden above the resting place, 1 = shown. Drives both the drop and
    // the fade, so the exit is not cut short when the fade would finish first.
    property real shown: panel.open ? 1 : 0
    Behavior on shown {
        Anim {
            id: shownAnim
            type: Anim.Panel
        }
    }
    readonly property bool settled: panel.open && panel.shown === 1 && !shownAnim.running

    // Content changes resize the card; opening doesn't (it starts at size). Nor
    // do lists sliding open: chasing a moving height would cut off the last row.
    Behavior on bodyHeight {
        enabled: panel.settled && !(panel.page === "main" && mainPage.resizing)
        Anim { type: Anim.Resize }
    }

    // Tied to the animation running, not to `shown` > 0: the curve overshoots
    // and comes back, so `shown` pops above 0 again just before a close ends.
    // That would remap the window for a frame, and Hyprland moving focus on the
    // unmap clears whatever panel's grab is up by then (closing it).
    readonly property bool isVisibleOrAnimating: panel.open || shownAnim.running

    implicitWidth: panel.totalWidth
    implicitHeight: panel.maxHeight + panel.headroom
    focusable: true
    visible: panel.isVisibleOrAnimating
    color: "transparent"

    UiWindow {
        name: panel.name
        level: 2
        active: panel.open
        settled: panel.settled
        info: ({ page: panel.page, menuOpen: panel.menuOpen })
    }

    // Clicks below the card go through to whatever is under it (and count as
    // outside for the grab). A closing card takes none.
    mask: Region {
        item: panel.open ? card : null
    }

    // Context menu shared by every row; owned here so it can join the grab.
    property bool menuOpen: false
    property var menuHandler: null

    // `menuHandle` (a tray item's dbusmenu) replaces `rows`; its entries trigger
    // themselves, so it needs no handler.
    function showMenu(item: Item, x: real, y: real, rows: var, handler: var, menuHandle: var): void {
        panel.menuOpen = false;
        if (rows.length === 0 && !menuHandle)
            return;
        contextMenu.anchorItem = item;
        contextMenu.anchorX = x;
        contextMenu.anchorY = y;
        contextMenu.rows = rows;
        contextMenu.menuHandle = menuHandle ?? null;
        panel.menuHandler = handler;
        panel.menuOpen = true;
    }

    function openPage(name: string): void {
        panel.menuOpen = false;
        panel.subPage = name;
        panel.page = name;
    }

    // Esc peels one layer: menu, then sub-page, then the panel.
    function back(): void {
        if (panel.menuOpen)
            panel.menuOpen = false;
        else if (panel.page !== "main")
            panel.page = "main";
        else
            ShellState.close(panel.name);
    }

    // A page asked for with the open ("" = keep the current one).
    function showRequestedPage(name: string): void {
        if (name === "")
            return;
        if (name === "main")
            panel.page = "main";
        else if ((name === "wifi" && Network.hasWifi) || (name === "bluetooth" && BluetoothState.available))
            panel.openPage(name);
        else
            console.warn(`QuickSettings: page "${name}" is not available on this machine`);
    }

    onOpenChanged: {
        if (panel.open) {
            panel.page = "main";
            panel.subPage = "";
        } else {
            panel.menuOpen = false;
        }
    }

    Connections {
        target: ShellState

        function onOpened(name: string, arg: string): void {
            if (name === panel.name)
                panel.showRequestedPage(arg);
        }
    }

    // Scanning drains power: Wi-Fi only scans while its page is visible, and a
    // Bluetooth scan started from the page stops when leaving it.
    Binding {
        target: Network
        property: "scanRequested"
        value: panel.open && panel.page === "wifi"
    }

    onPageChanged: {
        if (panel.page !== "bluetooth" && BluetoothState.ownScan)
            BluetoothState.stopScan();
    }

    HyprlandFocusGrab {
        active: panel.open
        windows: [panel].concat(contextMenu.windows)
        onCleared: ShellState.close(panel.name)
    }

    Item {
        anchors.fill: parent
        clip: true
        focus: true

        Keys.onEscapePressed: panel.back()
        onVisibleChanged: if (panel.open)
            forceActiveFocus()

        Rectangle {
            id: card

            width: panel.totalWidth
            height: panel.bodyHeight + panel.padding * 2
            y: panel.headroom - (1 - panel.shown) * panel.dropDistance
            opacity: Math.max(0, Math.min(1, panel.shown))
            radius: Surfaces.panel.radius
            color: Surfaces.panel.color
            border.width: 1
            border.color: Surfaces.panel.borderColor

            Item {
                id: pages

                x: panel.padding
                y: panel.padding
                width: card.width - panel.padding * 2
                height: panel.bodyHeight
                clip: true

                MainPage {
                    id: mainPage

                    width: pages.width
                    height: pages.height
                    x: panel.page === "main" ? 0 : -pages.width
                    opacity: panel.page === "main" ? 1 : 0

                    onPageRequested: name => panel.openPage(name)
                    onTrayMenuRequested: (tile, item) => panel.showMenu(tile, 0, tile.height + Tokens.appearance.padding.smaller, [], null, item.menu)
                    onDismissRequested: ShellState.close(panel.name)

                    Behavior on x {
                        Anim { type: Anim.Page }
                    }
                    Behavior on opacity {
                        Anim { type: Anim.Fade }
                    }
                }

                Loader {
                    id: subLoader

                    width: pages.width
                    height: pages.height
                    x: panel.page === "main" ? pages.width : 0
                    opacity: panel.page === "main" ? 0 : 1
                    active: panel.subPage !== ""
                    sourceComponent: panel.subPage === "wifi" ? wifiPage : bluetoothPage

                    Behavior on x {
                        Anim { type: Anim.Page }
                    }
                    Behavior on opacity {
                        Anim { type: Anim.Fade }
                    }
                }
            }
        }

        // While the context menu is up, a click anywhere else in the panel
        // only dismisses it.
        MouseArea {
            anchors.fill: parent
            enabled: panel.menuOpen
            acceptedButtons: Qt.AllButtons
            readonly property string uiName: "Dismiss menu"
            onPressed: panel.menuOpen = false
        }
    }

    Component {
        id: wifiPage

        WifiPage {
            onBack: panel.back()
            onContextRequested: (item, x, y, rows, handler) => panel.showMenu(item, x, y, rows, handler, null)
        }
    }

    Component {
        id: bluetoothPage

        BluetoothPage {
            onBack: panel.back()
            onContextRequested: (item, x, y, rows, handler) => panel.showMenu(item, x, y, rows, handler, null)
        }
    }

    PopupMenu {
        id: contextMenu

        uiName: "menu:quick"
        ownGrab: false
        // The panel hugs the right screen edge: menus slide back on screen
        // instead of spilling off it.
        adjustment: PopupAdjustment.SlideX | PopupAdjustment.FlipY
        open: panel.menuOpen && panel.open
        onCloseRequested: panel.menuOpen = false
        onActivated: key => panel.menuHandler?.(key)
    }
}
