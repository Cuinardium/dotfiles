# Launcher overhaul

Read [README.md](README.md) first for shared conventions.

## Status
Done (all four phases). What changed from the design below, and why:
- **No slide on added rows**: the add transition's `y` from
  `ViewTransition.destination.y + 8` left rows stacked at the top whenever
  many were inserted at once (typing back to an empty query, switching mode).
  Added rows only fade in now.
- **No remove transition**: rows fading out in place had the surviving rows
  sliding over them. Removed rows go at once; the rest slide (`displaced`).
- **Transitions off** while the panel is hidden or sliding in (they got stuck
  in a window that isn't rendering yet) and for wholesale model swaps (open,
  mode switch). `Launcher.resetting` stays up 100ms, because the view lays
  out on its next polish, after the model calls return.
- **Window size**: the window is sized for 8 rows and the card grows inside it
  (`mask: Region { item: card }` lets clicks above it through), so resizing
  never reconfigures the layer surface. Slide (`shown` 0→1) and height are
  animated separately.
- **Shortcut** is `toggle-clipboard` (not `open-clipboard`): one key opens,
  switches mode if the launcher is open in another, and closes if it's already
  showing the clipboard. `SUPER+Space` toggles apps the same way.
- **IPC** `launcher open|toggle <mode>`, `query <text>` (fills the field as
  if typed, so `"=2+2"` switches to calc), `activate <index>` (-1 for the
  selection), `state` (JSON). Driving it by IPC instead of `wtype` avoids
  stealing the keyboard while testing.
- **Extra keys**: PageUp/PageDown move a page.
- **The history is cliphist's, not clipse's** (change made after this plan
  landed, so the clipse references below are historical): clipse is gone and
  `cliphist` (Arch/Fedora, `~/.config/cliphist/config` in the `cliphist/`
  package) owns the storage, the dedupe, the item limit and the image bytes.
  It is fed from `autostart.lua` by **two** watchers,
  `wl-paste --type text|image --watch cliphist store`, because a single watcher
  without `--type` infers text and images never land (wl-clipboard 2.3.0 does
  not export `CLIPBOARD_TYPE`, which is what cliphist would need to do it in
  one). `Clipboard.qml` only shells out: `cliphist list` on mode entry, and
  `cliphist decode <id>` for the image row previews (`$XDG_RUNTIME_DIR/quickshell-clip/<id>.<fmt>`)
  and for putting the exact bytes back with `wl-copy`. Note the packaged
  version is 0.7.0, so `list` prints only `id<TAB>preview` — no `-fields`,
  timestamps or mime column (those are unreleased), hence images are spotted
  by the `[[ binary data … ]]` preview and the format parsed out of it.
- **Calc copy / clipboard copy** go through `wl-copy`; the watcher picks the
  copy up like any other and the file change refreshes the list.
- Hover selection uses a `HoverHandler` on the list, comparing scene
  positions, so rows sliding under a resting cursor don't move the selection.

## Scope
Trimmed from the original plan to four features: **fuzzy matching + ranking**,
**UI polish**, **calculator** and **clipboard history**. Dropped: app actions
(Tab alternates), open windows, run mode (`>`). Without those, the generic
provider architecture isn't worth it: the launcher has three fixed modes
instead. Dropping the windows provider also drops phase 5 of
[agents-overhaul.md](agents-overhaul.md).

## Goal
Make the run panel (`SUPER+Space`) find apps by fuzzy match with good ranking,
feel smoother, do quick arithmetic, and replace the clipse TUI on `SUPER+V`,
while keeping the current bottom-attached look.

## What exists today
- `services/Applications.qml`: substring match on `name`/`genericName`,
  frecency in `~/.cache/launcher-frecency.json` (never pruned), dedupe by id.
- `panels/run/RunPanelContent.qml`: `ListView` of 56px rows, search field at
  the bottom, arrows/Tab to move, Enter to launch.
- Mouse hover does not move the selection; the selection snaps.
- `SUPER+V` opens `clipse` (TUI) in kitty; `clipse -listen` keeps
  `~/.config/clipse/clipboard_history.json` up to date.

## Design

### Modes
| Mode | Entry | Source | Enter |
|---|---|---|---|
| apps | default | `DesktopEntries.applications` (skip `noDisplay`) | `entry.execute()`, record frecency |
| calc | prefix `=`, or (in apps mode) a query that parses as arithmetic, shown as a top row above the apps | in-JS evaluator (tokenizer + shunting-yard, no `eval`) | copy result with `wl-copy` |
| clipboard | prefix `;`, or `SUPER+V` / IPC opening the launcher straight in it | `clipboard_history.json` via `FileView` + `watchChanges` | text: `wl-copy -- <value>`; image: `wl-copy --type image/png < filePath` |

The mode is shown as a chip inside the search pill (left of the text,
`SwapMotion` when it changes). Backspace on an empty query leaves the mode
(back to apps).

Every row has the same shape so one delegate renders all modes:

```js
{
  key: "firefox.desktop",            // stable id: frecency + model diffing
  icon: "image://icon/firefox" | "material:calculate" | "file:///…png",
  title: "Firefox",                  // may carry highlight markup
  subtitle: "Web Browser",
  activate: () => {...}
}
```

