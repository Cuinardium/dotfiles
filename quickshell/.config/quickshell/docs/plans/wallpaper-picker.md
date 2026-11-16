# Wallpaper picker overhaul

Read [README.md](README.md) first for shared conventions.

## Goal
One visual place to browse, preview and apply wallpapers (local folders and
online feeds), per monitor or orientation, with the matugen theme always
following. It replaces the pile of keybind scripts, which currently disagree
about what "the current wallpaper" is.

## Current state (summary of the mapping done for this plan)

**Ways to set a wallpaper today:**
| Tool | Bind | Orientation-aware | Runs `set-theme` | Persists |
|---|---|---|---|---|
| `hypr/scripts/randomize-wallpaper.sh <dir>` | `SUPER+SHIFT+W` (+ autostart) | no, same image everywhere | yes | `~/.cache/current-wallpaper`, regenerates `hyprpaper.conf` |
| `fetch-wallpaper.sh <wallhaven url>` | `SUPER+SHIFT+F` | yes | no (commented out, file deleted after apply) | nothing |
| `slideshow wallpaper walls\|local [--prompt]` | `SUPER+SHIFT+F/W` (duplicates!), `SUPER+CTRL+D` | yes, one image per orientation | no | `~/.cache/slideshow/wallpaper/{landscape,portrait}.*` |
| `save-wallpaper.sh`, `adapt-wallpaper.sh` | `SUPER+CTRL+ALT+S`, `…+A` | — | — | dead: read `/tmp` files nothing creates |
| `unadapt-wallpaper.sh` | `SUPER+SHIFT+CTRL+ALT+U` | — | — | **file doesn't exist** |

**"Current wallpaper" has four sources that drift apart:** the
`~/.cache/current-wallpaper` file, `hyprctl hyprpaper listactive` (the only
live truth; `listloaded` is broken on hyprpaper 0.8.4), the generated
`~/.config/hypr/hyprpaper.conf` (used on hyprpaper restart), and `image` in
the generated `colors.lua` (the image the palette came from).

**Theme:** `set-theme <image>` (matugen + `dank-gen`, seed choice in
`settheme/selection.py`, per-image pins in `set-theme/overrides.toml` keyed by
**basename**) renders every template, including Quickshell's
`style/colors.json`, which `Theme.qml` hot-reloads with a 600ms animation.
`set-theme inspect`/`review` can resolve palettes without applying.
`set-theme override set <name> <index>` pins a seed.

**Library:** `~/Pictures/wallpapers/{rotation,aesthetic,anime,futurista,landscapes,pixelart}`
(~80 images, mixed jpg/png/jpeg, some without extension). No thumbnail cache.

**Monitors here:** `DP-3` portrait (transform 3), `HDMI-A-1` 2560×1080
landscape. Any design must treat orientation as a first-class concept.

## Design

### 1. One apply path: `wallpaper` CLI (shell side)
Before any UI, consolidate into one script, `scripts/.local/bin/wallpaper`,
used by the picker, the binds and autostart:

```
wallpaper set <image> [--monitor M | --orientation landscape|portrait | --all] [--no-theme]
wallpaper random <dir> [--per-orientation]
wallpaper feed <feed>            # wraps `slideshow wallpaper <feed>`, then records + themes
wallpaper keep [--to <dir>]      # copy the current feed image(s) into the library
wallpaper restore                # re-apply state (autostart)
wallpaper state                  # print state JSON
```

- Filters to image extensions (fixes `randomize` picking non-images) and skips
  videos.
- Applies with `hyprctl hyprpaper wallpaper "<mon>,<path>,cover"`, starting
  hyprpaper if its IPC is down (logic from `randomize-wallpaper.sh`).
- **Single source of truth: `~/.config/hypr/hyprpaper.conf`** (gitignored).
  Every apply rewrites it atomically, then hot-swaps over IPC, so it always
  matches `listactive` and a cold `hyprpaper` start needs no help. No separate
  state file; `~/.cache/current-wallpaper` is gone (nothing else read it).
  `wallpaper state` parses the conf:
  ```json
  { "primary": "HDMI-A-1", "monitors": { "DP-3": "/…/a.png", "HDMI-A-1": "/…/b.jpg" } }
  ```
  The Quickshell service watches the conf file itself.
- Theme follows the image on the **primary** monitor, by rule
  (`$WALLPAPER_PRIMARY`, else `machine.json` `primaryScreen`, else focused), so
  there is no `themeSource` to store: an apply re-themes when the primary's
  image changes (`set` on the primary always does), never for other monitors.
  `--no-theme` skips it.
- Feed images are copied out of slideshow's pool into
  `$XDG_RUNTIME_DIR/wallpaper/feed/<id>.<ext>` before applying: slideshow only
  *leases* a pool file (tmpfs, trimmed on release), so anything that must
  outlive the lease — the hyprpaper.conf path, the picker grid, `keep` — needs
  its own copy. That copy is tmpfs too, so it does not survive a reboot; the
  library is what persists.

