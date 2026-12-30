import QtQuick
import qs.style

// Every animation in the shell. Pick the type by what is happening, never by
// how long it should take: Motion.qml decides that.
PropertyAnimation {
    enum Type {
        // Movement: position, size, scale, rotation.
        Panel = 0,  // a panel or a toast comes or goes
        Popup,      // a menu or a dialog comes or goes
        Resize,     // something grows or shrinks around its content
        Highlight,  // a selection moves, a control reacts
        Page,       // one page slides in for another
        Reflow,     // the items of a list make room
        Scroll,     // a view scrolls by itself
        Gauge,      // a bar or a dial follows its value, never past it
        // Fades: opacity and colour.
        Fade,       // something appears or disappears
        Hover,      // the pointer comes or goes, or presses
        Tint,       // a colour follows a state
        Reveal,     // a loaded image shows up

        // By size, on their way out: use the ones above.
        StandardSmall,
        Standard,
        StandardLarge,
        Emphasized,
        FastSpatial,
        DefaultSpatial,
        SlowSpatial
    }

    property int type: Anim.Standard
    readonly property var _spec: Motion.specs[type]

    duration: _spec.duration
    easing.type: Easing.BezierSpline
    easing.bezierCurve: _spec.curve
}
