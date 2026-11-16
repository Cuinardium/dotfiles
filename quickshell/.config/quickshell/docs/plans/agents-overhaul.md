# Agents overhaul

Read [README.md](README.md) first for shared conventions.

## Status
Done. Phase 5 was dropped: [launcher-overhaul.md](launcher-overhaul.md) was
trimmed and no longer has a windows provider. `Agents.agents` /
`Agents.focus()` stay available if that comes back.

What changed from the design below, and why:
- **Tags**: dispatch tags are literal (`-urgent` does not remove `urgent*`), but
  the `clear urgent` rule already worked: a rule's `-urgent` effect and its
  `match.tag = "urgent"` both cover `urgent*`. Kept as is.
- **Kind rules**: rule `title` patterns match the *whole* title
  (`"Claude-.*"`); the rules exist (`agent-kind <kind>`) and produce dynamic
  `agent-kind:<kind>*` tags, which the service strips.
- **`agent-dir:<path>`** instead of `agent-project:<basename>`: tags take any
  text (spaces, `/`), and the full path is what "New agent" needs. The bar
  shows its basename.
- **OpenCode v2** plugins are `export default { id, setup(ctx) }` (a v1
  `async ({ $ }) => hooks` export is rejected) and live in a *directory*
  (`plugins/agent-signal/index.js`, auto-discovered; listing it in
  `opencode.json` too would be a duplicate id). They run in the shared
  `opencode serve`, not under the window's kitty, so the window is found by
  session title (`agent-signal --session-title`; the TUI titles its window
  `OC | <session>`), falling back to the only window still titled `OpenCode`.
  Events used: `session.execution.started|succeeded|interrupted|failed`,
  `permission.asked`, `form.created` (questions). Subagent sessions are
  skipped for lifecycle; their permission prompts signal the root session.
- **pi**: `turn_start` → working, `ui_prompt_start` → waiting,
  `agent_settled` + idle → done.
- **Notifications** (phase 4 decision): `agent-signal` notifies (Claude, pi)
  as app `agents`, only when the window isn't focused; OpenCode keeps its
  notifier plugin for that. `Notifications.qml` shows `agents`/`opencode`
  as transient toasts that don't stay in the history, instead of matching
  summaries.
- **Done vs beep** (open question): `done`/`error` beep only while unseen
  (`urgent*`); once focused, `done` shows as idle. `waiting` keeps beeping
  until the agent moves on, since it still needs you.
- **Look** (after a first pass felt cluttered): no dot under "done" (colour
  only), no per-glyph or focused-window backgrounds; the whole pill tints
  while the workspace is open. With agents, the robot and every glyph take
  the same 24px slot so all gaps match, and glyphs are centred on their ink
  (`TextMetrics`), since nerd font icons sit off-centre in their advance.
- IPC: `qs ipc call agents list|menu|toggle|focusNext|launch <kind> <dir>`.

## Goal
Go from "one robot that beeps when *some* agent wants attention" to a bar
element that shows **each running agent** (Claude Code, OpenCode, pi), what
it is doing (working / waiting for you / done / error), and lets you jump
straight to the one that needs you. Keep the robot and the beeping.

## Current state (as of this plan)

**Spawning**: only zsh functions in `zsh/.config/zsh/aliases/programs.zsh`
(lines ~71–120). All run `kitty --class agent --directory $PWD -e <agent>`.
Claude and pi get a fixed title `Claude-<id8>` / `Pi-<id8>` and the id in an
env var (`CLAUDE_INSTANCE_ID`, `PI_INSTANCE_ID`) so their hooks can find
their own window. OpenCode sets its own title (`OpenCode` / `OC | <session>`).

**Placement**: rule `agents` in `hypr/modules/interaction/rules.lua`
(float, 30%×75%, `special:agents silent`). The special workspace is pinned to
`agents_monitor` (`monitors.local.lua`) by `toggleAgents()` in `binds.lua`
(`SUPER+A`) and by `AgentWidget`'s click handler. Quickshell reads the same
monitor from `machine.json` `agentsMonitor` (fallback: primary).

