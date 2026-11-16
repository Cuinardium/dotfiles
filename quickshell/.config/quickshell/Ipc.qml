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

        // name: "power" | "run" | "notifications" | "quick" | "wallpaper" | "slideshow"
        function toggle(name: string): void {
            const key = ipcRoot.menuKey(name);
            if (key)
                ShellState.menus[key] = !ShellState.menus[key];
        }
        function open(name: string): void {
            const key = ipcRoot.menuKey(name);
            if (key)
                ShellState.menus[key] = true;
        }
        // JSON of every panel's open flag, e.g. {"wallpaper":true}
        function state(): string {
            const m = ShellState.menus;
            return JSON.stringify({
                power: m.powerMenu, run: m.runMenu,
                notifications: m.notificationsOpen, quick: m.quickSettings,
                wallpaper: m.wallpaper, slideshow: m.slideshow
            });
        }
        function close(name: string): void {
            const key = ipcRoot.menuKey(name);
            if (key)
                ShellState.menus[key] = false;
        }
        function closeAll(): void {
            ShellState.menus.powerMenu = false;
            ShellState.menus.runMenu = false;
            ShellState.menus.notificationsOpen = false;
            ShellState.menus.quickSettings = false;
            ShellState.menus.wallpaper = false;
            ShellState.menus.slideshow = false;
        }
    }

    IpcHandler {
        target: "launcher"

        // mode: "apps" | "calc" | "clipboard"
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
        // JSON {"open", "mode", "query", "selected", "results": [titles]}.
        function state(): string {
            return JSON.stringify({
                open: Launcher.open,
                mode: Launcher.mode,
                query: Launcher.query,
                selected: Launcher.selected,
                results: Launcher.results.slice(0, 10).map(r => r.title)
            });
        }
    }

    function launcherMode(mode: string): bool {
        const ok = ["apps", "calc", "clipboard"].includes(mode);
        if (!ok)
            console.warn(`Ipc: unknown launcher mode "${mode}" (expected apps | calc | clipboard)`);
        return ok;
    }

    IpcHandler {
        target: "quickSettings"

        // page: "main" | "wifi" | "bluetooth"
        function open(page: string): void {
            ShellState.quickSettingsPage = page;
            ShellState.menus.quickSettings = true;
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
            Wallpapers.apply(path, monitor ? [monitor] : []);
        }
        // folder: a library folder name, e.g. "rotation".
        function random(folder: string): void {
            Wallpapers.random(folder, []);
        }
        // Opens the picker on a slideshow feed's tab.
        function openFeed(name: string): void {
            ShellState.menus.wallpaperFeed = name;
            ShellState.menus.wallpaper = true;
        }
    }

    IpcHandler {
        target: "slideshow"

        // The picker (what `slideshow pick` calls).
        function open(): void {
            ShellState.menus.slideshow = true;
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
        target: "agents"

        // JSON list: [{address, kind, state, project, title, urgent, focused, since}]
        function list(): string {
            return JSON.stringify(Agents.agents.map(a => ({
                address: a.address, kind: a.kind, state: a.state, project: a.project,
                title: a.title, urgent: a.urgent, focused: a.focused, since: Agents.sinceOf(a)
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
        function launch(kind: string, dir: string): void {
            Agents.launch(kind, dir);
        }
    }

    function menuKey(name: string): string {
        const keys = {
            power: "powerMenu",
            run: "runMenu",
            notifications: "notificationsOpen",
            quick: "quickSettings",
            wallpaper: "wallpaper",
            slideshow: "slideshow"
        };
        const key = keys[name];
        if (!key)
            console.warn(`Ipc: unknown panel "${name}" (expected power | run | notifications | quick | wallpaper | slideshow)`);
        return key ?? "";
    }
}
