import QtQuick

import qs.style.motions

// Scrolls a view (`target`) just enough to show something in it. For views that
// place their highlight by hand, which turns off their own way of doing it.
Anim {
    id: root

    property: "contentY"
    type: Anim.Scroll

    // Shows start..end, never past low..high.
    function show(start: real, end: real, low: real, high: real, animated = true): void {
        const size = root.property === "contentX" ? root.target.width : root.target.height;
        // From where a running scroll is going, not from where it is.
        const from = root.running ? root.to : root.target[root.property];
        let to = from;
        if (start < from)
            to = start;
        else if (end > from + size)
            to = end - size;
        to = Math.max(low, Math.min(to, high));
        if (to === from)
            return;
        root.stop();
        if (animated) {
            root.to = to;
            root.start();
        } else {
            root.target[root.property] = to;
        }
    }

    // A wheel or a drag takes over.
    readonly property Connections _user: Connections {
        target: root.target

        function onMovementStarted(): void {
            root.stop();
        }
    }
}
