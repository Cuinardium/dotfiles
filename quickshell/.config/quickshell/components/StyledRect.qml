import QtQuick
import qs.style
import qs.style.motions

Rectangle {
    id: root

    color: Surfaces.pill.color
    radius: Surfaces.pill.radius

    Behavior on color {
        Anim { type: Anim.Tint }
    }
}