Binds after this step (replacing the duplicates and dead scripts):
| Bind | Action |
|---|---|
| `SUPER+SHIFT+W` | `wallpaper random ~/Pictures/wallpapers/rotation --per-orientation` |
| `SUPER+SHIFT+F` | `wallpaper feed walls` |
| `SUPER+CTRL+K` | `wallpaper keep` (and slideshow's `keep` stays for its window) |
| `SUPER+CTRL+W` (new) | open the picker |
Remove `save-`, `adapt-`, `unadapt-wallpaper.sh` binds and scripts. Autostart
runs `wallpaper restore || wallpaper random …`.

### 2. Quickshell service: `services/Wallpapers.qml`
- `state`: `FileView` on `~/.config/hypr/hyprpaper.conf` with `watchChanges`
  (any apply, from binds or the picker, updates the UI), parsed into
  `{monitor: path}`; the primary's entry is the theme source.
- `folders`: subdirectories of the library root (root configurable in
  `machine.json` → `wallpaperRoot`, default `~/Pictures/wallpapers`).
- `images(folder)`: `FolderListModel` (`Qt.labs.folderlistmodel`) with
  `nameFilters` for image extensions, sorted by name or mtime.
- `orientationOf(path)`: from image size (`Image` `sourceSize` of the thumbnail
  load, or a cached `{w,h}` in the thumbnail index) for the
  portrait/landscape filter.
- `apply(path, target)`, `random(folder)`, `feed(name)`, `keep()`: `Process`
  calls to the CLI; `busy` flag while running (drives a spinner).
- `palette(path)`: `set-theme inspect <path> --json`-style call (add a JSON
  output to `inspect` if missing) cached per path, giving the seed candidates
  and the chosen index, for preview chips and the override picker.
- `pin(path, index)`: `set-theme override set <basename> <index>` then
  re-apply if it's the theme source.

### 3. Thumbnails
- `~/.cache/wallpaper/thumbs/<sha1(path+mtime)>.jpg`, 480px wide, generated by
  `magick "<src>[0]" -auto-orient -thumbnail 480x -quality 82`.
- Generated lazily: a single `Process` worker in the service drains a queue of
  visible-but-missing thumbs (max 2 in parallel) so opening a big folder never
  forks 80 processes at once. The delegate shows a shimmer placeholder
  (opacity pulse with `Anim.StandardLarge`) until the file exists.
- Index file `thumbs/index.json` with `{path: {thumb, w, h, mtime}}` so
  orientation is known without decoding the original.
- Remove the stale `~/.cache/wallpaper_dims.tsv` once this exists.

### 4. Picker panel
`panels/wallpaper/WallpaperPanel.qml`, attached to the **bottom** edge like
the launcher (`BottomFlaredBackground`), but wider (70% of the screen) and
~45% tall. Opens on the focused monitor (`Panels.qml` latching) and targets
that monitor by default.

```
╭──────────────────────────────────────────────────────────────╮
│ [rotation] [aesthetic] [anime] [landscapes] … [ 🌐 walls ]   │ ← folder/feed tabs, sliding underline
│ ┌────┐┌────┐┌────┐┌────┐┌────┐┌────┐┌────┐                   │
│ │    ││ ✓  ││    ││    ││    ││    ││    │  ← thumb grid,     │
│ └────┘└────┘└────┘└────┘└────┘└────┘└────┘    current marked  │
│ ┌────┐┌────┐ …                                                │
├──────────────────────────────────────────────────────────────┤
│ 🔍 search…   Target: (This monitor | Landscape | Portrait | All) │
│ Palette: ● ● ● ● (seed 2 of 4 ▸)      [Random] [Apply ↵]      │
╰──────────────────────────────────────────────────────────────╯
```

- **Tabs**: one per library folder + one per slideshow feed (from
  `~/.config/slideshow/feeds.toml`; read the names with a tiny TOML parse or a
  `slideshow feeds --json` if it exists). Selection indicator slides like
  `WorkspaceSlidingBackground`.
- **Grid**: `GridView` of rounded thumbs (`Tokens.rounding.small`), cell
  aspect follows the target orientation (portrait cells when targeting a
  portrait monitor) and images of the other orientation are dimmed (still
  selectable). Selected cell: 2px `Theme.primary` border + scale 1.04
  (`Anim.FastSpatial`). Current wallpaper(s) carry a small check badge, with
  the monitor name when it differs per monitor.
- **Live preview (optional, phase 4)**: while an item is selected for > 400ms
  apply it with `--no-theme` to the target monitor; `Esc` restores the
  previous state. Theme only changes on Enter.
- **Palette strip**: the seed candidates for the selected image as colour
  dots, the chosen one ringed. Clicking another dot previews that seed's
  primary in the strip; `Shift+Enter` applies with that seed pinned
  (`pin()`), which replaces the manual `wallpaper-theme-review` skill flow for
  quick fixes.
- **Feed tab**: shows the next N items from the feed pool (thumbs from
  slideshow's pool directory) plus a "Fetch more" tile; applying a feed image
  offers "Keep" (save into `rotation`) as a button and `Ctrl+S`.
- **Random** applies a random image from the current tab respecting the
  target's orientation.
- Applying shows a small busy spinner on the Apply button; the panel stays
  open so you can watch the theme animate, and closes on a second `Enter` or
  `Esc`.

Keys: arrows / hjkl move, `Tab` next tab, `/` focuses search, `Enter` apply,
`Shift+Enter` apply with selected seed, `r` random, `t` cycle target,
`Ctrl+S` keep feed image, `Esc` revert preview → close.

Entry points: `ShellState.menus.wallpaper`, `GlobalShortcut`
`toggle-wallpaper`, IPC `panels toggle wallpaper`, bind `SUPER+CTRL+W`, and
the launcher (a "Wallpapers" result, see
[launcher-overhaul.md](launcher-overhaul.md)).

## Phases
1. **`wallpaper` CLI** and bind cleanup. *Done*: binds and autostart go
   through it, old `*-wallpaper.sh` scripts removed.
2. **Service** (`Wallpapers.qml`, IPC `wallpaper state|apply|random`). *Done*,
   **without the thumbnail cache**: cells load the originals with
   `asynchronous` + a fixed `sourceSize.height` so the pixmap cache is shared
   across cell shapes. Cold first open takes ~2s to fill the visible cells (Qt
   decodes on a single reader thread); later opens are instant.
3. **Panel**: tabs, grid, target selector, apply, random. *Done*.
4. **Palette strip + seed pinning**. *Done* (`set-theme inspect --json`), no
   live preview: nothing changes until Apply. Clicking a chip (or `[`/`]`)
   pins the seed when applying; picking the automatic one drops the pin.
5. **Feed tabs + keep**. *Done*. Feed tabs read the slideshow daemon's socket
   API directly (`POST /v1/take`, `mode`-less one-shot, lease released after the
   copy) — the picker never reads the pool and nothing is applied on fetch. So
   it didn't need the `slideshow pool --json` the risks section hoped for, and
   slideshow itself is untouched:
   - `wallpaper fetch <feed> [--ratio r]... [--count N]` takes images into
     `~/.cache/wallpaper/feed/<feed>/` (newest kept, 40 per feed, never
     one on screen) and prints the paths. `wallpaper library` reports that
     directory as `feedDir`, so the picker never hardcodes it.
   - `wallpaper feed <feed> [TARGET]` takes one per orientation the target
     needs, then applies through the normal path.
   - `wallpaper keep [image]` copies a feed image (default: the ones on
     screen) into `rotation/` as `feed-<feed>-<id>.<ext>`.
   - `wallpaper library` now also lists feeds and their cached images, so the
     picker's feed tabs are just another listing.
   - In the picker: reaching the end of a feed's grid fetches more (so does
     `f`, or the pill under the grid), `r` pulls a fresh image straight from
     the feed and applies it, `s` (or the keep button) saves the selected one.

## Feed UX (settled)

Feed lists read **oldest → newest**, so a feed tab opens on its newest image
at the bottom and fetched images are appended after it — nothing the reader is
looking at moves.

Fetching is explicit (`f`, the pill under the grid) or triggered by reaching
the end: moving into the last row, scrolling to the bottom, or switching to an
empty feed. Opening the panel never fetches. An automatic fetch waits 20s after
one that came back empty, so a dry feed isn't hammered; an explicit one always
goes. That policy, and how much a fetch asks for (about two rows' worth for the
target's orientation), live in `services/Wallpapers.qml` (`fetchMore`). Prefetch
on open was tried and dropped. The grid model is a `ListModel`
updated by diff, so appended images don't recreate cells or move the view; feed
caches are pruned only on panel open (`library --prune-feeds`), never mid-browse.
`r` still pulls a fresh image from the feed and applies it.

A model swap temporarily clears `currentItem`, so both the tab pill and the
grid ring remember their last position instead of falling back to 0 (which
looked like the selection jumping to the first tab). Entries:
`qs ipc call wallpaper openFeed <feed>` opens the picker on a feed's tab.

## Keys (final)## Keys (final)
Arrows/hjkl move, Tab/Shift+Tab switch folder/feed, `[`/`]` pick the seed,
Enter applies (fetches on the tile), `r` random (fresh from a feed), `f` fetch,
`s` keep, `t` cycle target, Esc closes.

## Risks / open questions
- Overrides are keyed by basename: two folders with the same filename collide.
  Either warn in the UI or move `overrides.toml` keys to paths relative to the
  library root (needs a `set-theme` change).
- `slideshow`'s socket API had to be spoken directly (`curl --unix-socket` +
  `jq`). If its response shape changes, `wallpaper fetch/feed` break; the
  spec is `~/Repos/slideshow/docs/SPEC.md` §7.2. Feeds are listed from
  `/v1/feeds`, so hiding a feed is just editing `feeds.toml`.
- hyprlock is not themed and uses a blurred screenshot; out of scope, but the
  state file makes a `hyprlock` matugen template easy later.
- Animated wallpapers (`landscape.gif` in slideshow's cache): hyprpaper shows
  the first frame only. Thumbnail with `[0]`, and skip videos.
