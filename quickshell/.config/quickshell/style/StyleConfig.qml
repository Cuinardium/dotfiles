pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The few knobs the whole look derives from, read live from style.json. Only
// Tokens, Motion and Surfaces read them: everything else asks those.
Singleton {
    id: root

    FileView {
        path: Quickshell.shellDir + "/style/style.json"
        watchChanges: true
        onFileChanged: reload()

        adapter: JsonAdapter {
            id: config
            property string motion: "lively"
            property real speed: 1
            property real roundness: 1
            property real opacity: 1
            property real density: 1
            property real textSize: 1
        }
    }

    // "lively" overshoots a little, "calm" doesn't, "reduced" only fades.
    readonly property string motion: ["lively", "calm", "reduced"].includes(config.motion) ? config.motion : "lively"
    // 2 is twice as fast.
    readonly property real speed: Math.max(0.05, Math.min(10, config.speed))
    // Multiplies every corner; 0 is square.
    readonly property real roundness: Math.max(0, Math.min(1.5, config.roundness))
    // Multiplies how opaque the panels, menus and bar pills are.
    readonly property real opacity: Math.max(0, config.opacity)
    // Multiplies gaps, paddings and heights: less is tighter.
    readonly property real density: Math.max(0.8, Math.min(1.2, config.density))
    // Multiplies text and icons. Heights grow with it, so nothing is cut.
    readonly property real textSize: Math.max(0.8, Math.min(1.3, config.textSize))
}
