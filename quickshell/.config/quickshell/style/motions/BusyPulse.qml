import qs.style

// "Working on it": `target`, usually an icon, breathes until it is done.
PulseMotion {
    id: root

    required property var target

    period: Tokens.appearance.animDurations.pulse * 2
    onStepped: k => root.target.scale = 1 - 0.18 * k
    onRunningChanged: {
        if (!root.running)
            root.target.scale = 1;
    }
}