**Attention signals** (three different mechanisms):
| Agent | When | How |
|---|---|---|
| Claude | `Stop` and `Notification` hooks (`claude-code/.claude/hooks/on-stop.sh`, `on-notification.sh`), only if its window isn't focused | tag `+urgent*`, event `claude-urgent`, `notify-send 'Claude Code' ...` |
| pi | `agent_settled` + idle (`pi/.pi/agent/extensions/pi-notifier.ts`), only if unfocused | tag `+urgent*`, event `pi-urgent`, `notify-send Pi ...` |
| OpenCode | external plugin `@mohak34/opencode-notifier` rings BEL; kitty `window_alert_on_bell yes` | native urgent hint; `notify-send --app-name opencode` |

Cleared by the rule `clear urgent` (focus removes tag `urgent`) or natively
on focus. `AgentWidget` checks `workspace.urgent || tags.includes("urgent*")`
and refreshes on `activespecialv2` / the two custom events.

**Gaps**: no per-agent view, no "working" state, OpenCode can't be told
apart, notifications are half-suppressed by hard-coded rules in
`services/Notifications.qml`, nothing can be launched from the shell.

Small things noticed while mapping (fix in phase 1):
- `on-stop.sh` writes a debug file: `echo "$CLAUDE_INSTANCE_ID" > /tmp/hola`.
- Tag spelling differs: producers add `urgent*`, the clear rule matches
  `urgent`. Verify how Hyprland matches dynamic (`*`) tags and use one
  spelling everywhere.
- `toplevel.lastIpcObject.tags` can be undefined before the first refresh (was
  spamming warnings; guarded with `?.` already).

## Design

### 1. One signalling protocol: window tags
Hyprland window tags become the single source of truth for agent state. The
state lives on the window, so it disappears with it (no stale files, survives
Quickshell reloads), and Quickshell already reads tags.

Tags (exactly one `agent-state:*` at a time):
| Tag | Meaning | Set by |
|---|---|---|
| `agent-kind:claude` / `:opencode` / `:pi` | which agent | launcher (on spawn) |
| `agent-state:working` | turn in progress | prompt submitted / tool running |
| `agent-state:waiting` | needs you (permission, question) | Claude `Notification`, OpenCode `permission.*`/`question`, pi prompt |
| `agent-state:done` | finished its turn | Claude `Stop`, OpenCode `session.idle`, pi `agent_settled` |
| `agent-state:error` | turn failed | OpenCode `session.error`, others where available |
| `urgent*` | unchanged: "beep until focused" | kept for compatibility, set together with waiting/done when unfocused |

Every state change also emits one event: `hl.dsp.event('agent-state')`, which
replaces `claude-urgent`/`pi-urgent` (keep listening to the old names until all
hooks are migrated).

A tiny script owns the tagging so the three agents don't each reimplement it:

```
agent-signal <state> [--window <address>|--title <title>|--pid <pid>]
```
- resolves the window (title for Claude/pi, pid ancestry for OpenCode),
- removes the previous `agent-state:*` tag, adds the new one,
- adds/removes `urgent*` when the window isn't focused and the state is
  `waiting`/`done`/`error`,
- emits `agent-state`.

Lives in `scripts/.local/bin/agent-signal` (stowed, on PATH).

Callers:
- **Claude**: `settings.json` hooks: `UserPromptSubmit` → working,
  `Notification` → waiting, `Stop` → done. The existing hook scripts become
  one-liners. (`PreToolUse` could also refresh "working" after a permission
  prompt was answered.)
- **pi**: `pi-notifier.ts` maps its events (turn start → working,
  `agent_settled` + idle → done, input request → waiting).
- **OpenCode**: a small local plugin (`opencode/.config/opencode/plugin/agent-signal.ts`)
  that listens to the same bus events the notifier uses (`session.status`
  busy → working, `session.idle` → done, `permission.asked` → waiting,
  `session.error` → error). Keep the notifier plugin for desktop
  notifications only, or drop it.

### 2. Launching
Move the three zsh functions into `scripts/.local/bin/agent-launch <kind> [dir] [-- args]`:
- generates the instance id, sets `--title` (Claude/pi) and env, adds the
  `agent-kind:*` tag after the window maps (poll `hyprctl clients -j` like the
  zsh functions already do with `sleep 0.3`, or rely on a window rule matched
  by title prefix: `Claude-*` → `tag +agent-kind:claude`, which needs no
  polling and is preferred),
- also records the project: kitty `--directory` is the cwd; add tag
  `agent-project:<basename>` if Hyprland accepts arbitrary tag text (verify
  allowed characters), else derive it from `/proc/<pid>/cwd` inside
  Quickshell.
- zsh functions become `claude() { agent-launch claude "$PWD" -- "$@" }`.

