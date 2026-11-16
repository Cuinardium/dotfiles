pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.style

// Panel glued to the right screen edge: flares into the edge at the top and
// bottom, rounded corners on the left.
Shape {
    id: background
    anchors.fill: parent

    // --- CONFIGURATION ---
    property real flareRadius: Tokens.appearance.rounding.normal
    property real cornerRadius: Tokens.appearance.rounding.normal
    property color effectColor: Theme.surface
    property real alpha: 0.9

    // ---------------------

    readonly property real f: flareRadius
    readonly property real r: cornerRadius

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        fillColor: Qt.alpha(background.effectColor, background.alpha)
        strokeWidth: -1

        startX: background.width
        startY: 0

        // Top flare
        PathQuad {
            controlX: background.width
            controlY: background.f
            x: background.width - background.f
            y: background.f
        }
        PathLine { x: background.r; y: background.f }
        // Top-left corner (path runs counter-clockwise on this side)
        PathArc {
            x: 0
            y: background.f + background.r
            radiusX: background.r
            radiusY: background.r
            direction: PathArc.Counterclockwise
        }
        PathLine { x: 0; y: background.height - background.f - background.r }
        // Bottom-left corner
        PathArc {
            x: background.r
            y: background.height - background.f
            radiusX: background.r
            radiusY: background.r
            direction: PathArc.Counterclockwise
        }
        PathLine { x: background.width - background.f; y: background.height - background.f }
        // Bottom flare
        PathQuad {
            controlX: background.width
            controlY: background.height - background.f
            x: background.width
            y: background.height
        }
        PathLine { x: background.width; y: 0 }
    }
}
