pragma Singleton
import QtQuick
import Quickshell

// What the shell's backgrounds look like, by what they are.
Singleton {
    id: root

    component Surface: QtObject {
        property color color
        property real radius
        property color borderColor: Qt.alpha(Theme.outline, 0.2)
    }

    // A panel, whether it floats or is glued to an edge.
    readonly property Surface panel: Surface {
        color: root._fill(Theme.background, 0.48)
        radius: Tokens.appearance.rounding.large
    }

    // Edge panels: the far corners, and the flare into the screen edge.
    readonly property real edgeRadius: 32 * StyleConfig.roundness
    readonly property real edgeFlare: 64 * StyleConfig.roundness

    readonly property Surface menu: Surface {
        color: root._fill(Theme.surface, 0.96)
        radius: Tokens.appearance.rounding.normal
    }

    // The bar's widgets, and whatever sits on it.
    readonly property Surface pill: Surface {
        color: root._fill(Theme.background, 0.24)
        radius: Tokens.appearance.rounding.full
    }

    function _fill(color: color, alpha: real): color {
        return Qt.alpha(color, Math.min(1, alpha * StyleConfig.opacity));
    }
}
