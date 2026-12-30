pragma ComponentBehavior: Bound
import QtQuick

import qs.style
import qs.style.motions

// Marks the selected item of a row, a list or a grid, and slides to the next
// one. Goes under the items (over them with `outline`), in the same coordinates
// as `target`: a sibling of theirs, or a view's `highlight` with
// `highlightFollowsCurrentItem: false`.
Rectangle {
    id: root

    property Item target: null
    // A ring around the target instead of a fill behind it.
    property bool outline: false
    // How far past the target it reaches; negative stays inside.
    property real outset: root.outline ? 3 : 0
    // The target's own corner.
    property real targetRadius: Tokens.appearance.rounding.full
    property color ink: root.outline ? Theme.primary : Surfaces.selected
    // Off to jump, e.g. while the panel is hidden.
    property bool animate: true

    // Not on the first placement, or when it reappears: it would fly in from
    // wherever it last was.
    property bool _placed: false
    readonly property bool _slides: root._placed && root.animate

    // Keeps its place when the target goes: a view that swaps its model has no
    // current item for a frame.
    readonly property var _box: root.target ? [root.target.x, root.target.y, root.target.width, root.target.height] : null
    on_BoxChanged: root._place()
    onOutsetChanged: root._place()
    Component.onCompleted: root._place()

    function _place(): void {
        if (!root._box)
            return;
        const [x, y, width, height] = root._box;
        root.x = x - root.outset;
        root.y = y - root.outset;
        root.width = width + 2 * root.outset;
        root.height = height + 2 * root.outset;
    }

    function _settle(): void {
        root._placed = root.target !== null;
    }

    onTargetChanged: {
        if (!root.target)
            root._placed = false;
        else if (!root._placed)
            Qt.callLater(root._settle);
    }

    visible: root.target !== null
    z: root.outline ? 2 : 0
    radius: root.targetRadius > 0 ? Math.max(0, root.targetRadius + root.outset) : 0
    color: root.outline ? "transparent" : root.ink
    border.width: root.outline ? 2 : 0
    border.color: root.ink

    Behavior on x {
        enabled: root._slides
        Anim { type: Anim.Highlight }
    }
    Behavior on y {
        enabled: root._slides
        Anim { type: Anim.Highlight }
    }
    Behavior on width {
        enabled: root._slides
        Anim { type: Anim.Highlight }
    }
    Behavior on height {
        enabled: root._slides
        Anim { type: Anim.Highlight }
    }
    Behavior on ink {
        Anim { type: Anim.Tint }
    }
}
