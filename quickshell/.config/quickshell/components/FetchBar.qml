import QtQuick
import Quickshell.Widgets

import qs.style
import qs.style.motions

/**
 * How a feed fetch is going: a fill for the share of images that landed, and
 * a soft highlight sweeping along the track so a fetch still waiting on its
 * first image (a cold pool takes 10-20s) reads as alive. Vector rectangles,
 * so it stays crisp at any size, unlike a rotated icon glyph.
 */
ClippingRectangle {
    id: bar

    property real progress: 0
    property bool running: false
    property color fillColor: Theme.primary
    property color sweepColor: Theme.primary
    property color trackColor: Qt.alpha(Theme.primary, 0.18)

    radius: height / 2
    color: bar.trackColor

    Rectangle {
        height: bar.height
        width: bar.width * Math.max(0, Math.min(1, bar.progress))
        radius: bar.radius
        color: bar.fillColor

        Behavior on width {
            Anim { type: Anim.Standard }
        }
    }

    property real _sweep: 0

    NumberAnimation on _sweep {
        running: bar.running && bar.visible
        from: 0
        to: 1
        duration: 1300
        loops: Animation.Infinite
        easing.type: Easing.InOutSine
    }

    Rectangle {
        visible: bar.running
        width: Math.max(bar.width * 0.4, 16)
        height: bar.height
        x: bar._sweep * (bar.width + width) - width
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.5; color: bar.sweepColor }
            GradientStop { position: 1; color: "transparent" }
        }
    }
}
