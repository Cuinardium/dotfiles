pragma Singleton

import QtQuick
import Quickshell

// One slow clock for every looping pulse. An Animation redraws the whole bar at
// the monitor's rate for as long as it runs, and so does Hyprland behind it; a
// pulse that takes over a second doesn't need that. Sharing the clock also puts
// all of them on the same frames, so several cost the same as one.
Singleton {
    id: root

    readonly property int fps: 20
    // Pulses running now; the clock stops with the last one.
    property int users: 0

    signal tick(real now)

    Timer {
        interval: Math.round(1000 / root.fps)
        repeat: true
        running: root.users > 0
        onTriggered: root.tick(Date.now())
    }
}
