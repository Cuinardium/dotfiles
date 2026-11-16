pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Per-app notification rules from notifications.json (next to machine.json).
//
//   { "rules": [
//       { "app": "Hyprshot", "toast": "brief", "history": false },
//       { "summaryContains": "Claude Code", "toast": "brief" },
//       { "app": "Spotify", "toast": false }
//   ] }
//
// A rule matches when every field it sets matches (case-insensitive; "app" is
// compared against the app name and the desktop entry). The first match wins.
//   toast:   true (default) | "brief" (default timeout even if critical) | false
//   history: true (default; false for "brief") — false drops the notification
//            once its toast is gone.
Singleton {
    id: root

    property list<QtObject> _children: [
        FileView {
            path: Quickshell.shellDir + "/notifications.json"
            watchChanges: true
            onFileChanged: reload()

            adapter: JsonAdapter {
                id: config
                // Used when the file doesn't exist: the bar's agents widget
                // already shows agent state ("agents" is what agent-signal
                // sends as; OpenCode's notifier plugin sends as "opencode").
                property var rules: [
                    { app: "agents", toast: "brief" },
                    { app: "opencode", toast: "brief" },
                    { app: "Hyprshot", toast: "brief" }
                ]
            }
        }
    ]

    // Loaded from the file it's a list type, not a JS array (no find()).
    readonly property var rules: config.rules?.length !== undefined ? Array.from(config.rules) : []

    function _contains(haystack: string, needle: var): bool {
        return haystack.toLowerCase().includes(String(needle).toLowerCase());
    }

    function _matches(rule: var, notification: var): bool {
        if (!rule || typeof rule !== "object")
            return false;
        let constrained = false;
        if (rule.app !== undefined) {
            constrained = true;
            const app = String(rule.app).toLowerCase();
            if ((notification.appName ?? "").toLowerCase() !== app && (notification.desktopEntry ?? "").toLowerCase() !== app)
                return false;
        }
        if (rule.summaryContains !== undefined) {
            constrained = true;
            if (!root._contains(notification.summary ?? "", rule.summaryContains))
                return false;
        }
        if (rule.bodyContains !== undefined) {
            constrained = true;
            if (!root._contains(notification.body ?? "", rule.bodyContains))
                return false;
        }
        // A rule with no conditions would swallow everything; treat it as a typo.
        return constrained;
    }

    // { toast: true | "brief" | false, history: bool }
    function resolve(notification: var): var {
        const rule = root.rules.find(r => root._matches(r, notification));
        const toast = rule?.toast === false || rule?.toast === "brief" ? rule.toast : true;
        const history = typeof rule?.history === "boolean" ? rule.history : toast !== "brief";
        return { toast: toast, history: history };
    }
}
