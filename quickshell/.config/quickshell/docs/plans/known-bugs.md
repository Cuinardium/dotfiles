# Known bugs

Read [README.md](README.md) first for shared conventions.

Found while reading the code for the architecture review (2026-11-16). None has
been reproduced yet. Each one sits on, or next to, a seam that the planned
refactors touch:

- **R1** — make "panel" a module (registry and panel shell)
- **R2** — move wallpaper browsing behind the `Wallpapers` seam
- **R3** — one shared tab strip and sliding pill

**When each R lands:** for every bug below that the R affects, try the repro,
then mark the bug `fixed by Rn`, `still present`, or `obsolete`. Delete this
file once every bug is closed.

| # | Bug | Touched by | Status |
|---|---|---|---|
| 1 | Wallpaper picker may select the previous monitor's wallpaper on open | R1, R2 | fixed by R1 (by construction; two-monitor repro not run) |
| 2 | A queued `keep` is dropped when an apply follows it | R2 | unverified |
| 3 | Optimistic slideshow pause/stop never reverts on failure | — | unverified |
| 4 | hwmon detection overrides an explicit `thermalPath` | — | unverified |

## 1. Wallpaper picker selects the wrong monitor's wallpaper

**Where:** `panels/Panels.qml:50-53` and `panels/wallpaper/WallpaperPanelContent.qml:311-332`, plus `:279`.

Two handlers react to the same `ShellState.menus.wallpaper` change (before R1):

- `Panels.qml` latches `wallpaperPanel.screen = focusedScreen()`.
- `WallpaperPanelContent.onOpenChanged` → `selectOnOpen` → `selectCurrent()`,
  which reads `root.screenName` (bound to `panel.screen.name`) imperatively.

QML gives no guarantee about the order of the two handlers. If the content's
handler runs first, it reads the screen from the last open. The picker then
lands on the image that is showing on the *other* monitor.

**Repro:** two monitors with different wallpapers. Open the picker on A and
close it. Focus B and open it. The highlighted cell should be B's wallpaper.

**Fix (R1):** `ShellState.open` emits `aboutToOpen` before the panel sees
itself open; `Panels.qml` latches the screen there, and the content only hears
about the open through `PanelShell.opened`, after both. The two-monitor repro
above is still worth running once.

## 2. A queued `keep` is dropped silently

**Where:** `services/Wallpapers.qml:294-296`, `:309-318`, `:364-366`.

`_run` keeps a single slot, `_pending`, "only the latest one matters". That
rule is right for `set`, `random` and `feed`, because a newer apply supersedes
an older one. It is wrong for `keep`, which copies a file into the library and
has nothing to supersede it.

**Repro:** apply an image, then press keep (`K`) and apply another image while
the first `wallpaper set` is still running. The kept file never appears in the
rotation folder.

**Fix direction:** `keep` gets its own queue, or a non-coalescing slot ahead of
the apply slot. R2 rewrites this part of the module, so fix it there.

## 3. Optimistic slideshow pause/stop never reverts

**Where:** `services/Slideshow.qml:97-104` (optimistic update) and the
`listProc.onExited` text dedupe (`root._listText`).

`control()` flips `paused`, or removes the session, before the command runs,
and promises "the refresh after the command confirms (or reverts) them". The
refresh only reassigns `sessions` when the JSON text differs from the last one
it saw. A failed command leaves the daemon's state unchanged, so the text is
byte-identical and the optimistic state stays forever. On a failed stop, the
card for a still-running slideshow disappears.

**Repro:** stop a session whose daemon call fails (for example, kill the
session's mpv between the list and the stop, or point at a stale id). The card
stays gone until some other change alters the listing.

**Fix direction:** clear `_listText` whenever an optimistic change is applied,
so the next listing always reassigns. `controlProc` stderr is also only logged;
surface it in `error`.

## 4. Detected thermal path overrides `machine.json`

**Where:** `services/Resources.qml:16`, `:107-118`.

`thermalPath` starts bound to `MachineConfig.thermalPath`. The hwmon detection
process then assigns it unconditionally. The comment says "falls back to
thermalPath default", but in practice the configured value is the fallback.
The assignment also breaks the binding, so later edits to `machine.json` are
ignored until the shell restarts.

**Repro:** set `thermalPath` in `machine.json` to a sensor other than
coretemp/k10temp on a machine that has either. The bar shows the detected
sensor.

**Fix direction:** detect only when `MachineConfig.thermalPath` is empty, and
put the detected path in a separate property.
