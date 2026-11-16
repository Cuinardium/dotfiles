# Quickshell

QtQuick desktop shell (bar, panels, menus) for Hyprland. Entry point: `shell.qml`.

```
bar/          bar + widgets (workspaces, agent scratchpad, audio, clock, ...)
panels/       run menu, power menu, notifications
components/   shared styled QML primitives
style/        theme + motion tokens (matugen generated)
MachineConfig.qml   reads machine.json (machine-local values)
notifications.json  per-app notification rules (see below)
Shortcuts.qml       GlobalShortcut handlers (see below)
Ipc.qml             `qs ipc` targets (see below)
docs/plans/         plans for upcoming features
```

## Shortcuts and IPC

Global shortcuts (bind with `hl.dsp.global("quickshell:<name>")`):
`toggle-bar`, `toggle-power-menu`, `toggle-run-menu`, `toggle-notifications`,
`clear-notifications`.

Scripts can drive the shell with `qs ipc call <target> <function> [args]`
(`qs ipc show` lists everything):

| Target | Functions |
|--------|-----------|
| `bar` | `toggle`, `show`, `hide`, `isVisible` |
| `panels` | `toggle <name>`, `open <name>`, `close <name>`, `closeAll` (`power`, `run`, `notifications`) |
| `notifications` | `clear`, `count` |
| `privacy` | `status` (JSON of apps using mic/camera, and whether the screen is shared) |

Panels open on the monitor that has focus when they open.

## Machine-local display config

Create `~/.config/quickshell/machine.json` (gitignored). A `machine.json.sample` with the
same keys is shipped, and every key has a sane default, so the file is optional on a new
machine.

```json
{
    "primaryScreen": "HDMI-A-1",
    "agentsMonitor": "HDMI-A-1",
    "iconFontSize": 22,
    "iconSpacing": " ",
    "thermalPath": "/sys/class/hwmon/hwmon0/temp1_input"
}
```

| Key | Description | Default |
|-----|-------------|---------|
| `primaryScreen` | Screen name for bar/panels (`hyprctl monitors`) | first detected screen |
| `agentsMonitor` | Screen that owns the agent scratchpad (SUPER + A). Must match `agents_monitor` in `~/.config/hypr/modules/hardware/monitors.local.lua`; see [hyprland/README.md](../hyprland/README.md) for why. | `primaryScreen` |
| `iconFontSize` | Workspace pill icon size in px | `22` |
| `iconSpacing` | Separator between workspace icons | `" "` |
| `thermalPath` | hwmon file used by the temperature widget | auto-detected at startup (`coretemp` / `k10temp`); the key only overrides it |

`MachineConfig.qml` is the only place that reads the JSON; widgets ask the singleton
(`MachineConfig.primaryScreen`, `MachineConfig.agentsMonitor`, ...). If `agentsMonitor` is
empty, `Agents.toggleWorkspace()` does not move focus and just toggles the workspace.

## Notification rules

`~/.config/quickshell/notifications.json` (gitignored, optional; copy
`notifications.json.sample`) holds per-app rules, read by `services/NotificationRules.qml`.
The first rule whose fields all match wins (`app` against the app name or desktop entry,
`summaryContains`, `bodyContains`; case-insensitive):

```json
{ "rules": [
    { "app": "Hyprshot", "toast": "brief", "history": false },
    { "summaryContains": "Claude Code", "toast": "brief" },
    { "app": "Spotify", "toast": false }
] }
```

| Field | Values | Default |
|-------|--------|---------|
| `toast` | `true`, `"brief"` (normal timeout even when critical), `false` (straight to history) | `true` |
| `history` | keep it in the panel after the toast | `true`, `false` for `"brief"` |

Without the file, `agents`, `opencode` and `Hyprshot` are brief. Toasts stack up to three;
transient ones last 3s and skip history, critical ones stay until dismissed, hovering
pauses them all. `docs/notify-test.sh reply|default|progress` covers what `notify-send`
can't (inline reply, default action, progress updates).

`services/Agents.qml` lists the running agents and their state from Hyprland window tags
(protocol in [hyprland/README.md](../hyprland/README.md#agent-state-window-tags)); the bar's
`AgentWidget` shows one glyph per agent. `qs ipc call agents list|menu|toggle|focusNext|launch`.
