import QtQuick

import qs.style
import qs.style.motions

// The chevron of something that expands.
MaterialIcon {
    id: root

    property bool open: false

    text: "expand_more"
    color: Theme.on_surface_variant
    font.pointSize: Tokens.appearance.fontSize.normal
    rotation: root.open ? 180 : 0

    Behavior on rotation {
        Anim { type: Anim.Resize }
    }
}
