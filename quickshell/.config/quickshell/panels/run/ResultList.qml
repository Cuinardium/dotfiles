pragma ComponentBehavior: Bound
import QtQuick

import qs.components
import qs.style
import qs.style.motions
import qs.services.launcher

ListView {
    id: list

    readonly property int maxRows: 8
    // What the list would like to be: up to maxRows rows, one row when empty
    // (room for the "no results" line). The panel animates towards it.
    readonly property int shownRows: Math.max(1, Math.min(list.count, list.maxRows))
    readonly property real wantedHeight: list.shownRows * Tokens.size.resultRow + (list.shownRows - 1) * list.spacing
    readonly property real maxHeight: list.maxRows * Tokens.size.resultRow + (list.maxRows - 1) * list.spacing

    property string emptyText: "No results"
    // Off while the panel is hidden or sliding in: transitions started in a
    // window that isn't rendering yet get stuck, leaving rows stacked.
    property bool animate: true
    readonly property bool transitions: list.animate && !Launcher.resetting

    signal activated(int index)

    clip: true
    spacing: Tokens.appearance.spacing.tiny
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

    onCurrentIndexChanged: {
        if (list.currentIndex < 0)
            return;
        const top = list.currentIndex * (Tokens.size.resultRow + list.spacing) + list.originY;
        scrollAnim.show(top, top + Tokens.size.resultRow, list.originY, Math.max(list.originY, list.originY + list.contentHeight - list.height));
    }
    onCountChanged: {
        if (list.currentIndex < 0 && list.count > 0)
            list.currentIndex = 0;
    }

    ScrollAnim {
        id: scrollAnim
        target: list
    }

    highlightFollowsCurrentItem: false
    highlight: SelectionMark {
        target: list.currentItem
        targetRadius: Tokens.appearance.rounding.normal
    }

    delegate: ResultRow {
        width: list.width
        height: Tokens.size.resultRow
        selected: ListView.isCurrentItem
        onClicked: list.activated(index)
    }

    PointerSelect {
        view: list
    }

    // Rows fade in and the rest slide to their place. Removed rows go at once:
    // fading them out in place had the survivors sliding over them.
    // `displaced` also finishes the fade: an add interrupted by a displace
    // would otherwise leave the row half transparent.
    add: list.transitions ? addTransition : null
    readonly property Transition addTransition: Transition {
        Anim {
            property: "opacity"
            from: 0
            to: 1
            type: Anim.Fade
        }
    }
    move: list.transitions ? moveTransition : null
    readonly property Transition moveTransition: Transition {
        Anim {
            property: "y"
            type: Anim.Reflow
        }
        Anim {
            property: "opacity"
            to: 1
            type: Anim.Fade
        }
    }
    displaced: list.transitions ? displacedTransition : null
    readonly property Transition displacedTransition: Transition {
        Anim {
            property: "y"
            type: Anim.Reflow
        }
        Anim {
            property: "opacity"
            to: 1
            type: Anim.Fade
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
