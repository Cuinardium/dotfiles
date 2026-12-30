pragma ComponentBehavior: Bound

import QtQuick

import qs.components
import qs.services
import qs.services.launcher

// Right-click menu of the agents widget: every running agent with what it is
// doing and for how long, then entries to start a new one in the newest
// agent's project (or $HOME).
PopupMenu {
    id: root

    uiName: "menu:agents"

    readonly property var stateIcons: ({
        working: "progress_activity",
        waiting: "notifications_active",
        done: "check_circle",
        error: "error",
        idle: "radio_button_unchecked"
    })

    rows: {
        void Agents._seen; // re-read `since` when states change
        const rows = Agents.agents.map(agent => {
            const since = Agents.elapsed(Agents.sinceOf(agent));
            const head = agent.label !== "" ? `${agent.name} · ${agent.label}` : agent.name;
            return {
                key: `focus:${agent.address}`,
                icon: root.stateIcons[agent.state] ?? "",
                text: `${head} — ${Agents.stateText(agent.state)} · ${since}`
            };
        });
        if (rows.length > 0)
            rows.push({ separator: true });

        const dir = Agents.lastDir.replace(/\/+$/, "").split("/").pop() || "~";
        rows.push({ key: "choose:", icon: "smart_toy", text: qsTr("New agent in another project…") });
        for (const kind of Agents.kinds)
            rows.push({ key: `launch:${kind}`, icon: "add", text: qsTr("New %1 in %2").arg(Agents.kindNames[kind]).arg(dir) });
        return rows;
    }

    onActivated: key => {
        const [action, value] = [key.slice(0, key.indexOf(":")), key.slice(key.indexOf(":") + 1)];
        if (action === "focus")
            Agents.focus(Agents.agents.find(a => a.address === value));
        else if (action === "choose")
            // Let the popup finish closing before the panel takes the grab.
            Qt.callLater(() => Launcher.show("agents"));
        else if (action === "launch") {
            AgentsLaunch.trackLaunch(Agents.lastDir, value);
            // The empty prompt is required: QML coerces a missing string
            // argument to "undefined".
            Agents.launch(value, Agents.lastDir, "");
        }
    }
}
