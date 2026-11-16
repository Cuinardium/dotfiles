pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.style

// Panel glued to the left screen edge: flares into the edge at the top and
// bottom, rounded corners on the right.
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

        startX: 0
        startY: 0

        // Top flare
        PathQuad {
            controlX: 0
            controlY: background.f
            x: background.f
            y: background.f
        }
        PathLine { x: background.width - background.r; y: background.f }
        // Top-right corner
        PathArc {
            x: background.width
            y: background.f + background.r
            radiusX: background.r
            radiusY: background.r
        }
        PathLine { x: background.width; y: background.height - background.f - background.r }
        // Bottom-right corner
        PathArc {
            x: background.width - background.r
            y: background.height - background.f
            radiusX: background.r
            radiusY: background.r
        }
        PathLine { x: background.f; y: background.height - background.f }
        // Bottom flare
        PathQuad {
            controlX: 0
            controlY: background.height - background.f
            x: 0
            y: background.height
        }
        PathLine { x: 0; y: 0 }
    }
}