### Matching and ranking (apps, clipboard filter)
- Fuzzy subsequence matcher (fzf-style): bonuses for prefix match, word-start
  match, consecutive chars, camelCase boundaries; penalties for gaps. Returns
  matched indices so titles highlight them (`Text.StyledText`, `Theme.primary`,
  text escaped before adding markup).
- Apps match on name, genericName, keywords, categories and the command's
  basename; a name hit outweighs the others.
- Score = match score + frecency (existing exponential decay).
- Empty query: frecency top 8, then alphabetical.
- Frecency pruning on load: drop entries not launched in 90 days or whose
  desktop entry no longer exists; cap at 200. File format unchanged.
- Matching runs over a precomputed, lowercased index rebuilt only when
  `DesktopEntries.applications` changes.

### Calculator
- `+ - * / % ^`, parentheses, unary minus, decimals, `pi`, `e`, and a few
  functions (`sqrt`, `sin`, `cos`, `tan`, `log`, `ln`, `abs`, `round`).
- Apps mode only offers the calc row when the query contains an operator and
  parses fully, so typing `firefox` never shows it.
- The result row updates live; invalid input in `=` mode shows the error in
  the subtitle instead of a result.

### Clipboard
- Newest first by `recorded`; `pinned` is ignored.
- Text rows: first line as title (trimmed, whitespace collapsed), "N lines"
  / char count as subtitle.
- Image rows: "Image" title, thumbnail from `filePath` (`sourceSize`-capped,
  `asynchronous`) in the icon slot; an `image` icon if the file is missing.
- Filtering uses the same fuzzy matcher on the text value; images only match
  "image".
- clipse's listener re-records what we copy, so the copied item moves to the
  top on the next open; nothing to write back.

### UI
- Same `BottomFlaredBackground` panel, same 40% width; height animates to fit
  `min(results, 8)` rows (`Anim.DefaultSpatial`) instead of a fixed 50%.
- Rows keep their current look. Selection becomes a sliding highlight
  (like `WorkspaceSlidingBackground`, `Anim.FastSpatial` on `y`) instead of
  per-row colour snapping.
- Hovering a row moves the selection only when the mouse actually moved (so a
  resting cursor doesn't fight keyboard navigation).
- Footer hint line in `on_surface_variant` with the keys for the current mode
  (`↵ open`, `↵ copy`).
- List transitions: `add` fades in (`Anim.StandardSmall`), `displaced` with
  `Anim.Standard`.

### Keys
| Key | Action |
|---|---|
| ↑ ↓ / Tab Shift+Tab / Ctrl+K Ctrl+J / Ctrl+P Ctrl+N | move |
| Enter | activate (launch / copy) |
| PageUp / PageDown | move a page |
| Ctrl+Backspace | clear query |
| Backspace on empty query | leave mode |
| Esc | close |

## Architecture
| File | Change |
|---|---|
| `services/launcher/Launcher.qml` (new singleton) | query, mode, results, `activate(index)`, `open(mode)` |
| `services/launcher/FuzzyMatch.js` | matcher + highlight |
| `services/launcher/Calc.js` | expression evaluator |
| `services/launcher/Apps.qml` | replaces `services/Applications.qml` (frecency format compatible) |
| `services/launcher/Clipboard.qml` | clipse history reader |
| `panels/run/RunPanelContent.qml` | split into `SearchField.qml`, `ResultList.qml`, `ResultRow.qml`, `ModeChip.qml` |
| `Shortcuts.qml` | `toggle-clipboard` global shortcut; `toggle-run-menu` goes through `Launcher.toggle("apps")` |
| `Ipc.qml` | `launcher open\|toggle\|query\|activate\|state` |
| `hypr/modules/interaction/binds.lua` | `SUPER+V` → `quickshell:toggle-clipboard` |

## Phases
1. **Matcher + ranking + frecency pruning** in the existing app-only flow
   (immediate quality win, no UI change besides highlight). *Done*:
   `services/launcher/FuzzyMatch.js` (DP over the alignment, so the best
   one wins, not the first greedy one), wired into `services/Applications.qml`
   for now; it moves to `services/launcher/` in phase 3. Field weights:
   name 1.0, genericName 0.6, keywords/command 0.5, categories 0.3. Frecency
   is added as `8 * log1p(frecency)` so heavy use nudges rather than overrides
   the match. Name letters are highlighted only when the name is the field
   that matched. Pruning waits until `DesktopEntries` has been quiet for 10s
   (it fills in over several rescans) and runs once per session. Moved to
   `services/launcher/Apps.qml` in phase 3.
2. **UI polish**: sliding highlight, hover selection, dynamic height,
   transitions, footer hints. *Done* (see Status for the transitions).
3. **Modes + calculator**: `Launcher` singleton, mode chip, `=` and inline
   calc row. *Done*.
4. **Clipboard** mode (text + images), IPC, `SUPER+V` bind change. *Done*.

Each phase ships independently; after each one `SUPER+Space` must behave at
least as well as before.

## Risks / open questions
- `DesktopEntry.execute()` and `runInTerminal`: verify what Quickshell does
  for terminal apps before writing a kitty fallback.
- clipse's JSON shape (`clipboardHistory[].{value, recorded, filePath,
  pinned}`) isn't a documented API; if it changes, the clipboard mode breaks
  quietly. Log a warning when the expected keys are missing.
- Copying large text via argv: `wl-copy -- <value>` is fine for typical
  sizes; switch to stdin (`sh -c` with a here-string) if very long entries
  fail.
