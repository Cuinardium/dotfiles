pragma Singleton
import QtQuick
import Quickshell

// Duration and curve of every Anim type. Movement may overshoot; fades and
// colours never do. Values are Material 3 Expressive's.
Singleton {
    id: root

    readonly property var _durations: Tokens.appearance.animDurations
    readonly property var _curves: Tokens.appearance.curves

    // Indexed by Anim.Type, in its order.
    readonly property var specs: [
        // By purpose
        root._spec("defaultSpatial"), // Panel
        root._spec("fastSpatial"), // Popup
        root._spec("defaultSpatial"), // Resize
        root._spec("fastSpatial"), // Highlight
        root._spec("defaultSpatial"), // Page
        root._spec("fastSpatial"), // Reflow
        root._still(root._durations.normal, root._curves.standard), // Scroll
        root._still(root._durations.normal, root._curves.standard), // Gauge
        root._spec("defaultEffects"), // Fade
        root._spec("fastEffects"), // Hover
        root._spec("defaultEffects"), // Tint
        root._spec("slowEffects"), // Reveal
        // By size
        { duration: root._durations.small, curve: root._curves.standard }, // StandardSmall
        { duration: root._durations.normal, curve: root._curves.standard }, // Standard
        { duration: root._durations.large, curve: root._curves.standard }, // StandardLarge
        { duration: root._durations.normal, curve: root._curves.emphasized }, // Emphasized
        root._spec("fastSpatial"), // FastSpatial
        root._spec("defaultSpatial"), // DefaultSpatial
        root._spec("slowSpatial") // SlowSpatial
    ]

    function _spec(name: string): var {
        return { duration: root._durations[name], curve: root._curves[name] };
    }

    // Movement that isn't on a spatial curve still has to stop in reduced motion.
    function _still(duration: int, curve: var): var {
        return { duration: StyleConfig.motion === "reduced" ? 1 : duration, curve };
    }
}
