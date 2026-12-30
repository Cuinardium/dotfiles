pragma Singleton
import QtQuick
import Quickshell

// What the shell's backgrounds look like, by what they are.
Singleton {
    id: root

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

    // Over any of the above.
    readonly property color card: Qt.alpha(Theme.primary, 0.1) // holds content
    readonly property color cardError: Qt.alpha(Theme.error_container, 0.12)
    readonly property color tonal: root.tint(Theme.primary) // controls, and boxes for pictures
    readonly property color selected: Qt.alpha(Theme.primary, 0.16)
    readonly property color active: root.activeTint(Theme.primary) // on, or open
    readonly property color neutral: Qt.alpha(Theme.on_surface, 0.08) // off, or not the accent's business
    readonly property color divider: Qt.alpha(Theme.outline, 0.25)
    readonly property color textSelection: Qt.alpha(Theme.primary, 0.4)

    readonly property real hoverOpacity: 0.08
    readonly property real pressOpacity: 0.12
    readonly property real disabledOpacity: 0.38
    // There, but not what matters now.
    readonly property real dimOpacity: 0.55

    function tint(color: color): color {
        return Qt.alpha(color, 0.12);
    }

    function activeTint(color: color): color {
        return Qt.alpha(color, 0.24);
    }

    // What a bar or a dial has left to fill.
    function track(color: color): color {
        return Qt.alpha(color, 0.16);
    }

    // The corner of something `gap` inside of a corner, so both curves run
    // alongside each other.
    function inner(outer: real, gap: real): real {
        return Math.max(Math.min(outer, Tokens.appearance.rounding.extraSmall), outer - gap);
    }

    function _fill(color: color, alpha: real): color {
        return Qt.alpha(color, Math.min(1, alpha * StyleConfig.opacity));
    }
}
