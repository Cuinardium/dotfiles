import QtQuick

// Hover moves a view's selection, but only when the mouse really moved: items
// sliding under a resting cursor (typing, scrolling) must not steal it from
// the keyboard. Scene coordinates stay put in that case.
HoverHandler {
    id: hover

    required property Flickable view
    property point last: Qt.point(-1, -1)

    onPointChanged: {
        const p = hover.point.scenePosition;
        if (Math.abs(p.x - hover.last.x) < 1 && Math.abs(p.y - hover.last.y) < 1)
            return;
        const first = hover.last.x < 0;
        hover.last = p;
        // The first event after entering may be the panel opening under the
        // cursor, not a movement.
        if (first)
            return;
        const local = hover.point.position;
        const i = hover.view.indexAt(local.x + hover.view.contentX, local.y + hover.view.contentY);
        if (i >= 0)
            hover.view.currentIndex = i;
    }
    onHoveredChanged: {
        if (!hover.hovered)
            hover.last = Qt.point(-1, -1);
    }
}
