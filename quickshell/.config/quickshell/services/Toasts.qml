pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import qs

// Notifications currently shown as toasts, newest first. Up to `maxVisible`
// stack on screen; a newer one pushes the oldest out (it stays in the history
// panel unless its rule says otherwise).
//
// One timer serves the whole queue: it fires at the soonest deadline. Pausing
// (hover, typing a reply) turns every deadline back into remaining time, so a
// toast resumes where it left off instead of restarting.
Singleton {
    id: root

    readonly property int maxVisible: 3
    readonly property int defaultTimeout: 5000
    readonly property int transientTimeout: 3000
    // Long enough for the toast's slide-out to finish before the notification
    // object goes away (closing it destroys it, which would blank the card
    // mid-animation).
    readonly property int closeDelay: 600

    // Notification objects, newest first.
    property var toasts: []

    // Set by the toast window: pointer over the stack, or a reply field open.
    property bool hovered: false
    // Toast cards whose reply field is open; panel cards never register here.
    property var _replying: []
    readonly property bool replying: root._replying.length > 0
    readonly property bool paused: hovered || replying

    signal closeReplies()

    function setReplyOpen(card: var, open: bool): void {
        const others = root._replying.filter(c => c !== card);
        root._replying = open ? [...others, card] : others;
    }

    // id -> { deadline (ms, 0 = paused or none), remaining (ms, 0 = none), history }
    property var _meta: ({})
    property var _pendingClose: []

    function timeoutFor(notification: var, toast: var): int {
        if (notification.transient)
            return root.transientTimeout;
        if (toast !== "brief" && notification.urgency === NotificationUrgency.Critical)
            return 0;
        // Milliseconds, as sent; -1 and 0 mean "server default".
        if (notification.expireTimeout > 0)
            return Math.round(notification.expireTimeout);
        return root.defaultTimeout;
    }

    // rule: NotificationRules.resolve() result.
    function push(notification: var, rule: var): void {
        const timeout = root.timeoutFor(notification, rule.toast);
        const history = rule.history && !notification.transient;
        const now = Date.now();
        const meta = Object.assign({}, root._meta);
        meta[notification.id] = {
            remaining: timeout,
            deadline: timeout > 0 && !root.paused ? now + timeout : 0,
            history: history
        };
        root._meta = meta;

        // A replaced notification keeps its slot; only its timer restarts.
        if (!root.toasts.includes(notification)) {
            const next = [notification, ...root.toasts];
            const overflow = next.splice(root.maxVisible);
            root.toasts = next;
            for (const old of overflow)
                root._release(old);
        }
        root._schedule();
    }

    // Take a toast off screen. Its notification stays in history unless its
    // rule (or being transient) says it shouldn't.
    function remove(notification: var): void {
        if (!root.toasts.includes(notification))
            return;
        root.toasts = root.toasts.filter(n => n !== notification);
        root._release(notification);
        root._schedule();
    }

    function clear(): void {
        for (const notification of root.toasts.slice())
            root.remove(notification);
    }

    function _release(notification: var): void {
        const meta = root._meta[notification.id];
        if (meta && !meta.history)
            root._pendingClose = [...root._pendingClose, notification];
        const next = Object.assign({}, root._meta);
        delete next[notification.id];
        root._meta = next;
        if (root._pendingClose.length > 0)
            closeTimer.restart();
    }

    function _schedule(): void {
        const now = Date.now();
        let soonest = 0;
        for (const notification of root.toasts) {
            const deadline = root._meta[notification.id]?.deadline ?? 0;
            if (deadline > 0 && (soonest === 0 || deadline < soonest))
                soonest = deadline;
        }
        if (soonest === 0) {
            tick.stop();
            return;
        }
        tick.interval = Math.max(1, soonest - now);
        tick.restart();
    }

    onPausedChanged: {
        const now = Date.now();
        const meta = Object.assign({}, root._meta);
        for (const id in meta) {
            const m = meta[id];
            if (m.remaining <= 0)
                continue;
            if (root.paused && m.deadline > 0)
                meta[id] = Object.assign({}, m, { remaining: Math.max(1, m.deadline - now), deadline: 0 });
            else if (!root.paused && m.deadline === 0)
                meta[id] = Object.assign({}, m, { deadline: now + m.remaining });
        }
        root._meta = meta;
        root._schedule();
    }

    Timer {
        id: tick
        repeat: false
        onTriggered: {
            const now = Date.now();
            for (const notification of root.toasts.slice()) {
                const deadline = root._meta[notification.id]?.deadline ?? 0;
                if (deadline > 0 && deadline <= now + 10)
                    root.remove(notification);
            }
            root._schedule();
        }
    }

    Timer {
        id: closeTimer
        interval: root.closeDelay
        onTriggered: {
            const pending = root._pendingClose;
            root._pendingClose = [];
            for (const notification of pending) {
                // Pushed again while waiting (a replacement): keep it.
                if (notification && !root.toasts.includes(notification))
                    notification.expire();
            }
        }
    }

    // Closed elsewhere (dismissed in the panel, retracted by the app, a swipe):
    // drop it without touching the notification again.
    readonly property var _tracked: Notifications.trackedNotifications.values
    on_TrackedChanged: {
        const alive = root.toasts.filter(n => n && root._tracked.includes(n));
        if (alive.length !== root.toasts.length) {
            const meta = {};
            for (const n of alive)
                meta[n.id] = root._meta[n.id];
            root._meta = meta;
            root.toasts = alive;
            root._schedule();
        }
    }

    // Everything is in the panel once it's open.
    Connections {
        target: ShellState
        function onAboutToOpen(name: string): void {
            if (name === "notifications")
                root.clear();
        }
    }
}
