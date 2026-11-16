pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Notifications
import qs

// The notification server plus what the protocol doesn't keep: arrival
// times, and which notifications stay out of the history panel.
Singleton {
    id: root

    readonly property alias trackedNotifications: server.trackedNotifications

    NotificationServer {
        id: server

        // Advertise everything the cards can render; clients only send actions,
        // markup, images and reply fields to servers that claim them.
        actionsSupported: true
        actionIconsSupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        imageSupported: true
        inlineReplySupported: true
        persistenceSupported: true
        // Download progress (0-100) sent by some apps; not exposed otherwise.
        extraHints: ["value"]

        onNotification: notification => root._receive(notification)
    }

    // Survives a shell reload along with the notifications themselves
    // (keepOnReload). Has to be a direct child of the singleton to be found
    // by the reload.
    PersistentProperties {
        id: store
        reloadableId: "notifications"
        // JSON strings: a JS object can't cross into the reloaded engine.
        property string arrivals: "{}"
        property string hidden: "{}"
    }

    // id -> arrival (ms since epoch); the protocol has no timestamp.
    readonly property var arrivals: JSON.parse(store.arrivals)
    // id -> true for notifications kept out of the history panel (transient,
    // or their rule says so) while their toast is up.
    readonly property var hidden: JSON.parse(store.hidden)

    function _receive(notification: var): void {
        notification.tracked = true;
        root._stamp(notification);

        const rule = NotificationRules.resolve(notification);
        const history = rule.history && !notification.transient;
        if (!history)
            root._setHidden(notification.id, true);

        if (rule.toast !== false)
            Toasts.push(notification, rule);
        else if (!history)
            notification.dismiss();
    }

    // Also drops entries of notifications that are gone, here rather than on
    // `closed` so it covers ones restored by a reload too.
    function _stamp(notification: var): void {
        const live = new Set(trackedNotifications.values.map(n => String(n.id)));
        const arrivals = {};
        for (const id in root.arrivals) {
            if (live.has(id))
                arrivals[id] = root.arrivals[id];
        }
        // A replacement keeps its id; it's news again, so it moves to now.
        arrivals[notification.id] = Date.now();
        store.arrivals = JSON.stringify(arrivals);

        const hidden = {};
        for (const id in root.hidden) {
            if (live.has(id))
                hidden[id] = true;
        }
        store.hidden = JSON.stringify(hidden);
    }

    function _setHidden(id: int, hidden: bool): void {
        const next = Object.assign({}, root.hidden);
        if (hidden)
            next[id] = true;
        else
            delete next[id];
        store.hidden = JSON.stringify(next);
    }

    // What the history panel shows, oldest first.
    readonly property var history: trackedNotifications.values.filter(n => !root.hidden[n.id])
    readonly property int count: history.length
    property bool hasNotifications: count > 0

    function arrivalOf(notification: var): real {
        return root.arrivals[notification?.id] ?? Date.now();
    }

    // "now", "3m", "2h", "4d". Refreshes with Time's minute clock.
    function relativeTime(notification: var): string {
        void Time.now;
        const s = Math.max(0, Math.floor((Date.now() - arrivalOf(notification)) / 1000));
        if (s < 60)
            return qsTr("now");
        if (s < 3600)
            return `${Math.floor(s / 60)}m`;
        if (s < 86400)
            return `${Math.floor(s / 3600)}h`;
        return `${Math.floor(s / 86400)}d`;
    }

    // Header icon: the sender's icon, else its desktop entry's, else "".
    function iconOf(notification: var): string {
        const icon = notification?.appIcon ?? "";
        if (icon.startsWith("/"))
            return "file://" + icon;
        if (icon.includes("://"))
            return icon;
        if (icon !== "") {
            const path = Quickshell.iconPath(icon, true);
            if (path !== "")
                return path;
        }
        const entry = notification?.desktopEntry ? DesktopEntries.byId(notification.desktopEntry) : null;
        return entry?.icon ? Quickshell.iconPath(entry.icon, true) : "";
    }

    // Consecutive notifications from the same app, oldest group first:
    // [{ key, appName, members: [newest first] }]. The key stays put while
    // the group's oldest member lives, so the panel can keep its delegate.
    readonly property var groups: {
        const groups = [];
        for (const notification of history) {
            const app = (notification.desktopEntry || notification.appName || "").toLowerCase();
            const last = groups[groups.length - 1];
            if (last && last.app === app) {
                last.members.unshift(notification);
            } else {
                groups.push({
                    key: `${app}:${notification.id}`,
                    app: app,
                    appName: notification.appName,
                    members: [notification]
                });
            }
        }
        return groups;
    }

    function group(key: string): var {
        return groups.find(g => g.key === key) ?? null;
    }

    // The sender's window: desktop entry or app name against the toplevel's
    // app id / class, allowing reverse-DNS ids ("org.gnome.Nautilus").
    function senderWindow(notification: var): var {
        const keys = [notification?.desktopEntry, notification?.appName].filter(k => !!k).map(k => k.toLowerCase());
        if (keys.length === 0)
            return null;
        return (Hyprland.toplevels?.values ?? []).find(t => {
            const id = (t.wayland?.appId ?? t.lastIpcObject?.class ?? "").toLowerCase();
            return id !== "" && keys.some(k => id === k || id.endsWith("." + k));
        }) ?? null;
    }

    function defaultAction(notification: var): var {
        return (notification?.actions ?? []).find(a => a.identifier === "default") ?? null;
    }

    // Toast body click / Enter in the panel: the "default" action if the app
    // has one, else bring its window up. Either way the notification is handled.
    function activate(notification: var): void {
        if (!notification)
            return;
        const action = defaultAction(notification);
        if (action) {
            action.invoke();
        } else {
            const window = senderWindow(notification);
            if (window)
                Hyprland.dispatch(`hl.dsp.focus({ window = "address:0x${window.address}" })`);
        }
        // invoke() already closes non-resident notifications.
        if (notification.tracked && !(action && notification.resident))
            notification.dismiss();
    }

    // Copy first: dismiss() removes the entry from the live model while iterating.
    function clearAll() {
        for (const notification of trackedNotifications.values.slice())
            notification.dismiss();
    }
}
