import QtQuick
import qs.style

// The attention pulse: colour and opacity breathing on `target`.
PulseMotion {
    id: root

    property var target
    property color fromColor: Theme.primary
    property color toColor: Theme.error
    property int pulseDuration: 900
    property real minOpacity: 0.45

    period: root.pulseDuration * 2

    function _mix(k: real): color {
        const a = root.fromColor;
        const b = root.toColor;
        return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, a.a + (b.a - a.a) * k);
    }

    // StyledText animates its colour changes; not between the steps of a pulse.
    function _smooth(on: bool): void {
        if (root.target?.smoothColor !== undefined)
            root.target.smoothColor = on;
    }

    onStepped: k => {
        if (!root.target)
            return;
        root._smooth(false);
        root.target.color = root._mix(k);
        root.target.opacity = 1 - (1 - root.minOpacity) * k;
    }

    onRunningChanged: {
        if (!root.running && root.target) {
            root.target.color = root.fromColor;
            root.target.opacity = 1;
            root._smooth(true);
        }
    }
}
