pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.style

// Panel glued to a screen edge: the side on the edge flares out into it, the
// far corners are rounded. `overshoot` is a flat strip past the flares, beyond
// the screen edge, that only shows while a slide overshoots: the flares always
// meet the edge exactly, whatever the overshoot.
Shape {
    id: background
    anchors.fill: parent

    // "left" | "right" | "bottom"
    property string edge: "bottom"
    property real flareRadius: Tokens.appearance.rounding.normal
    property real cornerRadius: Tokens.appearance.rounding.normal
    property real overshoot: 0
    property color effectColor: Theme.surface
    property real alpha: 0.9

    preferredRendererType: Shape.CurveRenderer

    // Built as SVG so one path covers every edge. Arcs sweep clockwise on screen
    // (y down) unless the side mirrors the winding.
    readonly property string svg: {
        const w = background.width, h = background.height;
        const f = background.flareRadius, r = background.cornerRadius, o = background.overshoot;
        if (background.edge === "left") {
            const e = o; // the screen edge, `o` in from the left
            return `M ${e} 0 Q ${e} ${f} ${e + f} ${f} L ${w - r} ${f} `
                + `A ${r} ${r} 0 0 1 ${w} ${f + r} L ${w} ${h - f - r} `
                + `A ${r} ${r} 0 0 1 ${w - r} ${h - f} L ${e + f} ${h - f} `
                + `Q ${e} ${h - f} ${e} ${h} L 0 ${h} L 0 0 Z`;
        }
        if (background.edge === "right") {
            const e = w - o;
            return `M ${e} 0 Q ${e} ${f} ${e - f} ${f} L ${r} ${f} `
                + `A ${r} ${r} 0 0 0 0 ${f + r} L 0 ${h - f - r} `
                + `A ${r} ${r} 0 0 0 ${r} ${h - f} L ${e - f} ${h - f} `
                + `Q ${e} ${h - f} ${e} ${h} L ${w} ${h} L ${w} 0 Z`;
        }
        const e = h - o; // bottom
        return `M 0 ${e} Q ${f} ${e} ${f} ${e - f} L ${f} ${r} `
            + `A ${r} ${r} 0 0 1 ${f + r} 0 L ${w - f - r} 0 `
            + `A ${r} ${r} 0 0 1 ${w - f} ${r} L ${w - f} ${e - f} `
            + `Q ${w - f} ${e} ${w} ${e} L ${w} ${h} L 0 ${h} Z`;
    }

    ShapePath {
        fillColor: Qt.alpha(background.effectColor, background.alpha)
        strokeWidth: -1

        PathSvg {
            path: background.svg
        }
    }
}
