pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Notifications
import qs.style
import qs.style.motions
import qs.components

// One notification card: header, body, actions, reply field and progress.
// Height is driven by inner content + 24px vertical padding. Background
// switches to an error tint when urgency === Critical. Swipe sideways (or the
// close button) to dismiss; click the body to activate.
Item {
    id: root

    required property Notification notification
    // Toasts cap the body length; the panel shows everything.
    property bool compact: false
    // See StateLayer.uiName.
    readonly property string uiName: `${root.notification?.appName ?? ""}: ${root.notification?.summary ?? ""}`
    readonly property alias replyOpen: reply.open

    signal dismissed()
    // Body clicked: the owner runs the default action / focuses the sender.
    signal activated()

    readonly property bool isCritical: notification !== null && notification.urgency === NotificationUrgency.Critical
    readonly property real progress: {
        const value = root.notification?.hints?.value;
        return typeof value === "number" ? Math.max(0, Math.min(100, value)) / 100 : -1;
    }

    property real _heightFactor: 1.0
    implicitHeight: (inner.implicitHeight + 2 * Tokens.appearance.padding.large) * Math.max(0, _heightFactor)
    clip: collapseAnim.running

    property real swipeX: 0
    // Out of sight, whatever is left of the swipe: the gap can close.
    onOpacityChanged: root._closeGap()
    property real _lastDragX: 0

    onNotificationChanged: {
        if (notification !== null) {
            dismissTimer.stop()
            swipeOutAnim.stop()
            snapBackAnim.stop()
            collapseAnim.stop()
            swipeX = 0
            _lastDragX = 0
            _heightFactor = 1.0
            reply.open = false
        }
    }

    transform: Translate { x: root.swipeX }
    // A new card is laid out at width 0; keep the division finite for that frame.
    opacity: width > 0 ? Math.max(0.0, 1.0 - Math.abs(swipeX) / (width * 0.6)) : 1.0

    // ── Background ──────────────────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        radius: Tokens.appearance.rounding.normal
        color: root.isCritical ? Surfaces.cardError : Surfaces.card
    }

    // Under the content so buttons and links take their own clicks first.
    TapHandler {
        onTapped: root.activated()
    }

    // ── Content column ───────────────────────────────────────────────────────
    // Anchored left/right/top with 12px margins; bottom is left free so the
    // card's implicitHeight can grow with the content instead of clipping it.
    ColumnLayout {
        id: inner
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: Tokens.appearance.padding.large
        }
        spacing: Tokens.appearance.spacing.extraSmall

        CardHeader {
            Layout.fillWidth: true
            notification: root.notification
            isCritical: root.isCritical
            onCloseClicked: root.swipeOut(1)
        }

        CardBody {
            Layout.fillWidth: true
            notification: root.notification
            compact: root.compact
        }

        CardActions {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.appearance.spacing.extraSmall
            notification: root.notification
            replyOpen: reply.open
            onReplyToggled: reply.open = !reply.open
        }

        InlineReply {
            id: reply
            Layout.fillWidth: true
            notification: root.notification
            onCloseRequested: reply.open = false
        }

        // Download-style progress from the `value` hint.
        Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.appearance.spacing.extraSmall
            Layout.preferredHeight: 3
            visible: root.progress >= 0
            radius: Tokens.appearance.rounding.full
            color: Surfaces.track(Theme.primary)

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.width * Math.max(0, root.progress)
                radius: parent.radius
                color: root.isCritical ? Theme.error : Theme.primary
            }
        }
    }

    DragHandler {
        id: dragger
        // Only feed swipeX; the card moves through its transform.
        target: null
        yAxis.enabled: false
        onActiveTranslationChanged: {
            if (active) {
                root.swipeX = activeTranslation.x
                root._lastDragX = activeTranslation.x
            }
        }
        onActiveChanged: {
            if (!active) {
                if (Math.abs(root._lastDragX) > root.width * 0.35) {
                    root.swipeOut(root._lastDragX > 0 ? 1 : -1)
                } else {
                    snapBackAnim.start()
                }
            }
        }
    }

    Anim {
        id: snapBackAnim
        target: root
        property: "swipeX"
        to: 0
        type: Anim.Highlight
    }

    Anim {
        id: swipeOutAnim
        target: root
        property: "swipeX"
        type: Anim.Panel
    }

    Anim {
        id: collapseAnim
        target: root
        property: "_heightFactor"
        to: 0
        type: Anim.Reflow
        onFinished: {
            if (root.notification) root.notification.dismiss()
            root.dismissed()
        }
    }

    Timer {
        id: dismissTimer
        repeat: false
        onTriggered: root.swipeOut(1)
    }

    // direction: 1 = right, -1 = left
    function swipeOut(direction) {
        if (swipeOutAnim.running || collapseAnim.running)
            return
        swipeOutAnim.to = root.width * 1.5 * direction
        swipeOutAnim.start()
        // A long drag may have taken it out of sight already.
        root._closeGap()
    }

    function _closeGap(): void {
        if (root.opacity === 0 && swipeOutAnim.running && !collapseAnim.running)
            collapseAnim.start();
    }

    function startDismiss(delay) {
        if (delay <= 0) {
            root.swipeOut(1)
            return
        }
        dismissTimer.interval = delay
        dismissTimer.start()
    }

    function closeReply(): void {
        if (reply.open)
            reply.open = false;
    }
}
