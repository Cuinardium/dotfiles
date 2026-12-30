import QtQuick

import qs.style

// The background of something that floats: a panel, a dialog, a menu.
Rectangle {
    id: root

    property Surface surface: Surfaces.panel

    radius: root.surface.radius
    color: root.surface.color
    border.width: 1
    border.color: root.surface.borderColor
}
