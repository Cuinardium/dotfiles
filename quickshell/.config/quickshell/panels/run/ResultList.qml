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
    model: Launcher.model
    keyNavigationEnabled: false

    function move(delta: int): void {
        if (list.count === 0)
            return;
        list.currentIndex = Math.max(0, Math.min(list.count - 1, list.currentIndex + delta));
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
        Launcher.selected = list.currentIndex;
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
        radius: Tokens.appearance.rounding.small
        color: Qt.alpha(Theme.primary, 0.12)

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

    // Hover moves the selection, but only when the mouse really moved: rows
    // sliding under a resting cursor (typing, scrolling) must not steal it
    // from the keyboard. Scene coordinates stay put in that case.
    HoverHandler {
        id: hover
        property point last: Qt.point(-1, -1)

        onPointChanged: {
            const p = hover.point.scenePosition;
            if (Math.abs(p.x - hover.last.x) < 1 && Math.abs(p.y - hover.last.y) < 1)
                return;
            const first = hover.last.x < 0;
            hover.last = p;
            // The first event after entering may be the panel opening under
            // the cursor, not a movement.
            if (first)
                return;
            const local = hover.point.position;
            const i = list.indexAt(local.x + list.contentX, local.y + list.contentY);
            if (i >= 0)
                list.currentIndex = i;
        }
        onHoveredChanged: {
            if (!hover.hovered)
                hover.last = Qt.point(-1, -1);
        }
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
