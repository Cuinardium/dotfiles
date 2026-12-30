# Driving the shell over IPC

`qs ipc call <target> <function> [args]`; `qs ipc show` lists every signature.
What a person can do to the shell, and the call for it, is in
[interactions.md](interactions.md).

There are two ways in:

- **`ui`** operates what is on screen. It sends real pointer and key events to
  the window, so the shell's own handlers run: use it to test the interface.
- **The other targets** act on the services with nothing open: use them in
  scripts, and to check what a `ui` call did.

`qs ipc call` exits 0 whatever happens. Functions that can fail answer with
JSON that has `ok`, and `error` when it is false. Those that existed before
that (`panels`, `bar`, `slideshow start`...) answer nothing: read the state.

## `ui`

| Function | |
|----------|--|
| `windows` | every window: `visible`, `settled` (done sliding in), `guarded`, `screen` |
| `tree <window>` | what can be operated in it, and `info`: what it is showing (page, mode, selection) |
| `click <window> <element> <button>` | `left`, `right`, `middle` |
| `hover <window> <element>`, `unhover <window>` | stays until `unhover` or the next click, wheel or drag |
| `wheel <window> <element> <notches> <horizontal>` | positive is up |
| `drag <window> <element> <dx> <dy>` | pixels |
| `slide <window> <element> <value>` | a slider, 0 to 1 |
| `key <window> <combo>` | `Down`, `ctrl+shift+Tab`, `a` |
| `type <window> <text>` | into the focused field |

**window** is a name from `windows` (`bar:DP-3`, `run`, `quick`, `toasts`,
`menu:agents`...), or `""` for the open menu, else the open panel.

**element** is an `id` or a `label` from `tree`. A label can be shortened as
long as only one element matches; if more do, the reply lists them and nothing
is pressed. Ids count within the window, so they shift when its content does:
prefer labels. Elements scrolled out of view are scrolled to; lists only have
the rows near the visible ones, so `wheel` the list first for the rest.

```sh
qs ipc call panels open run
qs ipc call ui type "" "2+2"
qs ipc call launcher state          # {"results": ["4", ...], ...}
qs ipc call ui key "" Return
```

Limits:

- Panels slide in: wait for `settled` before clicking.
- Keys need the window to have the keyboard. Toasts only get it while a reply
  is open.
- The events skip the compositor: Hyprland binds, focus and clicks *outside* a
  window can't be tried this way. To close a menu, click its button again.
- **The password dialog takes no input.** `tree polkit` lists it, `polkit
  cancel` closes it, and nothing here can answer it. Password fields show no
  content, and `type` is no place for a secret: arguments are visible in `ps`.

### Buttons without words

`tree` labels an element with its text. One that only has an icon needs a name:
`uiName` on its `StateLayer`, `StyledSlider` or `StyledSwitch`. A new window
needs a `UiWindow { name: "..." }` inside to show up at all.

## Without anything open

| Target | Reads | Does |
|--------|-------|------|
| `bar` | `isVisible` | `toggle`, `show`, `hide` |
| `panels` | `state` | `toggle`, `open`, `close <name>`, `closeAll` |
| `launcher` | `state` | `open`, `toggle <mode>`; while open: `query`, `activate <index>`, `pickKind`, `back` |
| `quickSettings` | `ui tree quick` | `open <page>` |
| `notifications` | `list`, `count` | `activate`, `invoke <id> <action>`, `reply <id> <text>`, `dismiss <id>`, `clear`, `clearToasts` |
| `wallpaper` | `state`, `library` | `apply`, `applyTo <path> <target> <seed>`, `random`, `fromFeed`, `fetch`, `keep`, `openFeed` |
| `slideshow` | `state` | `open`, `select`, `start`, `control <id> <action>`, `toggleCover`, `refresh` |
| `agents` | `list`, `state` | `focus`, `close <address>`, `focusNext`, `menu`, `toggle`, `launch` |
| `audio` | `state` | `setVolume`, `mute`, `muteInput`, `setOutput`, `setInput`, `setProgramVolume`, `muteProgram` |
| `media` | `list` | `toggle`, `seek <player> <seconds>` |
| `wifi` | `state` | `power`, `connect`, `disconnect`, `forget` |
| `bluetooth` | `state` | `power`, `scan <seconds>`, `connect`, `disconnect`, `forget` |
| `tray` | `list` | `activate`, `secondaryActivate`, `scroll` |
| `workspaces` | `list` | `focus` |
| `session` | `state` | `run <action>`, `dryRun <seconds>` |
| `dictation` | `state` | `control`, `menu` |
| `resources` | `state` | |
| `privacy` | `status` | |
| `polkit` | `state` | `cancel` |

`wifi connect` only joins saved and open networks; a new password is typed in
the panel.

## Testing safely

`session dryRun 60` makes the power menu only note what it was asked for, in
`session state`, for 60 seconds (600 at most). Nothing else has a dry run:
`forget`, `agents close`, `notifications clear` and `wallpaper apply` are real.

`tests/ipc.test.js` covers the key and reply parsing (`bun test`).
