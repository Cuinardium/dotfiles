# System tray (hidden)

Read [README.md](README.md) first for shared conventions.

**Status: done.** Mounted in quick settings (no right-click fallback). Notes
from the build:
- The expanded grid uses 3 columns, not 6: labels like "Microsoft Teams" don't
  fit in 4.
- `PopupMenu` takes `menuHandle` (dbusmenu) or `rows`; submenus are a
  recursive flyout loaded through `LazyLoader { source }`, flipping left at
  the screen edge. Its `QsMenuOpener` is only bound while open, so every open
  sends a fresh `aboutToShow`.
- Activating an item (left click) closes the panel, since it usually raises
  a window.
- The attention dot on the connectivity pill (phase 3) was built and then
  dropped: the tray leaves no trace in the bar.

## Goal
Give access to tray icons (Discord, Teams, Nextcloud-style apps...) **without**
adding anything permanent to the bar. It is used rarely, so it lives behind a
menu.

## Decision: where it lives
**Recommended: a "Background apps" section at the bottom of the quick-settings
panel** ([quick-settings.md](quick-settings.md)). No new bar element at all.

Alternative if quick settings is not built first: a tray popup opened by
**right-clicking the connectivity pill** (left click stays free for quick
settings later). Both use the same `TrayGrid` component, so switching later is
cheap.

Rejected: a chevron/overflow button in the bar (it is exactly the clutter we
want to avoid).

## UX
- Section header "Background apps" + count; collapsed by default to one row of
  up to 6 icons, expands (height animated with `Anim.DefaultSpatial`) to a grid.
- Icon tile: 36px round, `StateLayer`, icon from `SystemTrayItem.icon`
  (`IconImage`, mipmap). Items with `status === Status.NeedsAttention` get the
  `BeepMotion` pulse on a small dot.
- Left click → `activate()`; middle click → `secondaryActivate()`; wheel →
  `scroll(delta, horizontal)`; right click (or left click when `onlyMenu`) →
  the item's menu in the shared `PopupMenu` (generalised from `VocalinuxMenu`,
  using `QsMenuOpener` for the dbusmenu tree, including submenus as a nested
  flyout).
- Tooltip text (`tooltipTitle`/`title`) shown as the tile's subtitle in the
  expanded grid only.

## Filtering
- Skip items that already have a bar widget: Vocalinux (`id` starts with
  `vocalinux`, same test as `services/Vocalinux.qml`).
- Optional per-machine hide list in `machine.json` → `MachineConfig`
  (`trayHidden: ["nm-applet", ...]`).
- `Status.Passive` items are listed last and dimmed (`opacity 0.6`).

## Hidden attention signal (optional)
If an app sets `NeedsAttention`, the connectivity pill shows a 4px tertiary
dot in its corner. This is the only bar-visible trace of the tray. Make it a
`MachineConfig` flag so it can be turned off.

## Architecture
| File | Change |
|---|---|
| `services/Tray.qml` (new) | filtered/sorted `items`, `needsAttention` |
| `components/PopupMenu.qml` | shared with quick settings; add submenu support |
| `panels/quick_settings/TraySection.qml` + `components/TrayGrid.qml` | UI |
| `MachineConfig.qml`, `machine.json.sample` | `trayHidden`, `trayAttentionDot` |

## Phases
1. `services/Tray.qml` + `TrayGrid` + generic `PopupMenu` (with submenus).
2. Mount in quick settings (or the right-click popup fallback).
3. Attention dot.

## Risks
- Some Electron apps register late or re-register on restart: rely on the
  `SystemTray.items` model, never cache items.
- dbusmenu `aboutToShow` must be called before reading children; reuse what
  `QsMenuOpener` does for Vocalinux.