### 3. Quickshell service: `services/Agents.qml`
- `agents`: derived from `Hyprland.toplevels` filtered by `class === "agent"`
  (from `lastIpcObject`), each mapped to
  `{ toplevel, address, kind, state, project, title, icon, urgent, since }`.
  `kind` from the tag, falling back to `IconMap` title matching so untagged
  windows still work. `since` = time the state last changed (kept in a
  `Map` in the service; best-effort, resets on reload).
- `counts` per state, `needsAttention` (any waiting/done+urgent),
  `workingCount`.
- Refresh: `Hyprland.refreshToplevels()` on `agent-state`,
  `activespecialv2`, `openwindow`, `closewindow`, `windowtitlev2` (debounced
  with a 100ms `Timer`).
- Actions: `toggleWorkspace()` (current monitor-pinning logic, moved from the
  widget), `focus(agent)` (open special on its monitor if closed, then
  `hl.dsp.focus({ window = "address:..." })`), `close(agent)`,
  `launch(kind, dir)` → `agent-launch`.

### 4. Bar widget
Replaces `AgentWidget`'s single icon with a pill that grows with the agents:

```
( 🤖 │ 󱚝 ● 󱜙 ◌ 󰚩 ! )
```
- Robot (unchanged look/behaviour): click toggles the special workspace,
  filled while it's open, `BeepMotion` while anything needs attention.
- One 20px glyph per agent (`IconMap` agent icons), in creation order, max 5
  then `+N`:
  - working → `Theme.primary`, the scale pulse from `VocalinuxWidget`;
  - waiting → `BeepMotion` (primary ↔ error), the reason you look;
  - done (unfocused since) → `Theme.tertiary`, static, small dot under it;
  - idle/seen → `Theme.outline`;
  - error → `Theme.error`.
- Glyphs enter/leave with width + scale animation (`Anim.DefaultSpatial`), the
  pill width animates with them, like workspace pills.
- Click a glyph → `Agents.focus(agent)`. Middle click → close (with the window
  getting a normal close request).
- Right click anywhere → `PopupMenu` (shared component from the quick
  settings plan) listing agents: icon, project, state text ("waiting · 3m"),
  plus "New Claude / OpenCode / pi" entries that launch in the last used
  project directory (or `$HOME`).
- When no agent exists the widget collapses to the robot alone (today it is
  hidden until the special workspace exists; keep the robot visible as a
  launcher entry point instead, so you can start an agent from the bar).

### 5. Notifications
Stop the hard-coded "Claude Code"/"opencode" special-casing in
`services/Notifications.qml`. With the bar showing state, agent
notifications are redundant while you're at the desk: route them through the
rules file from [notifications-overhaul.md](notifications-overhaul.md)
(`{ "app": "opencode", "toast": "brief" }`, etc.), or have `agent-signal` stop
calling `notify-send` and keep the notifier plugins for when the bar is
hidden (zen mode). Decide in phase 4.

### 6. Launcher integration
The windows provider in [launcher-overhaul.md](launcher-overhaul.md) lists
agents with their state; `Agents.focus()` is reused there.

## Phases
1. **Cleanup**: remove `/tmp/hola`, unify `urgent` tag spelling, move the
   monitor-pinning toggle into `services/Agents.qml` (no visual change).
2. **`agent-signal` + `agent-launch`** scripts, Hyprland rules for
   `agent-kind`, migrate Claude and pi hooks, add the OpenCode plugin. The
   current widget must keep working throughout (still sees `urgent*`).
3. **Per-agent bar glyphs** + click to focus.
4. **Right-click menu** with states and "New agent" entries; notification
   routing decision.
5. ~~Launcher windows provider hook-up.~~ Dropped with the launcher trim.

## Testing
- `hyprctl dispatch "hl.dsp.window.tag({window = 'address:0x...', tag = '+agent-state:waiting'})"`
  and `hyprctl dispatch "hl.dsp.event('agent-state')"` to drive the UI by hand.
- One of each agent in parallel; focus each and check `urgent*` clears and
  the glyph goes to idle.
- Reload Quickshell mid-turn: state must come back from tags.

## Open questions
- Allowed characters in Hyprland tag names (for `agent-project:<name>`).
- Whether `windowtitlev2` fires for OpenCode's title changes reliably enough
  to show the session name in the menu.
- Should "done" also beep, or only "waiting"? Today both beep.
