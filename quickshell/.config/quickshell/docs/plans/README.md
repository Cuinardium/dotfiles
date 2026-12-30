# Plans

Detailed plans for larger features, to be tackled one at a time. Each plan is
self-contained; this file holds the conventions they all follow so they don't
repeat them.

| Plan | Status |
|---|---|
| [quick-settings.md](quick-settings.md) | done (keyboard nav dropped) |
| [system-tray.md](system-tray.md) | done |
| [launcher-overhaul.md](launcher-overhaul.md) | done (trimmed: fuzzy, polish, calc, clipboard) |
| [notifications-overhaul.md](notifications-overhaul.md) | done |
| [agents-overhaul.md](agents-overhaul.md) | done (phase 5 dropped with the launcher's windows provider) |
| [agents-launcher.md](agents-launcher.md) | done: `>` two-step flow (project → first message), no terminal needed |
| [wallpaper-picker.md](wallpaper-picker.md) | done, except thumbnail cache and live preview |
| [slideshow-picker.md](slideshow-picker.md) | done (wallpaper-picker layout: feed tabs, no search/query/monitor; thumbnails use the new `last_path`) |
| [known-bugs.md](known-bugs.md) | all fixed |

## Shared conventions

### Structure
- **Panels** are named in `ShellState` (`panelNames`), at most one open at a
  time. Everything opens, closes and toggles them through `ShellState.open(name,
  arg)` / `close(name)` / `toggle(name)`; `arg` (a feed, a page...) reaches the
  panel through `ShellState.opened`. Nobody writes open state directly.
- **Data** lives in `services/` singletons. UI files never spawn processes or
  parse files directly.
- **Adding a panel**: its name in `ShellState.panelNames`, its instance in
  `panels/Panels.qml` (listed in `panels`, which latches the screen to the
  focused monitor on open), a `GlobalShortcut` in `Shortcuts.qml`, and a keybind
  in `hypr/modules/interaction/binds.lua` when it deserves one. IPC
  (`qs ipc call panels open <name>`) needs nothing.
- **Edge panels** are a `panels/PanelShell` (window, flared card, slide,
  collapse, focus grab, Esc, focus on open) given a name, an edge, a size and
  its `content`. Quick settings, a floating card, uses the registry only.
- Comments explain *why*, in the same tone as the existing code.

### Look
- Bar items: `StyledRect` pills (`Qt.alpha(Theme.background, 0.24)`, full
  rounding), 32px round buttons, `MaterialIcon` with `fill` 0 → 1 for "on", 
  `Theme.primary` as the accent, `Theme.error` for off/destructive,
  `Theme.outline(_variant)` for disabled.
- Panels: edge-attached flared shapes (`components/FlaredBackground`, drawn by
  `PanelShell`; a new edge is one more path there), `Theme.background` at
  0.48 alpha (Hyprland blurs the `quickshell` namespace), inner cards/rows at
  `Qt.alpha(Theme.primary, 0.12)`.
- Hover/press feedback always through `StateLayer`.
- Spacing, padding, radii, font sizes only from `Tokens.appearance.*`.

### Motion
- Panel open/close: `PanelShell` slides the card out of its edge
  (`Anim.SlowSpatial` on a 0 → 1 `shown`), with a flat strip past the edge to
  cover the overshoot, and collapses the window when closed and not animating.
- Size changes: `Anim.DefaultSpatial`. Small colour/opacity changes:
  `Anim.StandardSmall` / `expressiveFastEffects`.
- Text/icon swaps: `SwapMotion`. Attention: `BeepMotion` (keep it; it's part of
  the identity). Busy: the scale pulse used in `VocalinuxWidget`.
- Looping pulses in the bar: `PulseMotion` (20 fps, one shared clock), never an
  infinite `Animation`: that redraws the bar and Hyprland at 60 fps all day.
- Selection highlights slide between items instead of snapping:
  `components/SlidingPill`, used by `TabStrip` (scrolling tabs) and
  `ChipGroup` (choices; `filled` for a segmented control).

### Pickers
- Width: `PanelShell.pickerLength` (a share of the screen, never too narrow for
  the footer). Check a new footer on a 1080p and on a portrait screen.
- Show the thing, not its name: covers, thumbnails, app icons, a preview.
- Footer: options on the left, one solid `ActionButton` on the right.
- Keys as `KeyHints` keycaps, only the ones that do something right now.

### Interaction
- `HyprlandFocusGrab` closes a panel on outside click; `Esc` closes (a panel
  with layers sets `PanelShell.back` to peel one per press); focus goes to the
  main input on open (`PanelShell.opened`).
- Popup menus use `components/PopupMenu` (`PopupWindow` + manual
  `anchor.onAnchoring` + grace period on `onCleared`). Inside a panel that
  already holds a focus grab, set `ownGrab: false` and add the menu to the
  panel's grab (see `QuickSettingsPanel`). Grab `menu.windows`, not the menu
  alone, so submenu flyouts count as inside. Rows can carry `submenu: [rows]`,
  or set `menuHandle` to render a dbusmenu tree (tray items).

### Verification
- `qs log -t 50` must be free of new warnings after a hot reload.
- `bun test` (from the config root) for the pure `.js` libraries; `tests/load.js`
  loads a `.pragma library` file without a QML engine. Logic worth testing goes
  into such a library rather than staying inside a singleton.
- Try the feature and look at it in a throwaway desktop, not the real one:
  `tests/qa/qa` runs tests, takes screenshots and turns animations into contact
  sheets ([tests/qa/README.md](../../tests/qa/README.md)). New behaviour gets a
  test in `tests/qa/cases/`.
