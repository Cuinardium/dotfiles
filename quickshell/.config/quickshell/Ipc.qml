pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import qs
import qs.services
import qs.services.launcher

// Scriptable entry points: `qs ipc call <target> <function> [args]`.
// `qs ipc show` lists everything exposed here.
Item {
    id: ipcRoot

    IpcHandler {
        target: "bar"

        function toggle(): void {
            ShellState.barVisible = !ShellState.barVisible;
        }
        function show(): void {
            ShellState.barVisible = true;
        }
        function hide(): void {
            ShellState.barVisible = false;
        }
        function isVisible(): bool {
            return ShellState.barVisible;
        }
    }

    IpcHandler {
        target: "panels"

        // name: one of ShellState.panelNames (power | run | notifications | quick | wallpaper | slideshow)
        function toggle(name: string): void {
            ShellState.toggle(name);
        }
        function open(name: string): void {
            ShellState.open(name, "");
        }
        // JSON of every panel's open state, e.g. {"wallpaper":true,...}
        function state(): string {
            return JSON.stringify(ShellState.state());
        }
        function close(name: string): void {
            ShellState.close(name);
        }
        function closeAll(): void {
            ShellState.closeAll();
        }
    }

    IpcHandler {
        target: "launcher"

        // mode: "apps" | "calc" | "clipboard" | "agents"
        function open(mode: string): void {
            if (ipcRoot.launcherMode(mode))
                Launcher.show(mode);
        }
        // Opens in `mode`, or closes if already showing it (SUPER+V style).
        function toggle(mode: string): void {
            if (ipcRoot.launcherMode(mode))
                Launcher.toggle(mode);
        }
        // Fills the search field as if typed ("=2+2" switches to calc).
        function query(text: string): void {
            Launcher.typed(text);
        }
        // Runs the selected row (or row `index`, -1 for the selection).
        function activate(index: int): void {
            Launcher.activate(index >= 0 ? index : Launcher.selected);
        }
        // JSON {"open", "mode", "step", "query", "selected", "results": [titles]}.
        function state(): string {
            return JSON.stringify({
                open: Launcher.open,
                mode: Launcher.mode,
                step: Launcher.mode === "agents" ? AgentsLaunch.step : "",
                query: Launcher.query,
                selected: Launcher.selected,
                results: Launcher.results.slice(0, 10).map(r => r.title)
            });
        }
    }

    function launcherMode(mode: string): bool {
        const ok = ["apps", "calc", "clipboard", "agents"].includes(mode);
        if (!ok)
            console.warn(`Ipc: unknown launcher mode "${mode}" (expected apps | calc | clipboard | agents)`);
        return ok;
    }

    IpcHandler {
        target: "quickSettings"

        // page: "main" | "wifi" | "bluetooth"
        function open(page: string): void {
            ShellState.open("quick", page);
        }
    }

    IpcHandler {
        target: "notifications"

        function clear(): void {
            Notifications.clearAll();
        }
        function count(): int {
            return Notifications.count;
        }
    }

    IpcHandler {
        target: "wallpaper"

        // JSON {"primary": name, "monitors": {name: path}} as the shell sees it.
        function state(): string {
            return JSON.stringify({
                primary: Wallpapers.primary,
                monitors: Wallpapers.monitors
            });
        }
        // monitor: a name, or "" for every monitor.
        function apply(path: string, monitor: string): void {
            Wallpapers.apply(path, Wallpapers.targetFor(monitor), -1);
        }
        // folder: a library folder name, e.g. "rotation".
        function random(folder: string): void {
            Wallpapers.random(folder, Wallpapers.targetFor(""));
        }
        // Opens the picker on a slideshow feed's tab.
        function openFeed(name: string): void {
            ShellState.open("wallpaper", name);
        }
    }

    IpcHandler {
        target: "slideshow"

        // The picker (what `slideshow pick` calls).
        function open(): void {
            ShellState.open("slideshow", "");
        }
        // Empty / 0 arguments keep the feed's default (and the focused
        // monitor), like the picker does.
        function start(feed: string, mode: string, interval: int, monitor: string, query: string): void {
            Slideshow.start(feed, { mode: mode, interval: interval, monitor: monitor, query: query });
        }
        // action: "next" | "back" | "pause" | "keep" | "stop"
        function control(id: string, action: string): void {
            Slideshow.control(id, action);
        }
        // Selects a feed in the open picker.
        function select(feed: string): void {
            Slideshow.selectRequested(feed);
        }
        // Asks the CLI again (feeds too); `state` shows the result once in.
        function refresh(): void {
            Slideshow.refresh(true);
        }
        // JSON {"feeds", "sessions", "starting", "error"} as the service sees it.
        function state(): string {
            return JSON.stringify({
                feeds: Slideshow.feeds,
                sessions: Slideshow.sessions,
                starting: Slideshow.starting,
                error: Slideshow.error
            });
        }
    }

    IpcHandler {
        target: "privacy"

        // JSON: {"mic":[apps],"camera":[apps],"screen":bool}
        function status(): string {
            return JSON.stringify({
                mic: Privacy.micApps,
                camera: Privacy.cameraApps,
                screen: Privacy.screenActive
            });
        }
    }

    IpcHandler {
        target: "polkit"

        // JSON {"registered", "active", "message", "action"}. `registered` false
        // means another agent holds the session. No way to answer from here.
        function state(): string {
            return JSON.stringify({
                registered: Polkit.registered,
                active: Polkit.active,
                message: Polkit.active ? Polkit.message : "",
                action: Polkit.active ? Polkit.actionId : ""
            });
        }
        function cancel(): void {
            Polkit.cancel();
        }
    }

    IpcHandler {
        target: "agents"

        // JSON list: [{address, kind, state, project, dir, host, title, urgent, focused, since}]
        function list(): string {
            return JSON.stringify(Agents.agents.map(a => ({
                address: a.address, kind: a.kind, state: a.state, project: a.project,
                dir: a.dir, host: a.host, title: a.title, urgent: a.urgent, focused: a.focused, since: Agents.sinceOf(a)
            })));
        }
        // The bar's agents menu: states + "New agent" entries.
        function menu(): void {
            Agents.menuRequested();
        }
        // The special workspace, pinned to its monitor (same as SUPER + A).
        function toggle(): void {
            Agents.toggleWorkspace();
        }
        // Jumps to the agent that needs you most: waiting, then error, then done.
        function focusNext(): void {
            for (const state of ["waiting", "error", "done"]) {
                const agent = Agents.agents.find(a => a.state === state);
                if (agent)
                    return Agents.focus(agent);
            }
        }
        // kind: "claude" | "opencode" | "pi"; dir: "" for the newest agent's.
        // prompt: the session's first message, "" for none (ipc needs all three).
        function launch(kind: string, dir: string, prompt: string): void {
            Agents.launch(kind, dir, prompt);
        }
    }
}
