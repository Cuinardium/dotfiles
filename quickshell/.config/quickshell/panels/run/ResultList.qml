pragma ComponentBehavior: Bound
import QtQuick

import qs.components
import qs.style
import qs.style.motions
import qs.services.launcher

ListView {
    id: list

    readonly property int rowHeight: 56
    readonly property int maxRows: 8
    // What the list would like to be: up to maxRows rows, one row when empty
    // (room for the "no results" line). The panel animates towards it.
    readonly property int shownRows: Math.max(1, Math.min(list.count, list.maxRows))
    readonly property real wantedHeight: list.shownRows * list.rowHeight + (list.shownRows - 1) * list.spacing
    readonly property real maxHeight: list.maxRows * list.rowHeight + (list.maxRows - 1) * list.spacing

    property string emptyText: "No results"
    // Off while the panel is hidden or sliding in: transitions started in a
    // window that isn't rendering yet get stuck, leaving rows stacked.
    property bool animate: true
    readonly property bool transitions: list.animate && !Launcher.resetting

    signal activated(int index)

    clip: true
    spacing: 2
    boundsBehavior: Flickable.StopAtBounds
    // Takes the model only while it is the view in use.
    property bool active: true
    model: list.active ? Launcher.model : null
    keyNavigationEnabled: false

    function move(delta: int): void {
        if (list.count === 0)
            return;
        list.currentIndex = Math.max(0, Math.min(list.count - 1, list.currentIndex + delta));
    }

    // As in AppGrid, where a row is several items.
    function moveRow(delta: int): void {
        list.move(delta);
    }
    function movePage(delta: int): void {
        list.move(delta * list.maxRows);
    }

    function reset(): void {
        scrollAnim.stop();
        list.currentIndex = list.count > 0 ? 0 : -1;
        list.contentY = list.originY;
    }

    // The highlight is positioned by hand (to slide with Anim), which also
    // turns off ListView's own keep-current-in-view, so scroll here: just
    // enough to bring the selected row fully into view.
    onCurrentIndexChanged: {
        list.ensureVisible(list.currentIndex);
    }
    onCountChanged: {
        if (list.currentIndex < 0 && list.count > 0)
            list.currentIndex = 0;
    }

    function ensureVisible(index: int): void {
        if (index < 0)
            return;
        const top = index * (list.rowHeight + list.spacing) + list.originY;
        const bottom = top + list.rowHeight;
        const viewTop = scrollAnim.running ? scrollAnim.to : list.contentY;
        let y = viewTop;
        if (top < viewTop)
            y = top;
        else if (bottom > viewTop + list.height)
            y = bottom - list.height;
        y = Math.max(list.originY, Math.min(y, list.originY + list.contentHeight - list.height));
        if (y === viewTop)
            return;
        scrollAnim.to = y;
        scrollAnim.restart();
    }

    Anim {
        id: scrollAnim
        target: list
        property: "contentY"
        type: Anim.Standard
    }

    // A wheel or drag takes over from a running keyboard scroll.
    onMovementStarted: scrollAnim.stop()

    highlightFollowsCurrentItem: false
    highlight: Rectangle {
        width: list.width
        height: list.rowHeight
        y: list.currentItem ? list.currentItem.y : 0
        visible: list.count > 0 && list.currentIndex >= 0
        radius: Tokens.appearance.rounding.normal
        color: Qt.alpha(Theme.primary, 0.14)

        Behavior on y {
            Anim {
                type: Anim.FastSpatial
            }
        }
    }

    delegate: ResultRow {
        width: list.width
        height: list.rowHeight
        selected: ListView.isCurrentItem
        onClicked: list.activated(index)
    }

    PointerSelect {
        view: list
    }

    // Rows fade and rise in and the rest slide to their place. Removed rows
    // go at once: fading them out in place had the survivors sliding over
    // them.
    // `displaced` also finishes the fade: an add interrupted by a displace
    // would otherwise leave the row half transparent.
    add: list.transitions ? addTransition : null
    readonly property Transition addTransition: Transition {
        Anim {
            property: "opacity"
            from: 0
            to: 1
            type: Anim.StandardSmall
        }
    }
    move: list.transitions ? moveTransition : null
    readonly property Transition moveTransition: Transition {
        Anim {
            property: "y"
            type: Anim.Standard
        }
        Anim {
            property: "opacity"
            to: 1
            type: Anim.StandardSmall
        }
    }
    displaced: list.transitions ? displacedTransition : null
    readonly property Transition displacedTransition: Transition {
        Anim {
            property: "y"
            type: Anim.Standard
        }
        Anim {
            property: "opacity"
            to: 1
            type: Anim.StandardSmall
        }
    }

    StyledText {
        anchors.centerIn: parent
        visible: list.count === 0
        text: list.emptyText
        color: Theme.on_surface_variant
        font.pointSize: Tokens.appearance.fontSize.small
    }
}
