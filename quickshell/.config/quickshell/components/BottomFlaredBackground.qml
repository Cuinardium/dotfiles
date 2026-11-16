pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.style

// Panel glued to the bottom screen edge: flat bottom that flares out into the
// edge on both sides, rounded top corners.
Shape {
    id: background
    anchors.fill: parent

    // --- CONFIGURATION ---
    property real flareRadius: 16
    property real cornerRadius: 16
    property color effectColor: Theme.surface
    property real alpha: 0.9

    // ---------------------

    readonly property real f: flareRadius
    readonly property real r: cornerRadius

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        fillColor: Qt.alpha(background.effectColor, background.alpha)
        strokeWidth: -1

        // Start at the absolute bottom-left
        startX: 0
        startY: background.height

        // 1. Bottom-left flare: leaves the bottom edge sideways and ends vertical
        PathQuad {
            controlX: background.f
            controlY: background.height
            x: background.f
            y: background.height - background.f
        }
        // 2. Left edge
        PathLine { x: background.f; y: background.r }
        // 3. Top-left corner
        PathArc {
            x: background.f + background.r
            y: 0
            radiusX: background.r
            radiusY: background.r
        }
        // 4. Top edge
        PathLine { x: background.width - background.f - background.r; y: 0 }
        // 5. Top-right corner
        PathArc {
            x: background.width - background.f
            y: background.r
            radiusX: background.r
            radiusY: background.r
        }
        // 6. Right edge
        PathLine { x: background.width - background.f; y: background.height - background.f }
        // 7. Bottom-right flare: bends from vertical to lie flat on the bottom edge
        PathQuad {
            controlX: background.width - background.f
            controlY: background.height
            x: background.width
            y: background.height
        }
        // 8. Seal the bottom edge back to start
        PathLine { x: 0; y: background.height }
    }
}
