pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects

import qs.components
import qs.services
import qs.style
import qs.style.motions

// Feeds as a strip of tabs, like the wallpaper picker's folder tabs: a pill
// slides to the current one, tabs that don't fit scroll sideways (wheel, or
// following the selection) with faded edges. A dot marks feeds with a window
// open (or starting).
Item {
    id: root

    // Feed names, in feeds.toml order.
    required property var names
    property string current: ""
    // Off while the panel is hidden: scrolls then jump instead of animating.
    property bool animate: true

    signal picked(string name)

    implicitHeight: 36

    readonly property bool overflowing: tabRow.width > flick.width + 1
    readonly property real fadeWidth: 36

    // Found by name: no index can go stale when the list changes.
    readonly property Item currentTab: {
        const kids = tabRow.children;
        for (let i = 0; i < kids.length; i++) {
            if (kids[i].name === root.current)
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

        Rectangle {
            id: pill
            readonly property Item tab: root.currentTab
            // No slide in from wherever it last was when it (re)appears.
            property bool animate: false

            visible: pill.tab !== null
            x: pill.tab?.x ?? 0
            width: pill.tab?.width ?? 0
            height: root.height
            radius: Tokens.appearance.rounding.full
            color: Qt.alpha(Theme.primary, 0.18)

            onTabChanged: {
                if (!pill.tab)
                    pill.animate = false;
                else if (!pill.animate)
                    Qt.callLater(() => pill.animate = pill.tab !== null);
            }

            Behavior on x {
                enabled: pill.animate
                Anim {
                    type: Anim.FastSpatial
                }
            }
            Behavior on width {
                enabled: pill.animate
                Anim {
                    type: Anim.FastSpatial
                }
            }
        }

        Row {
            id: tabRow
            height: root.height
            spacing: Tokens.appearance.spacing.smaller / 2

            Repeater {
                model: root.names

                Item {
                    id: tab
                    required property string modelData
                    readonly property string name: tab.modelData
                    readonly property bool isCurrent: tab.name === root.current
                    readonly property bool open: Slideshow.openCount(tab.name) > 0 || Slideshow.starting.some(p => p.feed === tab.name)

                    // Sized for the bold label, so selecting a tab doesn't
                    // nudge the ones after it.
                    width: label.width + 2 * Tokens.appearance.padding.larger
                    height: root.height

                    TextMetrics {
                        id: boldName
                        text: tab.name
                        font.family: nameText.font.family
                        font.pointSize: nameText.font.pointSize
                        font.weight: Font.DemiBold
                    }

                    Row {
                        id: label
                        anchors.centerIn: parent
                        width: Math.ceil(boldName.advanceWidth) + (dot.visible ? dot.width + spacing : 0)
                        spacing: 5

                        StyledText {
                            id: nameText
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.ceil(boldName.advanceWidth)
                            horizontalAlignment: Text.AlignHCenter
                            text: tab.name
                            color: tab.isCurrent ? Theme.primary : Theme.on_surface_variant
                            font.pointSize: Tokens.appearance.fontSize.small
                            font.weight: tab.isCurrent ? Font.DemiBold : Font.Normal
                        }

                        // Opening a feed twice is allowed; the dot makes it a
                        // choice, not a surprise.
                        Rectangle {
                            id: dot
                            anchors.verticalCenter: parent.verticalCenter
                            visible: tab.open
                            width: 6
                            height: 6
                            radius: 3
                            color: Theme.primary
                        }
                    }

                    StateLayer {
                        radius: Tokens.appearance.rounding.full
                        effectColor: Theme.primary
                        acceptsWheel: false
                        onClicked: root.picked(tab.name)
                    }
                }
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
}
