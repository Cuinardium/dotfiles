pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.services.launcher
import qs.ipc

import "util/IpcReply.js" as Reply

// Scriptable entry points: `qs ipc call <target> <function> [args]`.
// `qs ipc show` lists everything exposed here; docs/ipc.md explains it.
//
// `ui` operates what is on screen, through the user's own handlers. The rest
// work with nothing open.
Item {
    id: ipcRoot

    UiIpc {}
    SoundIpc {}
    ConnectivityIpc {}
    SystemIpc {}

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
        function query(text: string): string {
            if (!Launcher.open)
                return Reply.fail("the launcher is closed");
            Launcher.typed(text);
            return Reply.ok();
        }
        // Runs the selected row (or row `index`, -1 for the selection).
        function activate(index: int): string {
            if (!Launcher.open)
                return Reply.fail("the launcher is closed");
            return Launcher.activate(index >= 0 ? index : Launcher.selected) ? Reply.ok() : Reply.fail("nothing to run there");
        }
        // Which agent a new one will be: "claude" | "opencode" | "pi".
        function pickKind(kind: string): string {
            if (!Launcher.open || Launcher.mode !== "agents")
                return Reply.fail("the launcher isn't in agents mode");
            if (!Agents.kinds.includes(kind))
                return Reply.fail(`expected ${Agents.kinds.join(" | ")}`);
            AgentsLaunch.pick(kind);
            return Reply.ok();
        }
        // One step back: message, project, apps.
        function back(): string {
            if (!Launcher.open)
                return Reply.fail("the launcher is closed");
            return Launcher.leaveMode() ? Reply.ok() : Reply.fail("already at the first step");
        }
        // JSON {"open", "mode", "step", "kind", "project", "query", "selected", "count", "results": [titles]}.
        function state(): string {
            return JSON.stringify({
                open: Launcher.open,
                mode: Launcher.mode,
                step: Launcher.mode === "agents" ? AgentsLaunch.step : "",
                kind: Launcher.mode === "agents" ? AgentsLaunch.kind : "",
                project: AgentsLaunch.step === "prompt" ? AgentsLaunch.pendingEntry?.dir ?? "" : "",
                query: Launcher.query,
                selected: Launcher.selected,
                count: Launcher.results.length,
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
        // JSON [{id, app, summary, body, urgency, arrived, toast, history, actions: [{id, text}], canReply, progress}], oldest first.
        function list(): string {
            return JSON.stringify(Notifications.trackedNotifications.values.map(n => ({
                id: n.id, app: n.appName, summary: n.summary, body: n.body, urgency: n.urgency,
                arrived: Notifications.arrivalOf(n), toast: Toasts.toasts.includes(n), history: !Notifications.hidden[n.id],
                actions: n.actions.map(a => ({ id: a.identifier, text: a.text })),
                canReply: n.hasInlineReply, progress: n.hints?.value ?? null
            })));
        }
        // What a click on its body does: the default action, else its window.
        function activate(id: int): string {
            const n = ipcRoot.notification(id);
            if (!n)
                return Reply.fail(`no notification ${id}`);
            Toasts.remove(n);
            Notifications.activate(n);
            return Reply.ok();
        }
        // action: an id from `list`.
        function invoke(id: int, action: string): string {
            const n = ipcRoot.notification(id);
            if (!n)
                return Reply.fail(`no notification ${id}`);
            const found = n.actions.find(a => a.identifier === action);
            if (!found)
                return Reply.fail(`no action "${action}"`);
            found.invoke();
            return Reply.ok();
        }
        function reply(id: int, text: string): string {
            const n = ipcRoot.notification(id);
            if (!n)
                return Reply.fail(`no notification ${id}`);
            if (!n.hasInlineReply)
                return Reply.fail("it doesn't take replies");
            if (text.trim() === "")
                return Reply.fail("empty reply");
            n.sendInlineReply(text.trim());
            return Reply.ok();
        }
        function dismiss(id: int): string {
            const n = ipcRoot.notification(id);
            if (!n)
                return Reply.fail(`no notification ${id}`);
            n.dismiss();
            return Reply.ok();
        }
        // Takes the toasts off screen; they stay in the panel.
        function clearToasts(): void {
            Toasts.clear();
        }
    }

    function notification(id: int): var {
        return Notifications.trackedNotifications.values.find(n => n.id === id) ?? null;
    }

    // "" (every monitor) | "landscape" | "portrait" | a monitor's name; null for anything else.
    function wallpaperTarget(name: string): var {
        if (name === "" || Quickshell.screens.some(s => s.name === name))
            return Wallpapers.targetFor(name);
        return Wallpapers.targetsFor("").find(t => t.id === name && t.id !== "monitor") ?? null;
    }

    IpcHandler {
        target: "wallpaper"

        // JSON {"primary": name, "monitors": {name: path}, "busy", "error", "fetching": [feeds]} as the shell sees it.
        function state(): string {
            return JSON.stringify({
                primary: Wallpapers.primary,
                monitors: Wallpapers.monitors,
                busy: Wallpapers.busy,
                error: Wallpapers.error,
                fetching: Wallpapers.fetching
            });
        }
        // JSON [{name, feed, images: [{path, width, height}]}]: folders, then feeds.
        function library(): string {
            return JSON.stringify(Wallpapers.sources.map(s => ({ name: s.name, feed: s.feed, images: s.images })));
        }
        // target: "" for every monitor, "landscape", "portrait" or a name.
        // seed: which of the image's palettes themes the desktop (0-based), -1
        // to leave it. Only known once the picker has shown the image.
        function applyTo(path: string, target: string, seed: int): string {
            const where = ipcRoot.wallpaperTarget(target);
            if (!where)
                return Reply.fail(`unknown target "${target}"`);
            const candidates = Wallpapers.palettes[path]?.candidates.length ?? 0;
            if (seed >= candidates)
                return Reply.fail(candidates === 0 ? "its palettes aren't loaded" : `it has ${candidates} palettes`);
            Wallpapers.apply(path, where, seed);
            return Reply.ok();
        }
        // A fresh image from a feed, applied.
        function fromFeed(feed: string, target: string): string {
            const where = ipcRoot.wallpaperTarget(target);
            if (!where)
                return Reply.fail(`unknown target "${target}"`);
            if (!Wallpapers.feeds.some(f => f.name === feed))
                return Reply.fail(`no feed "${feed}"`);
            Wallpapers.applyFromFeed(feed, where);
            return Reply.ok();
        }
        // Brings more images of a feed in, without applying any.
        function fetch(feed: string, target: string): string {
            const where = ipcRoot.wallpaperTarget(target);
            if (!where)
                return Reply.fail(`unknown target "${target}"`);
            if (!Wallpapers.feeds.some(f => f.name === feed))
                return Reply.fail(`no feed "${feed}"`);
            return Wallpapers.fetchMore(feed, where, 4, false) ? Reply.ok() : Reply.fail("already fetching");
        }
        // Copies a feed image into the library.
        function keep(path: string): string {
            if (!Wallpapers.isFeedImage(path))
                return Reply.fail("not a feed image");
            Wallpapers.keep(path);
            return Reply.ok();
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
        // Hides or shows a feed's cover in the picker.
        function toggleCover(feed: string): string {
            if (SlideshowCovers.isPrivate(feed))
                return Reply.fail("no cover is kept for it");
            SlideshowCovers.toggleHidden(feed);
            return Reply.ok({ hidden: SlideshowCovers.isHidden(feed) });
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
        // JSON {"workspaceOpen", "workspaceUrgent", "needsAttention", "counts"}
        function state(): string {
            return JSON.stringify({
                workspaceOpen: Agents.workspaceOpen, workspaceUrgent: Agents.workspaceUrgent,
                needsAttention: Agents.needsAttention, counts: Agents.counts
            });
        }
        // address: from `list`.
        function focus(address: string): string {
            const agent = Agents.agents.find(a => a.address === address);
            if (!agent)
                return Reply.fail(`no agent ${address}`);
            Agents.focus(agent);
            return Reply.ok();
        }
        // Closes its window, and whatever it was doing.
        function close(address: string): string {
            const agent = Agents.agents.find(a => a.address === address);
            if (!agent)
                return Reply.fail(`no agent ${address}`);
            Agents.close(agent);
            return Reply.ok();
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
            if (!Agents.kinds.includes(kind))
                return;
            // Same validation and fallback as Agents.launch, so history matches the launch.
            AgentsLaunch.trackLaunch(dir || Agents.lastDir, kind);
            Agents.launch(kind, dir, prompt);
        }
    }
}
