pragma ComponentBehavior: Bound

import QtQuick

import Quickshell
import Quickshell.Hyprland

import qs.style
import qs.style.motions

// Small popup menu anchored to an item.
//
// Rows come either from `rows`:
//   [{ key, text, icon?, image?, enabled?, destructive?, check?, checked?,
//      submenu?: [rows] } | { separator: true }]
// or, when `menuHandle` is set, from a dbusmenu tree (tray items), whose
// entries are triggered directly. Either kind of submenu opens as a nested
// flyout next to its row.
PopupWindow {
    id: root

    property Item anchorItem: null
    // The rect the menu attaches to, in anchorItem coordinates. Defaults to a
    // point just below the item's bottom-left corner.
    property real anchorX: 0
    property real anchorY: root.anchorItem ? root.anchorItem.height + Tokens.appearance.padding.smaller : 0
    property real anchorWidth: 0
    property real anchorHeight: 0
    property int anchorEdges: Edges.Bottom | Edges.Left
    property int anchorGravity: Edges.Bottom | Edges.Right
    // None keeps the historical behaviour for bar menus; menus that may open
    // near a screen edge (tray tiles, submenus) ask the compositor to fix them.
    property int adjustment: PopupAdjustment.None

    property bool open: false
    // Owners whose content loads asynchronously hold the menu back until ready.
    property bool ready: true
    // A menu opened from inside a panel that already holds a focus grab must not
    // take its own: the new grab would clear the panel's and close it. The
    // panel adds `windows` to its own grab instead.
    property bool ownGrab: true
    // A hidden-while-open menu was dismissed by the compositor, so it asks to
    // close. Flyouts opt out: switching to a submenu whose dbusmenu entries
    // haven't arrived yet hides them for a moment, and that must not close the
    // whole chain.
    property bool closeOnHide: true

    property var rows: []
    property var menuHandle: null

    // The window's name for `qs ipc call ui`; flyouts go one level up.
    property string uiName: "menu"
    property int uiLevel: 3

    UiWindow {
        name: root.uiName
        level: root.uiLevel
        active: root.wanted
    }

    // This menu plus any open flyout, for whoever holds the focus grab: a click
    // in a flyout must not count as outside. A closing menu no longer counts.
    readonly property var windows: root.wanted ? [root].concat(subLoader.item?.wanted ? subLoader.item.windows : []) : []

    property real openedAt: 0

    // The popup never writes `open` (it is bound by the owner); it asks instead,
    // otherwise the assignment would break the binding and the menu would never
    // open a second time.
    signal closeRequested()
    signal activated(string key)

    // Only opened while shown: opening a dbusmenu sends `aboutToShow`, which is
    // what makes apps (re)build their entries.
    QsMenuOpener {
        id: opener

        menu: root.open ? root.menuHandle : null
    }

    // dbusmenu labels carry GTK mnemonics: "_Quit", "Save __as".
    function stripMnemonic(text: string): string {
        return text.replace(/__/g, "\u0000").replace(/_/g, "").replace(/\u0000/g, "_");
    }

    readonly property var effectiveRows: {
        if (!root.menuHandle)
            return root.rows;
        return opener.children.values.map((entry, index) => {
            if (entry.isSeparator)
                return { separator: true };
            return {
                key: String(index),
                text: root.stripMnemonic(entry.text ?? ""),
                image: entry.icon ?? "",
                enabled: entry.enabled,
                check: entry.buttonType === QsMenuButtonType.CheckBox ? "check"
                    : entry.buttonType === QsMenuButtonType.RadioButton ? "radio" : "",
                checked: entry.checkState === Qt.Checked,
                submenu: entry.hasChildren ? entry : null,
                entry: entry,
            };
        });
    }

    // Separators at the edges or doubled up (apps hide entries around them) are
    // dropped.
    readonly property var visibleRows: root.effectiveRows.filter((row, i, all) => {
        if (row.separator !== true)
            return true;
        if (i === 0 || i === all.length - 1)
            return false;
        return all[i - 1].separator !== true;
    })

    // A dbusmenu drops its entries as soon as the menu closes; keep the last
    // ones on screen until the exit animation is over.
    property var retainedRows: []
    readonly property var displayRows: root.visibleRows.length > 0 ? root.visibleRows : root.retainedRows
    onVisibleRowsChanged: {
        if (root.visibleRows.length > 0)
            root.retainedRows = root.visibleRows;
    }
    Component.onCompleted: {
        if (root.visibleRows.length > 0)
            root.retainedRows = root.visibleRows;
    }

    // Every row shares one width, so the widest label sizes the card.
    readonly property string widestLabel: root.displayRows.reduce((widest, row) => {
        const text = row.text ?? "";
        return text.length > widest.length ? text : widest;
    }, "")
    readonly property bool hasLeading: root.displayRows.some(row =>
        (row.icon ?? "").length > 0 || (row.image ?? "").length > 0 || (row.check ?? "").length > 0)
    readonly property bool hasSubmenus: root.displayRows.some(row => !!row.submenu)

    TextMetrics {
        id: metrics

        font.family: Tokens.appearance.fontFamily.sans
        font.pointSize: Tokens.appearance.fontSize.normal
        text: root.widestLabel
    }

    // The row whose flyout is open, and the row item it hangs from.
    property var submenuRow: null
    property Item submenuAnchor: null
    // Keeps the flyout loaded until its exit animation has ended.
    property bool _flyoutClosing: false

    function openSubmenu(row: var, item: Item): void {
        root._flyoutClosing = false;
        root.submenuAnchor = item;
        root.submenuRow = row;
    }

    function closeSubmenu(): void {
        root.submenuRow = null;
        root._flyoutClosing = subLoader.item !== null && subLoader.item.visible;
    }

    // Wanted on screen: the open condition, without the closing animation.
    readonly property bool wanted: root.open && root.ready && root.visibleRows.length > 0 && root.anchorItem !== null
    property real motion: root.wanted ? 1 : 0
    Behavior on motion {
        Anim {
            id: motionAnim
            type: Anim.Popup
        }
    }
    property real fade: root.wanted ? 1 : 0
    Behavior on fade {
        Anim {
            id: fadeAnim
            type: Anim.Fade
        }
    }
    // Tied to the animations running, not to their value: they overshoot and
    // would remap the window for a frame on the way back.
    visible: root.wanted || motionAnim.running || fadeAnim.running
    color: "transparent"
    implicitWidth: Math.max(180, metrics.advanceWidth + Tokens.appearance.padding.normal * 2
        + Tokens.appearance.padding.small * 2 + Tokens.appearance.spacing.smaller
        + (root.hasLeading ? Tokens.size.glyph + Tokens.appearance.spacing.smaller : 0)
        + (root.hasSubmenus ? Tokens.size.glyph + Tokens.appearance.spacing.smaller : 0))
    implicitHeight: card.implicitHeight

    onWantedChanged: {
        if (!root.wanted && root.open && root.closeOnHide)
            root.closeRequested();
    }

    onVisibleChanged: {
        if (!root.visible && root.open && root.wanted && root.closeOnHide)
            root.closeRequested();
    }

    onOpenChanged: {
        root.closeSubmenu();
        if (root.open) {
            root.openedAt = Date.now();
            anchorTimer.restart();
        }
    }

    // A dbusmenu rebuilt while open (apps refresh on aboutToShow) invalidates
    // the entry a flyout was opened for.
    onEffectiveRowsChanged: {
        if (root.menuHandle)
            root.closeSubmenu();
    }

    // The anchor rect is only read when the popup is shown; re-read it on the next
    // event loop turn so a popup opened before the bar settled still lands right.
    Timer {
        id: anchorTimer
        interval: 0

        onTriggered: root.anchor.updateAnchor()
    }

    // Hovering a submenu row opens its flyout after a short pause, so sweeping
    // the pointer across the menu doesn't flash every flyout open.
    Timer {
        id: hoverTimer

        property var row: null
        property Item item: null

        interval: 180
        onTriggered: {
            if (hoverTimer.row)
                root.openSubmenu(hoverTimer.row, hoverTimer.item);
            else
                root.closeSubmenu();
        }
    }

    // A grab needs an xdg_popup grab, which a layer-shell bar cannot provide.
    HyprlandFocusGrab {
        active: root.ownGrab && root.wanted
        windows: root.windows

        // A clear landing while the popup is still being mapped would close the
        // menu the instant it opens; only honour clears after it has settled.
        onCleared: {
            if (Date.now() - root.openedAt > 250)
                root.closeRequested();
        }
    }

    anchor.edges: root.anchorEdges
    anchor.gravity: root.anchorGravity
    anchor.adjustment: root.adjustment

    // Anchored to the item's rect, mapped by hand: `anchor.item` alone leaves the
    // rect at the origin, so the menu would open at the window's top-left corner.
    anchor.window: root.anchorItem ? root.anchorItem.QsWindow.window : null
    anchor.onAnchoring: {
        if (!root.anchorItem)
            return;
        const pos = root.anchorItem.QsWindow.contentItem.mapFromItem(root.anchorItem, root.anchorX, root.anchorY);

        root.anchor.rect.x = pos.x;
        root.anchor.rect.y = pos.y;
        root.anchor.rect.width = root.anchorWidth;
        root.anchor.rect.height = root.anchorHeight;
    }

    // Unchanged during the enter/exit: the card scales and fades inside it.
    Item {
        id: surface
        anchors.fill: parent
    }

    // Input stops landing on the menu as soon as it starts closing.
    mask: Region {
        item: root.wanted ? surface : null
    }

    SurfaceRect {
        id: card

        anchors.fill: parent
        surface: Surfaces.menu
        implicitHeight: column.implicitHeight + Tokens.appearance.padding.small * 2
        opacity: root.fade
        scale: 0.94 + 0.06 * root.motion

        Column {
            id: column

            anchors.centerIn: parent
            width: card.width - Tokens.appearance.padding.small * 2
            spacing: Tokens.appearance.spacing.tiny

            Repeater {
                model: root.displayRows

                delegate: Item {
                    id: row

                    required property var modelData

                    readonly property bool isSeparator: row.modelData.separator === true
                    readonly property bool hasSubmenu: !!row.modelData.submenu

                    width: column.width
                    height: row.isSeparator ? Tokens.appearance.padding.medium : item.implicitHeight

                    Rectangle {
                        visible: row.isSeparator
                        anchors.centerIn: parent
                        width: parent.width
                        height: visible ? 1 : 0
                        color: Surfaces.divider
                    }

                    PopupMenuItem {
                        id: item

                        anchors.fill: parent
                        visible: !row.isSeparator
                        label: row.modelData.text ?? ""
                        icon: row.modelData.icon ?? ""
                        image: row.modelData.image ?? ""
                        checkType: row.modelData.check ?? ""
                        checked: row.modelData.checked ?? false
                        available: row.modelData.enabled ?? true
                        destructive: row.modelData.destructive ?? false
                        hasSubmenu: row.hasSubmenu
                        highlighted: row.hasSubmenu && root.submenuRow === row.modelData
                        reserveLeading: root.hasLeading

                        onHoveredChanged: {
                            if (!item.hovered)
                                return;
                            if (row.hasSubmenu && root.submenuRow === row.modelData) {
                                hoverTimer.stop();
                                return;
                            }
                            hoverTimer.row = row.hasSubmenu ? row.modelData : null;
                            hoverTimer.item = row;
                            hoverTimer.restart();
                        }

                        onActivated: {
                            if (row.hasSubmenu) {
                                hoverTimer.stop();
                                if (root.submenuRow === row.modelData)
                                    root.closeSubmenu();
                                else
                                    root.openSubmenu(row.modelData, row);
                                return;
                            }
                            row.modelData.entry?.triggered();
                            root.activated(row.modelData.key ?? "");
                            root.closeRequested();
                        }
                    }
                }
            }
        }
    }

    // Recursion through a url: a type can't instantiate itself directly.
    LazyLoader {
        id: subLoader

        // Stay loaded until the flyout's exit ends, so closing it does not
        // destroy it mid-animation.
        active: root.submenuRow !== null || root._flyoutClosing
        source: Qt.resolvedUrl("PopupMenu.qml")
    }

    // The flyout hangs off the row's right edge, flipping to the left one near
    // the screen edge (the tray lives on the right side of the screen).
    Binding {
        when: subLoader.item !== null
        target: subLoader.item
        property: "anchorItem"
        value: root.submenuAnchor
    }

    Binding {
        when: subLoader.item !== null
        target: subLoader.item
        property: "anchorY"
        value: -Tokens.appearance.padding.small
    }

    Binding {
        when: subLoader.item !== null
        target: subLoader.item
        property: "anchorWidth"
        value: root.submenuAnchor?.width ?? 0
    }

    Binding {
        when: subLoader.item !== null
        target: subLoader.item
        property: "anchorEdges"
        value: Edges.Top | Edges.Right
    }

    Binding {
        when: subLoader.item !== null
        target: subLoader.item
        property: "adjustment"
        value: PopupAdjustment.FlipX | PopupAdjustment.SlideY
    }

    Binding {
        when: subLoader.item !== null
        target: subLoader.item
        property: "uiName"
        value: root.uiName + "/flyout"
    }

    Binding {
        when: subLoader.item !== null
        target: subLoader.item
        property: "uiLevel"
        value: root.uiLevel + 1
    }

    Binding {
        when: subLoader.item !== null
        target: subLoader.item
        property: "ownGrab"
        value: false
    }

    Binding {
        when: subLoader.item !== null
        target: subLoader.item
        property: "closeOnHide"
        value: false
    }

    Binding {
        when: subLoader.item !== null
        target: subLoader.item
        property: "rows"
        value: Array.isArray(root.submenuRow?.submenu) ? root.submenuRow.submenu : []
    }

    Binding {
        when: subLoader.item !== null
        target: subLoader.item
        property: "menuHandle"
        value: Array.isArray(root.submenuRow?.submenu) ? null : (root.submenuRow?.submenu ?? null)
    }

    Binding {
        when: subLoader.item !== null
        target: subLoader.item
        property: "open"
        value: root.open && root.submenuRow !== null
    }

    Connections {
        target: subLoader.item

        function onVisibleChanged(): void {
            if (root.submenuRow === null && subLoader.item && !subLoader.item.visible)
                root._flyoutClosing = false;
        }

        function onActivated(key: string): void {
            root.activated(key);
        }

        // Picking an entry in a flyout closes the whole chain.
        function onCloseRequested(): void {
            root.closeRequested();
        }
    }
}
