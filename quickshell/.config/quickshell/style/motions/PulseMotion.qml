import QtQuick
import Quickshell

// A looping pulse on PulseClock: `stepped` gives `k`, a sine going 0 -> 1 -> 0
// every `period` ms, and `elapsed`, the ms since it started. Set properties
// directly from it: one with a Behavior would animate between steps and bring
// back the full frame rate.
Scope {
    id: root

    property bool running: false
    property int period: 1800

    signal stepped(real k, real elapsed)

    property bool _counted: false
    property real _start: 0

    function _sync(): void {
        if (root.running === root._counted)
            return;
        root._counted = root.running;
        root._start = Date.now();
        PulseClock.users += root.running ? 1 : -1;
    }

    onRunningChanged: root._sync()
    Component.onCompleted: root._sync()
    Component.onDestruction: {
        if (root._counted)
            PulseClock.users--;
    }

    Connections {
        target: PulseClock
        enabled: root.running

        function onTick(now: real): void {
            const elapsed = now - root._start;
            root.stepped((1 - Math.cos(2 * Math.PI * elapsed / root.period)) / 2, elapsed);
        }
    }
}
