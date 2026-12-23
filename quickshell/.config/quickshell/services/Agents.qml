pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland

import qs
import qs.util

// Running agents (Claude Code, OpenCode, pi) and what each one is doing.
//
// Hyprland window tags are the single source of truth (see agent-signal in
// scripts/.local/bin): an agent window has class "agent" (agent-launch) or is
// any terminal tagged agent-kind:* (agent-window), has at most one
// agent-state:* tag, and urgent* while it wants attention and isn't focused.
// OpenCode Desktop counts as one agent, whatever its sessions are doing.
// Nothing is stored here except when each state was first seen, so a reload
// mid-turn comes back with the right states.
Singleton {
    id: root

    readonly property string workspaceName: "special:agents"
    readonly property var kinds: ["claude", "opencode", "pi"]
    readonly property string desktopClass: "ai.opencode.desktop"
    readonly property var kindNames: ({ claude: "Claude Code", opencode: "OpenCode", pi: "pi" })

    // { toplevel, address, kind, name, state, rawState, project, dir, host,
    //   label, title, icon, urgent, focused }, in creation order. See sinceOf() for
    // timing.
    readonly property var agents: {
        void root._revision;
        return (Hyprland.toplevels?.values ?? [])
            .filter(t => root.isAgent(t))
            .map(t => root.describe(t));
    }

    readonly property bool hasAgents: root.agents.length > 0
    readonly property int workingCount: root.agents.filter(a => a.state === "working").length
    // What makes the robot beep: someone asked for you, or finished/failed
    // while you were looking elsewhere.
    readonly property bool needsAttention: root.agents.some(a => a.state === "waiting" || ((a.state === "done" || a.state === "error") && a.urgent))
    readonly property var counts: {
        const counts = { working: 0, waiting: 0, done: 0, error: 0, idle: 0 };
        for (const agent of root.agents)
            counts[agent.state]++;
        return counts;
    }

    readonly property bool workspaceOpen: {
        void root._revision;
        return (Hyprland.monitors?.values ?? []).some(m => (m.lastIpcObject?.specialWorkspace?.name ?? "") === root.workspaceName);
    }
    // OpenCode rings BEL and gets the native urgent hint instead of a tag.
    readonly property bool workspaceUrgent: (Hyprland.workspaces?.values ?? []).find(w => w.name === root.workspaceName)?.urgent ?? false

    // Directory "New agent" entries start in: the newest agent's, else $HOME.
    readonly property string lastDir: {
        const withDir = root.agents.filter(a => a.dir !== "");
        return withDir.length > 0 ? withDir[withDir.length - 1].dir : (Quickshell.env("HOME") ?? "");
    }

    // Bumped on every refresh so bindings that read lastIpcObject (which is not
    // a notifying property) re-evaluate.
    property int _revision: 0
    // address -> { state, since }: when the current state was first seen.
    property var _seen: ({})

    function isAgent(toplevel: var): bool {
        return ["agent", root.desktopClass].includes(root.classOf(toplevel)) || root.tagValue(toplevel?.lastIpcObject?.tags, "agent-kind:") !== "";
    }

    function classOf(toplevel: var): string {
        return toplevel?.lastIpcObject?.class ?? toplevel?.wayland?.appId ?? "";
    }

    // By kind: an ordinary terminal's title doesn't have to name its agent.
    function iconFor(kind: string, title: string): string {
        const key = ({ claude: "claude", opencode: "opencode", pi: "pi-" })[kind] ?? title;
        return IconMap.getMatch("agent", key).icon;
    }

    function tagValue(tags: var, prefix: string): string {
        const tag = (tags ?? []).find(t => t.startsWith(prefix));
        // Rule-applied tags are dynamic and stored with a trailing "*".
        return tag ? tag.slice(prefix.length).replace(/\*$/, "") : "";
    }

    function kindFromTitle(title: string): string {
        const match = IconMap.getMatch("agent", title).title;
        if (match === "Claude Code")
            return "claude";
        if (match === "OpenCode")
            return "opencode";
        if (match === "pi Harness")
            return "pi";
        return "";
    }

    function describe(toplevel: var): var {
        const ipc = toplevel.lastIpcObject ?? {};
        const tags = ipc.tags ?? [];
        const address = "0x" + toplevel.address;
        const title = toplevel.title ?? ipc.title ?? "";
        const desktop = root.classOf(toplevel) === root.desktopClass;
        const kind = desktop ? "opencode" : root.tagValue(tags, "agent-kind:") || root.kindFromTitle(title);
        const urgent = tags.includes("urgent*") || tags.includes("urgent") || (toplevel.urgent ?? false);
        const rawState = root.tagValue(tags, "agent-state:");
        // A finished turn you already looked at is just idle; waiting and error
        // stay put until the agent moves on, since they still need you.
        const state = rawState === "" || (rawState === "done" && !urgent) ? "idle" : rawState;
        const dir = root.tagValue(tags, "agent-dir:");
        const project = dir !== "" ? dir.replace(/\/+$/, "").split("/").pop() : "";
        // Where the agent's server runs, when it isn't this machine (agent-launch
        // tags OpenCode windows opened in a devbox mirror dir with agent-host:devbox).
        const host = root.tagValue(tags, "agent-host:");
        // OpenCode's title is "OC | <session>": the session says more than the
        // project. Claude/pi titles are just ids.
        const session = title.startsWith("OC | ") ? title.slice(5) : "";
        const label = [host, project, session].filter(s => s !== "").join(" · ");
        return {
            toplevel: toplevel,
            address: address,
            kind: kind,
            state: state,
            rawState: rawState,
            dir: dir,
            project: project,
            host: host,
            label: label.length > 40 ? label.slice(0, 39) + "…" : label,
            title: title,
            icon: root.iconFor(kind, title),
            name: desktop ? "OpenCode Desktop" : root.kindNames[kind] ?? "Agent",
            urgent: urgent,
            focused: toplevel.activated ?? false
        };
    }

    // When the agent entered its current state (best effort: resets on reload).
    // Kept out of `agents` itself, which would otherwise depend on what its own
    // change handler writes.
    function sinceOf(agent: var): real {
        return root._seen[agent?.address]?.since ?? Date.now();
    }

    onAgentsChanged: {
        const next = {};
        const now = Date.now();
        for (const agent of root.agents) {
            const seen = root._seen[agent.address];
            next[agent.address] = seen?.state === agent.state ? seen : { state: agent.state, since: now };
        }
        root._seen = next;
    }

    // "3m", "1h", "now".
    function elapsed(since: real): string {
        const s = Math.max(0, Math.floor((Date.now() - since) / 1000));
        if (s < 60)
            return qsTr("now");
        if (s < 3600)
            return `${Math.floor(s / 60)}m`;
        return `${Math.floor(s / 3600)}h`;
    }

    function stateText(state: string): string {
        return ({
            working: qsTr("working"),
            waiting: qsTr("waiting"),
            done: qsTr("done"),
            error: qsTr("error"),
            idle: qsTr("idle")
        })[state] ?? state;
    }

    // Hyprland moves a special workspace (and every window in it) to whichever
    // monitor toggles it, so it's always toggled from its owner, like SUPER+A.
    function _onOwner(): void {
        const owner = MachineConfig.agentsMonitor;
        if (owner !== "" && Hyprland.focusedMonitor?.name !== owner)
            Hyprland.dispatch(`hl.dsp.focus({ monitor = "${owner}" })`);
    }

    function toggleWorkspace(): void {
        root._onOwner();
        Hyprland.dispatch("hl.dsp.workspace.toggle_special('agents')");
    }

    function focus(agent: var): void {
        if (!agent)
            return;
        // Focusing a window in a hidden special workspace would open it on the
        // focused monitor; open it on its owner first. Agents live anywhere, so
        // only for the ones moved there (SUPER + SHIFT + A).
        const inSpecial = agent.toplevel?.lastIpcObject?.workspace?.name === root.workspaceName;
        if (inSpecial && !root.workspaceOpen)
            root.toggleWorkspace();
        Hyprland.dispatch(`hl.dsp.focus({ window = "address:${agent.address}" })`);
    }

    function close(agent: var): void {
        if (agent)
            Hyprland.dispatch(`hl.dsp.window.close({ window = "address:${agent.address}" })`);
    }

    // Start an agent window directly: no terminal, no leftover window.
    // `prompt` becomes the session's first message; pass "" for none (QML turns
    // a missing string argument into "undefined").
    function launch(kind: string, dir: string, prompt: string): void {
        if (!root.kinds.includes(kind))
            return;
        const args = [Quickshell.env("HOME") + "/.local/bin/agent-launch", kind, dir || root.lastDir];
        const text = prompt.trim();
        if (text !== "") {
            args.push("--");
            // opencode takes the initial prompt as a flag; claude and pi take
            // it as a positional message.
            if (kind === "opencode")
                args.push("--prompt", text);
            else
                args.push(text);
        }
        Quickshell.execDetached(args);
    }

    // Asks the bar widget to toggle its agents menu (IPC / keybinds).
    signal menuRequested()

    function refresh(): void {
        refreshTimer.restart();
    }

    Timer {
        id: refreshTimer

        interval: 100
        onTriggered: {
            Hyprland.refreshToplevels();
            Hyprland.refreshMonitors();
        }
    }

    // lastIpcObject only updates after refreshToplevels() replies; bump the
    // revision a moment later so bindings see the new tags.
    Timer {
        id: revisionTimer

        interval: 150
        onTriggered: root._revision++
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            switch (event.name) {
            case "custom":
                // claude-urgent / pi-urgent: hooks from before agent-signal.
                if (!["agent-state", "claude-urgent", "pi-urgent"].includes(event.data))
                    return;
                break;
            case "activespecialv2":
            case "activewindowv2":
            case "openwindow":
            case "closewindow":
            case "windowtitlev2":
            case "urgent":
            case "movewindowv2":
                break;
            default:
                return;
            }
            root.refresh();
            revisionTimer.restart();
        }
    }

    // `since` labels age on their own.
    Timer {
        interval: 30000
        running: root.hasAgents
        repeat: true
        onTriggered: root._revision++
    }

    Component.onCompleted: root.refresh()
}
