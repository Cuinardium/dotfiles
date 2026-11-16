# Agent launcher (project picker)

Read [README.md](README.md) first for shared conventions.

## Status
Done (two steps: project, then first message + 0rwx mode).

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
  as `Clipboard.qml`. Parses `"<score> <path>"`, caps at 120, keeps dirs with a
  running agent even past the cap, and merges `Agents.agents[].dir` because a
  bar-launched agent never `cd`s into its project. `$HOME` is always added
  (zoxide usually never saw it).
- Empty query: the dir an agent was started in last, else `$HOME`, first; then
  agent frecency, running agents, zoxide score. So `>` + `↵` is a working
  default in two keystrokes.
- Duplicate basenames (`front` in two repos) show the last two path segments.
- Ranking while typing: fuzzy score + log(zoxide score) + agent frecency +
  bonus for a dir with a running agent.
- `c` / `p` / `o` (or the full kind name) before the query overrides the last
  used kind; the kind is shown in every row's subtitle.
- Agent frecency and the last kind live in `~/.cache/launcher-agents.json`
  (same shape as the apps' frecency), because zoxide ranks where you `cd`, not
  where you open agents, and window tags vanish when the last agent closes.

### Step 2 — first message and 0rwx mode

The project row hands over to a second step (`keepOpen: true`, so
`Launcher.activate` doesn't close the panel): row 0 is the chosen dir (launch
with no mode), rows 1–4 are `ZER0 / READ / WRITE / EXECUTE` with the contract's
one-line meaning. The field holds the first message; the rows don't follow the
query, so `Launcher.rowsFixed` stops `SearchField` from resetting the selection
on every keystroke (pick a mode, type, `↵`). `⌫` on the empty field goes back
(`AgentsLaunch.back()` → `Launcher.leaveMode()`), `⌫` again leaves the mode.

Nothing is remembered about the mode, on purpose: the 0rwx contract has every
session start in `MODE: UNSET`, only the user setting it, and the agent never
persisting it — a remembered `EXECUTE` would be the picker raising your
permission on a session you didn't set. The chosen row travels as the first
message (`modo WRITE: <message>`, or `modo READ` alone), which §1 of the
contract accepts; row 0 sends only the message, so the agent asks as usual.

Activation goes through `Agents.launch(kind, dir, prompt, mode)` →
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
| `services/launcher/Launcher.qml` | `>` prefix, fourth mode, `rowsFixed`, `keepOpen`, step wiring |
| `services/Agents.qml` | `launch(kind, dir, prompt, mode)` composes the first message |
| `panels/run/{ModeChip,SearchField,RunPanelContent}.qml` | chip, placeholder, per-step hint |
| `Shortcuts.qml`, `Ipc.qml` | global shortcut, IPC `launch … [mode]`, `step` in `state` |
| `bar/widgets/agents/AgentsMenu.qml` | entry into the picker |
| `hyprland/.config/hypr/modules/interaction/binds.lua` | `SUPER + CTRL + A` |

## Gotchas found

- **Material Symbols silently drops unknown names.** `folder_open` and `shield`
  render as nothing in the shipped font; the mode icons are `visibility_off`,
  `visibility`, `edit`, `terminal` (all verified on screen). Check a new glyph
  visually before trusting it.
- **No `signal stepChanged()`**: `property string step` already generates it,
  and declaring it fails the whole config with "Duplicate signal name".
- `printErrors: false` on the frecency `FileView`: a missing cache file is the
  normal first-run state, not a log-worthy error.

## Verification

- `qs log -t 50` free of warnings after the QML hot reload.
- `qs ipc call launcher open agents` → `state` (`step: "dir"`, empty query
  leads with the last used dir); `activate 0` → `step: "prompt"`, rows are
  `[<dir>, ZER0, READ, WRITE, EXECUTE]`; `query "…"` keeps `selected`;
  `activate 3` launches and closes.
- `hyprctl clients -j`: one new window of class `agent`, and
  `/proc/<pid>/cmdline` shows `--directory <picked>` + `pi 'modo WRITE: …'`, no
  extra kitty window.
- `wtype -k BackSpace` with the panel open goes `prompt` → `dir` → `apps`.
- `hyprctl reload` picks up the bind; `SUPER + CTRL + A` opens the mode.
