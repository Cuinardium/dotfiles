# Quickshell

QtQuick desktop shell (bar, panels, menus) for Hyprland. Entry point: `shell.qml`.

```
bar/          bar + widgets (workspaces, agent scratchpad, audio, clock, ...)
panels/       run menu, power menu, notifications
components/   shared styled QML primitives
style/        colours, sizes, surfaces and motion (see Look and motion)
MachineConfig.qml   reads machine.json (machine-local values)
notifications.json  per-app notification rules (see below)
Shortcuts.qml       GlobalShortcut handlers (see below)
Ipc.qml             `qs ipc` targets (see below)
docs/plans/         plans for upcoming features
```

## Look and motion

`style/style.json` changes the whole shell, live:

| Setting | Values | What it does |
|---|---|---|
| `motion` | `lively`, `calm`, `reduced` | movement overshoots a little, doesn't, or is instant and only fades remain |
| `speed` | 0.05 to 10 | 2 is twice as fast |
| `roundness` | 0 to 1.5 | multiplies every corner; 0 is square |
| `opacity` | 0 and up | multiplies how opaque panels, menus and bar pills are |
| `density` | 0.8 to 1.2 | multiplies gaps, paddings and heights; less is tighter |
| `textSize` | 0.8 to 1.3 | multiplies text and icons; heights grow with it |

Components never pick numbers. They say what something is and `style/` decides:
`Anim { type: Anim.Panel }` for motion (the types are listed in
`style/motions/Anim.qml`), `Surfaces` for backgrounds, tints and the corner of a
thing inside another (`Surfaces.inner`), `Tokens.size` for heights, `Tokens` for
the rest. `bun test style` fails when a fixed value is added outside `style/`.

Build with what is in `components/` before drawing something new:

| For | Use |
|---|---|
| a background that floats | `SurfaceRect` (edge panels: `panels/PanelShell`) |
| a one-line field, passwords included | `TextField` |
| a button | `ActionButton` (`tonal`, `compact`), `IconButton` (`tonal`, `active`) |
| choosing one of a few | `ChipGroup`; `TabStrip` when they may not fit |
| marking what is selected in a row, list or grid | `SelectionMark`, with `ScrollAnim` to keep it in view |
| something that unfolds | `Expander`, `ExpandIcon` |
| "working on it" | `BusyPulse` |

## Shortcuts and IPC

Global shortcuts (bind with `hl.dsp.global("quickshell:<name>")`):
`toggle-bar`, `toggle-power-menu`, `toggle-run-menu`, `toggle-clipboard`,
`toggle-agents-launcher`, `toggle-notifications`, `toggle-quick-settings`,
`toggle-wallpaper`, `toggle-slideshow`, `clear-notifications`.

Scripts can drive the shell with `qs ipc call <target> <function> [args]`
(`qs ipc show` lists everything):

- `ui` clicks, types, scrolls and reads whatever is on screen, for testing.
- The rest (`panels`, `launcher`, `audio`, `wifi`, `notifications`...) work with
  nothing open.

[docs/ipc.md](.config/quickshell/docs/ipc.md) explains them and
[docs/interactions.md](.config/quickshell/docs/interactions.md) maps everything a person
can do in the shell to its call.

Panels open on the monitor that has focus when they open.

## Testing

`~/.config/quickshell/tests/qa/qa test` tries the shell in a throwaway copy of
the desktop; the same tool takes screenshots and checks animations. See
[tests/qa/README.md](.config/quickshell/tests/qa/README.md).

## Launcher: agent picker

The launcher has a fourth mode, `agents` (`>` as the first character of a
query, or `SUPER + CTRL + A`), with two steps:

1. **project** — directories ranked by `zoxide query --list --score`, plus the
directories of running agents (the bar launches without a shell, so zoxide
never saw those) and `$HOME`. An empty query puts the dir an agent was started
in last first, else `$HOME`, so `>` + `↵` always works. `c` / `p` / `o` before
the name picks Claude Code / pi / OpenCode (default: the last used).
2. **first message** — the chosen dir and the field for the first
message. Type it (or leave it empty) and `↵`. `⌫` on an empty field
goes back to step 1.

```
> dotfiles              ↵  →  "revisá el workflow"  ↵
> c dotfiles            ↵  →  ↵                       (picks Claude Code in step 1, no first message)
```

**No terminal is opened**: the terminal used to be only supplying `$PWD`, so
there is no leftover window to go back and close.

`services/launcher/AgentsLaunch.qml` owns both steps;
`~/.cache/launcher-agents.json` remembers the last kind and the dirs actually
used for agents (zoxide ranks where you `cd`, not where you open agents). The
bar's right-click agents menu also has "New agent in another project…" to open
this mode. See [docs/plans/agents-launcher.md](docs/plans/agents-launcher.md).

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

## Polkit agent

Quickshell is the session's polkit agent: `services/Polkit.qml` takes the
requests and `panels/polkit/` shows the password dialog. Only one agent can
register per session, so `hyprpolkitagent` must not be started as well.

- Test it: `pkexec true`.
- Not showing up: `qs ipc call polkit state`. With `"registered": false`, run
  `systemctl --user stop hyprpolkitagent` and restart Quickshell (it registers
  once per process; a hot reload doesn't retry).
- Fallback while the shell is down: `systemctl --user start hyprpolkitagent`.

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
New agents can be started from the launcher's `>` mode without a terminal
(see above), or with `qs ipc call launcher toggle agents` /
`qs ipc call agents launch <kind> <dir> <prompt>` (`""` for no prompt).
