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
| [wallpaper-picker.md](wallpaper-picker.md) | done, except thumbnail cache and live preview |
| [slideshow-picker.md](slideshow-picker.md) | done (wallpaper-picker layout: feed tabs, no search/query/monitor; thumbnails use the new `last_path`) |
| [known-bugs.md](known-bugs.md) | open: 4 unverified, re-check as each refactor lands |

## Shared conventions

### Structure
- **State** lives in `ShellState` (`menus.*` flags for every panel). Panels never
  own their open flag; they bind to it and write it back on close.
- **Data** lives in `services/` singletons. UI files never spawn processes or
  parse files directly.
- **Panels** are registered in `panels/Panels.qml`, which latches each panel's
  screen to the focused monitor when it opens (see `focusedScreen()`).
- **Entry points**: every panel gets a `GlobalShortcut` in `Shortcuts.qml`, a
  `panels` IPC name in `Ipc.qml` (`menuKey()`), and a keybind in
  `hypr/modules/interaction/binds.lua` when it deserves one.
- Comments explain *why*, in the same tone as the existing code.

### Look
- Bar items: `StyledRect` pills (`Qt.alpha(Theme.background, 0.24)`, full
  rounding), 32px round buttons, `MaterialIcon` with `fill` 0 → 1 for "on", 
  `Theme.primary` as the accent, `Theme.error` for off/destructive,
  `Theme.outline(_variant)` for disabled.
- Panels: edge-attached flared shapes (`Left/Right/BottomFlaredBackground`,
  add a `TopFlaredBackground` the same way when needed), `Theme.background` at
  0.48 alpha (Hyprland blurs the `quickshell` namespace), inner cards/rows at
  `Qt.alpha(Theme.primary, 0.12)`.
- Hover/press feedback always through `StateLayer`.
- Spacing, padding, radii, font sizes only from `Tokens.appearance.*`.

### Motion
- Panel open/close: slide along the attached edge with
  `Behavior on x|y { Anim { type: Anim.SlowSpatial } }`, overshoot compensated
  by a 2px offset, window size collapsed when closed and not animating
  (`isVisibleOrAnimating` pattern).
- Size changes: `Anim.DefaultSpatial`. Small colour/opacity changes:
  `Anim.StandardSmall` / `expressiveFastEffects`.
- Text/icon swaps: `SwapMotion`. Attention: `BeepMotion` (keep it; it's part of
  the identity). Busy: the scale pulse used in `VocalinuxWidget`.
- Selection highlights slide between items (like
  `WorkspaceSlidingBackground`) instead of snapping.

### Interaction
- `HyprlandFocusGrab` closes a panel on outside click; `Esc` closes; focus goes
  to the main input on open.
- Popup menus use `components/PopupMenu` (`PopupWindow` + manual
  `anchor.onAnchoring` + grace period on `onCleared`). Inside a panel that
  already holds a focus grab, set `ownGrab: false` and add the menu to the
  panel's grab (see `QuickSettingsPanel`). Grab `menu.windows`, not the menu
  alone, so submenu flyouts count as inside. Rows can carry `submenu: [rows]`,
  or set `menuHandle` to render a dbusmenu tree (tray items).

### Verification
- `qs log -t 50` must be free of new warnings after a hot reload.
- Exercise the feature through `qs ipc call ...` where possible; check visuals
  with `grim -g "<x>,<y> <w>x<h>"` on the focused monitor.
