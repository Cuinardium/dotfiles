# Agent launcher (project picker)

Read [README.md](README.md) first for shared conventions.

## Status
Done (two steps: project, then first message).

## Since then
The agent is picked in a visible selector (`KindPicker`, ctrl+←/→; the `c`/`p`/`o`
prefixes still work), rows show the git branch and which agents already run
there, and step 2 is a text box (`PromptBox`, shift+↵ for a new line) instead of
a one-row list.

## Problem

`agent-launch` already starts an agent window without a shell parent (the bar's
"New agent" entries and `qs ipc call agents launch` use it). But the only GUI
source for the working directory is `Agents.lastDir`: the newest running agent's
`agent-dir:` tag, else `$HOME`. With no agent running in the project you want —
or with the newest one in another project — the bar can only launch in `$HOME`.
So you open a terminal, `z` to the project, run `pi`, and the terminal window
is left behind in its own workspace, to be visited and closed afterwards.

The terminal was never part of the pipeline: it only supplied the cwd, the kind
and optionally a first message. `Agents.launch(kind, dir)` accepts any dir, so
what was missing was a front-end that can produce `dir` without `$PWD`.

## Design

A fourth fixed launcher mode, `agents`, entered with the `>` prefix or
`SUPER + CTRL + A` (`quickshell:toggle-agents-launcher`). The launcher plan
deliberately dropped the generic provider architecture; one more fixed mode
reuses `ResultList`, `SearchField`, `FuzzyMatch` and `KeyedSync` unchanged.

`services/launcher/AgentsLaunch.qml` owns the data and both steps (services do
the process spawning and parsing, UI files don't).

### Step 1 — project

- `zoxide query --list --score` via `Process` + `StdioCollector`, same pattern
  as `Clipboard.qml`. Parses `"<score> <path>"`, caps at 120, keeps `$HOME`, dirs
  with a running agent and dirs used for agents before even past the cap, and merges `Agents.agents[].dir` because a
  bar-launched agent never `cd`s into its project. `$HOME` is always added
  (zoxide usually never saw it).
- Empty query: the dir an agent was started in last, else `$HOME` (also when that
  dir no longer exists), first; then
  agent frecency, running agents, zoxide score. So `>` + `↵` is a working
  default in two keystrokes.
- Duplicate basenames (`front` in two repos) show the last two path segments.
- Ranking while typing: fuzzy score + log(zoxide score) + agent frecency +
  bonus for a dir with a running agent.
- `c` / `p` / `o` (or the full kind name) before the query overrides the last
  used kind; the kind is shown in every row's subtitle.
- Agent frecency and the last kind live in `~/.cache/launcher-agents.json`
  (same shape as the apps' frecency, 10-day half-life), because zoxide ranks where you `cd`, not
  where you open agents, and window tags vanish when the last agent closes.

### Step 2 — first message

The project row hands over to a second step (`keepOpen: true`, so
`Launcher.activate` doesn't close the panel): one row, the chosen dir, and the
field holds the first message (optional). A leading `>` is part of the message
here, not a mode prefix. `⌫` on the empty field goes back
(`AgentsLaunch.back()` → `Launcher.leaveMode()`), `⌫` again leaves the mode.
Entering the mode always starts at step 1, even if the panel was closed at
step 2.

Activation goes through `Agents.launch(kind, dir, prompt)` →
`agent-launch`, which focuses the new `class=agent` window. `claude` and `pi`
take the first prompt as a positional message, `opencode` as `--prompt`. No
terminal is created, so there is no leftover window to close and no workspace
to return to.

The bar's right-click menu keeps its fast "New \<kind\> in \<lastDir\>" entries
and gains "New agent in another project…", which opens this mode (deferred with
`Qt.callLater` so the popup releases its grab first).

## Files

| File | Change |
|---|---|
| `services/launcher/AgentsLaunch.qml` | new: steps, zoxide + agent dirs + frecency, rows |
| `services/launcher/Launcher.qml` | `>` prefix, fourth mode, `keepOpen`, step wiring |
| `services/Agents.qml` | `launch(kind, dir, prompt)` passes the first message |
| `panels/run/{ModeChip,SearchField,RunPanelContent}.qml` | chip, placeholder, per-step hint |
| `Shortcuts.qml`, `Ipc.qml` | global shortcut, IPC `launch`, `step` in `state` |
| `bar/widgets/agents/AgentsMenu.qml` | entry into the picker |
| `hyprland/.config/hypr/modules/interaction/binds.lua` | `SUPER + CTRL + A` |

## Gotchas found

- **Material Symbols silently drops unknown names.** `folder_open` and `shield`
  render as nothing in the shipped font. Check a new glyph
  visually before trusting it.
- **No `signal stepChanged()`**: `property string step` already generates it,
  and declaring it fails the whole config with "Duplicate signal name".
- `printErrors: false` on the frecency `FileView`: a missing cache file is the
  normal first-run state, not a log-worthy error.

## Verification

- `qs log -t 50` free of warnings after the QML hot reload.
- `qs ipc call launcher open agents` → `state` (`step: "dir"`, empty query
  leads with the last used dir); `activate 0` → `step: "prompt"`, the only
  row is `<dir>`; `query "…"` sets the message; `activate 0` launches and closes.
- Close at the prompt step, reopen in apps, `query ">"` → `step: "dir"`.
- `hyprctl clients -j`: one new window of class `agent`, and
  `/proc/<pid>/cmdline` shows `--directory <picked>` + `pi '<message>'`, no
  extra kitty window.
- `wtype -k BackSpace` with the panel open goes `prompt` → `dir` → `apps`.
- `hyprctl reload` picks up the bind; `SUPER + CTRL + A` opens the mode.
