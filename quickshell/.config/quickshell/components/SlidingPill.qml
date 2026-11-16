pragma ComponentBehavior: Bound
import QtQuick

import qs.style
import qs.style.motions

// The highlight that slides to the selected item of a row (tabs, chips).
// Place it as a sibling under the row, in the same coordinates as `target`.
Rectangle {
    id: pill

    property Item target: null

    // Not on the first placement, or when it reappears: it would fly in from
    // wherever it last was.
    property bool _animate: false

    visible: pill.target !== null
    x: pill.target?.x ?? 0
    width: pill.target?.width ?? 0
    radius: Tokens.appearance.rounding.full
    color: Qt.alpha(Theme.primary, 0.18)

    onTargetChanged: {
        if (!pill.target)
            pill._animate = false;
        else if (!pill._animate)
            Qt.callLater(() => pill._animate = pill.target !== null);
    }

    Behavior on x {
        enabled: pill._animate
        Anim {
            type: Anim.FastSpatial
        }
    }
    Behavior on width {
        enabled: pill._animate
        Anim {
            type: Anim.FastSpatial
        }
    }
}
