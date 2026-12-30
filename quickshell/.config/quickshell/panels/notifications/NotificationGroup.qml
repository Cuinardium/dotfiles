pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import qs
import qs.style
import qs.style.motions
import qs.services
import qs.components

// A run of consecutive notifications from one app in the history panel.
// One notification is just its card; more collapse into the newest card plus
// "+N more", with a header to expand the stack or clear it.
Item {
    id: root

    // Group key from Notifications.groups.
    required property string modelData
    required property int index

    readonly property var group: Notifications.group(root.modelData)
    readonly property var members: root.group?.members ?? []
    readonly property bool stacked: root.members.length > 1
    readonly property Notification newest: root.members[0] ?? null
    property bool expanded: false

    // Driven by the list's remove transition.
    property real _heightFactor: 1.0
    implicitHeight: column.implicitHeight * Math.max(0, _heightFactor)

    // Only the expand/collapse toggle animates the height; a card's own
    // swipe-and-collapse already animates it and must not be chased.
    property bool _animateHeight: false
    Behavior on implicitHeight {
        enabled: root._animateHeight
        Anim { type: Anim.Resize }
    }
    clip: root._animateHeight

    onStackedChanged: if (!root.stacked) root.expanded = false

    function toggle(): void {
        root._animateHeight = true;
        root.expanded = !root.expanded;
        heightAnimEnd.restart();
    }

    Timer {
        id: heightAnimEnd
        interval: Motion.specs[Anim.Resize].duration
        onTriggered: root._animateHeight = false
    }

    // Swipes out the cards on screen, `step` ms apart starting at `delay`, and
    // returns the delay after the last one (for chaining a staggered clear).
    function dismissVisible(delay: int, step: int): int {
        for (let i = 0; i < cards.count; i++) {
            const card = cards.itemAt(i);
            if (card) {
                card.startDismiss(delay);
                delay += step;
            }
        }
        return delay;
    }

    // Delete key: one at a time, newest first.
    function dismissNewest(): void {
        cards.itemAt(0)?.startDismiss(0);
    }

    // Group clear: swipe the visible cards, then drop the hidden rest at once.
    function clear(): void {
        const step = 80;
        const hidden = root.members.slice(cards.count);
        const end = root.dismissVisible(0, step);
        restTimer.pending = hidden;
        restTimer.interval = end + Motion.specs[Anim.Panel].duration / 2 + Motion.specs[Anim.Reflow].duration;
        restTimer.restart();
    }

    Timer {
        id: restTimer
        property var pending: []
        onTriggered: {
            for (const n of pending)
                if (n && n.tracked)
                    n.dismiss();
            pending = [];
        }
    }

    function activate(): void {
        if (!root.newest)
            return;
        Notifications.activate(root.newest);
        ShellState.close("notifications");
    }

    ColumnLayout {
        id: column
        width: parent.width
        spacing: Tokens.appearance.spacing.smaller

        // ── Group header: [app ···] [N] [⌄] [clear] ─────────────────────────
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.appearance.spacing.extraSmall
            visible: root.stacked
            spacing: Tokens.appearance.spacing.extraSmall

            StyledText {
                Layout.fillWidth: true
                text: root.group?.appName ?? ""
                color: Theme.on_surface_variant
                font.pointSize: Tokens.appearance.fontSize.smaller
                elide: Text.ElideRight
            }

            StyledRect {
                implicitWidth: Math.max(height, countLabel.implicitWidth + Tokens.appearance.padding.normal)
                implicitHeight: Tokens.size.badge
                radius: Tokens.appearance.rounding.full
                color: Surfaces.tonal

                StyledText {
                    id: countLabel
                    anchors.centerIn: parent
                    text: root.members.length
                    color: Theme.primary
                    font.pointSize: Tokens.appearance.fontSize.smaller
                }
            }

            IconButton {
                size: Tokens.size.controlTiny
                icon: root.expanded ? "expand_less" : "expand_more"
                label: root.expanded ? qsTr("Collapse") : qsTr("Expand")
                onClicked: root.toggle()
            }

            IconButton {
                size: Tokens.size.controlTiny
                icon: "clear_all"
                iconColor: Theme.error
                label: qsTr("Clear %1").arg(root.group?.appName ?? "")
                onClicked: root.clear()
            }
        }

        Repeater {
            id: cards
            model: ScriptModel {
                values: root.expanded ? root.members : root.members.slice(0, 1)
            }

            NotificationCard {
                required property Notification modelData
                Layout.fillWidth: true
                notification: modelData
                onActivated: {
                    Notifications.activate(modelData);
                    ShellState.close("notifications");
                }
            }
        }

        // ── "+N more" — click to unfold the stack ───────────────────────────
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Tokens.size.controlTiny
            visible: root.stacked && !root.expanded

            StyledText {
                anchors.centerIn: parent
                text: qsTr("+%1 more").arg(root.members.length - 1)
                color: Theme.primary
                font.pointSize: Tokens.appearance.fontSize.smaller
            }

            StateLayer {
                radius: Tokens.appearance.rounding.small
                effectColor: Theme.primary
                onClicked: root.toggle()
            }
        }
    }
}
