pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Widgets

import qs.components
import qs.services.launcher
import qs.style
import qs.style.motions

// Apps as a grid, most used first: what the launcher shows before a search.
// Same interface as ResultList (move, moveRow, movePage, reset, currentIndex).
GridView {
    id: grid

    // Takes the model only while it is the view in use.
    property bool active: false
    readonly property int columns: Math.max(4, Math.round(grid.width / 124))
    readonly property int rows: 3
    readonly property real wantedHeight: grid.rows * grid.cellHeight

    signal activated(int index)

    cellWidth: Math.floor(grid.width / grid.columns)
    cellHeight: 104
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    keyNavigationEnabled: false
    model: grid.active ? Launcher.model : null

    function move(delta: int): void {
        if (grid.count > 0)
            grid.currentIndex = Math.max(0, Math.min(grid.count - 1, grid.currentIndex + delta));
    }
    // Stays put at the first and last row instead of drifting sideways.
    function moveRow(delta: int): void {
        const to = grid.currentIndex + delta * grid.columns;
        if (to >= 0 && to < grid.count)
            grid.currentIndex = to;
        else if (delta > 0 && Math.floor(grid.currentIndex / grid.columns) < Math.floor((grid.count - 1) / grid.columns))
            grid.currentIndex = grid.count - 1;
    }
    function movePage(delta: int): void {
        grid.move(delta * grid.rows * grid.columns);
    }
    function reset(): void {
        scrollAnim.stop();
        grid.currentIndex = grid.count > 0 ? 0 : -1;
        grid.contentY = grid.originY;
    }

    onCountChanged: if (grid.currentIndex < 0 && grid.count > 0) grid.currentIndex = 0

    // The highlight is placed by hand (to slide), so scroll by hand too.
    onCurrentIndexChanged: {
        if (grid.currentIndex < 0)
            return;
        const top = Math.floor(grid.currentIndex / grid.columns) * grid.cellHeight + grid.originY;
        const viewTop = scrollAnim.running ? scrollAnim.to : grid.contentY;
        let y = viewTop;
        if (top < viewTop)
            y = top;
        else if (top + grid.cellHeight > viewTop + grid.height)
            y = top + grid.cellHeight - grid.height;
        if (y === viewTop)
            return;
        scrollAnim.to = y;
        scrollAnim.restart();
    }

    Anim {
        id: scrollAnim
        target: grid
        property: "contentY"
        type: Anim.Standard
    }
    onMovementStarted: scrollAnim.stop()

    highlightFollowsCurrentItem: false
    highlight: Rectangle {
        x: (grid.currentItem?.x ?? 0) + 3
        y: (grid.currentItem?.y ?? 0) + 3
        width: grid.cellWidth - 6
        height: grid.cellHeight - 6
        visible: grid.currentItem !== null
        radius: Tokens.appearance.rounding.normal
        color: Qt.alpha(Theme.primary, 0.14)

        Behavior on x {
            Anim {
                type: Anim.FastSpatial
            }
        }
        Behavior on y {
            Anim {
                type: Anim.FastSpatial
            }
        }
    }

    delegate: Item {
        id: cell

        required property int index
        required property string icon
        required property string title
        readonly property bool selected: GridView.isCurrentItem

        width: grid.cellWidth
        height: grid.cellHeight

        Accessible.role: Accessible.Button
        Accessible.name: cell.title

        StateLayer {
            anchors.margins: 3
            radius: Tokens.appearance.rounding.normal
            effectColor: Theme.primary
            acceptsWheel: false
            uiName: cell.title
            onClicked: grid.activated(cell.index)
        }

        Column {
            anchors.centerIn: parent
            width: parent.width - 20
            spacing: 8

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 44
                height: 44
                scale: cell.selected ? 1.1 : 1

                Behavior on scale {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                IconImage {
                    anchors.fill: parent
                    visible: cell.icon.startsWith("image://")
                    source: visible ? cell.icon : ""
                    mipmap: true
                }
                MaterialIcon {
                    anchors.centerIn: parent
                    visible: cell.icon.startsWith("material:")
                    text: visible ? cell.icon.slice("material:".length) : ""
                    color: Theme.on_surface_variant
                    font.pointSize: Tokens.appearance.fontSize.extraLarge
                }
            }
            StyledText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: cell.title
                color: cell.selected ? Theme.primary : Theme.on_surface
                font.pointSize: Tokens.appearance.fontSize.smaller
                font.weight: Font.Medium
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }
    }

    PointerSelect {
        view: grid
    }
}
