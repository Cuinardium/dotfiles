pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects

import qs.style
import qs.style.motions

// A strip of tabs: a pill slides to the current one, tabs that don't fit
// scroll sideways (wheel, or following the selection) with faded edges.
//
// Tabs are keys; everything shown on a tab comes from functions of its key,
// read in bindings (so they update with whatever they read):
//   labelFor(key)    → text (default: the key)
//   iconFor(key)     → {name, filled, active} or null: a leading icon
//   dotFor(key)      → bool: a trailing dot
//   progressFor(key) → {running, progress} or null: a bar under the label
// `separatorBefore` splits the strip in two groups at that index.
//
// A plain Flickable + Row, not a ListView: a ListView resets its currentIndex
// and scroll whenever its model array is replaced, which callers do often (a
// listing, a fetched image), and would leave the pill on one tab and the
// highlighted label on another. Here both follow `current`.
Item {
    id: root

    property var tabs: []
    property string current: ""
    // Off while the panel is hidden: scrolls then jump instead of animating.
    property bool animate: true
    property int separatorBefore: -1

    property var labelFor: key => key
    property var iconFor: null
    property var dotFor: null
    property var progressFor: null

    signal picked(string key)

    implicitHeight: 36

    readonly property bool overflowing: tabRow.width > flick.width + 1
    readonly property real fadeWidth: 36

    readonly property bool _split: root.separatorBefore > 0 && root.separatorBefore < root.tabs.length
    readonly property var _first: root._split ? root.tabs.slice(0, root.separatorBefore) : root.tabs
    readonly property var _second: root._split ? root.tabs.slice(root.separatorBefore) : []

    // Found by key: no index can go stale when the list changes.
    readonly property Item currentTab: {
        const kids = tabRow.children;
        for (let i = 0; i < kids.length; i++) {
            if (kids[i].key === root.current)
                return kids[i];
        }
        return null;
    }

    // Brings the current tab into view, clear of the faded edges.
    function reveal(animate: bool): void {
        const t = root.currentTab;
        if (!t)
            return;
        const max = Math.max(0, tabRow.width - flick.width);
        const from = scroll.running ? scroll.to : flick.contentX;
        let x = from;
        if (t.x - root.fadeWidth < x)
            x = t.x - root.fadeWidth;
        else if (t.x + t.width + root.fadeWidth > x + flick.width)
            x = t.x + t.width + root.fadeWidth - flick.width;
        x = Math.max(0, Math.min(x, max));
        if (x === from)
            return;
        scroll.stop();
        if (animate && root.animate) {
            scroll.to = x;
            scroll.start();
        } else {
            flick.contentX = x;
        }
    }

    onCurrentTabChanged: Qt.callLater(root.reveal, true)
    onWidthChanged: Qt.callLater(root.reveal, false)

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: tabRow.width
        contentHeight: height
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        // Wheel and keys scroll it; dragging would only fight the clicks.
        interactive: false
        clip: true

        onContentWidthChanged: Qt.callLater(root.reveal, false)

        // Fade whichever edge has tabs hidden past it.
        layer.enabled: root.overflowing
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: fade
        }

        Anim {
            id: scroll
            target: flick
            property: "contentX"
            type: Anim.Standard
        }

        SlidingPill {
            target: root.currentTab
            height: root.height
        }

        Row {
            id: tabRow
            height: root.height
            spacing: Tokens.appearance.spacing.smaller / 2

            Repeater {
                model: root._first
                delegate: tabDelegate
            }

            Rectangle {
                visible: root._split
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 16
                color: Qt.alpha(Theme.on_surface_variant, 0.3)
            }

            Repeater {
                model: root._second
                delegate: tabDelegate
            }
        }
    }

    Rectangle {
        id: fade
        anchors.fill: flick
        visible: false
        layer.enabled: true

        readonly property real edge: Math.min(root.fadeWidth, width / 4) / Math.max(width, 1)

        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0
                color: flick.contentX <= 0.5 ? "black" : "transparent"
            }
            GradientStop {
                position: fade.edge
                color: "black"
            }
            GradientStop {
                position: 1 - fade.edge
                color: "black"
            }
            GradientStop {
                position: 1
                color: flick.contentX >= tabRow.width - flick.width - 0.5 ? "black" : "transparent"
            }
        }
    }

    // Vertical wheels scroll the strip sideways too.
    WheelHandler {
        target: null
        enabled: root.overflowing
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            const pixel = event.pixelDelta.x || event.pixelDelta.y;
            const delta = pixel !== 0 ? pixel : (event.angleDelta.x || event.angleDelta.y) / 2;
            const max = Math.max(0, tabRow.width - flick.width);
            scroll.stop();
            flick.contentX = Math.max(0, Math.min(flick.contentX - delta, max));
            event.accepted = true;
        }
    }

    Component {
        id: tabDelegate

        Item {
            id: tab
            required property string modelData
            readonly property string key: tab.modelData
            readonly property string label: root.labelFor(tab.key)
            readonly property bool isCurrent: tab.key === root.current
            readonly property var icon: root.iconFor ? root.iconFor(tab.key) : null
            readonly property bool dot: root.dotFor ? root.dotFor(tab.key) : false
            readonly property var progress: root.progressFor ? root.progressFor(tab.key) : null

            // Sized for the bold label, so selecting a tab doesn't nudge the
            // ones after it.
            width: labelRow.implicitWidth + 2 * Tokens.appearance.padding.larger
            height: root.height

            TextMetrics {
                id: boldName
                text: tab.label
                font.family: nameText.font.family
                font.pointSize: nameText.font.pointSize
                font.weight: Font.DemiBold
            }

            Row {
                id: labelRow
                anchors.centerIn: parent
                spacing: 4

                MaterialIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: tab.icon !== null
                    text: tab.icon?.name ?? ""
                    fill: tab.icon?.filled ? 1 : 0
                    color: tab.isCurrent || tab.icon?.active ? Theme.primary : Theme.on_surface_variant
                    font.pointSize: Tokens.appearance.fontSize.small
                }

                StyledText {
                    id: nameText
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.ceil(boldName.advanceWidth)
                    horizontalAlignment: Text.AlignHCenter
                    text: tab.label
                    color: tab.isCurrent ? Theme.primary : Theme.on_surface_variant
                    font.pointSize: Tokens.appearance.fontSize.small
                    font.weight: tab.isCurrent ? Font.DemiBold : Font.Normal
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: tab.dot
                    width: 6
                    height: 6
                    radius: 3
                    color: Theme.primary
                }
            }

            FetchBar {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 4
                width: labelRow.implicitWidth
                height: 3
                running: tab.progress?.running ?? false
                progress: tab.progress?.progress ?? 0
                opacity: tab.progress?.running ? 1 : 0
                visible: opacity > 0

                Behavior on opacity {
                    Anim {
                        type: Anim.StandardSmall
                    }
                }
            }

            StateLayer {
                radius: Tokens.appearance.rounding.full
                effectColor: Theme.primary
                acceptsWheel: false
                onClicked: root.picked(tab.key)
            }
        }
    }
}
