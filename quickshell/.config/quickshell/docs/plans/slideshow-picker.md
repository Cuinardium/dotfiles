# Slideshow picker

Read [README.md](README.md) first for shared conventions.

## Since then
The feed tabs became cards with a cover (`FeedCard`), the last image seen from
the feed. `services/SlideshowCovers` keeps one thumbnail per feed in
`~/.cache/slideshow-covers`, only for feeds declared in `feeds.toml`: any other
feed the daemon serves is private and nothing of it is written. `v` hides a
feed's cover and deletes it.

## Goal
Replace `slideshow pick` (a wofi dmenu) with a Quickshell panel that looks like
the rest of the shell. Two jobs, in this order of importance:
1. **Open a new slideshow**: pick a feed, optionally tweak how it opens (mode,
   interval, monitor, search query), press ↵.
2. **Manage the open ones**: see what each window is showing and drive it
   (back / pause / next / keep / close) without hunting for its window. The slideshow windows themselves are
decoration: the picker is the place to drive them from.

## Current state

**slideshow** (`~/Repos/slideshow`, Go, binary at `~/.local/bin/slideshow`):
- A daemon (`slideshow serve`, systemd socket-activated) owns feeds, pools and
  leases. Clients talk HTTP over the UDS `$XDG_RUNTIME_DIR/slideshow/control.sock`.
- `slideshow start <feed> [--mode floating|pseudo|tiled] [--q text]
  [--interval N] [--monitor M] [--box WxH]` runs one window (mpv, native
  Wayland, app-id `slideshow`) and blocks until it closes. It reports progress
  and errors with `notify-send` ("cargando slice…", "el feed está tardando…"),
  which already land in our Notifications service.
- Control: `slideshow next|back|pause|keep <id|feed>`, `slideshow stop
  <id|feed> | --all`. `keep` copies the current image to `~/Pictures/slideshow/`.
- Listing: `slideshow list` and `slideshow config` print **human text only**.
  The API has the data as JSON:
  - `GET /v1/feeds` → `[{name, sources:[…], defaults:{interval_s, slot, mode, bg, round, …}}]`
  - `GET /v1/sessions` → `[{id, pid, feed, query, interval_s, paused, last_item, delivered, created_at, …}]`
    (`last_item` is the path of the image on screen: free thumbnail).
- `slideshow pick` builds a wofi list: `▶ <feed>` per feed plus
  stop/next/keep rows per session (`pick.go`).

**Binds** (`hypr/modules/interaction/binds.lua`, SLIDESHOW block):
`SUPER+CTRL+S` → `slideshow pick`, `SUPER+CTRL+N` next, `SUPER+CTRL+K` keep,
`SUPER+CTRL+SHIFT+S` stop --all.

**Shell:** the run panel (`panels/run/`, bottom edge, fuzzy search +
sliding-highlight list + key hints) is the closest model. The wallpaper panel
also sits on the bottom edge and already lists slideshow feeds (as wallpaper
sources, through the `wallpaper` CLI); it doesn't start windows.

## Design

### 1. slideshow CLI: JSON for the shell (Go side, small)
UI files don't parse human text, so before any QML:

- `slideshow feeds --json` → the `/v1/feeds` array, trimmed to what the picker
  uses: `[{name, sources: <count>, interval_s, mode}]`.
- `slideshow list --json` → the `/v1/sessions` array as is (`[]` when nothing
  runs, exit 0; a missing daemon is socket-activated, so it should not fail).
- `slideshow pick`: if `qs ipc call panels open slideshow` succeeds, return;
  otherwise keep the wofi menu as a fallback (no Quickshell, other machines).

Follow the repo's rules (`docs/HANDOFF.md`): stdlib only, the client sends feed
names, never a command. Tests in `start_test.go`/`e2e_test.go` style with
`--local`.

Why the CLI and not `curl --unix-socket` from QML: the CLI is the stable
contract (it has `--local`, error messages, socket discovery); the HTTP routes
are internal to slideshow.

### 2. `services/Slideshow.qml` (singleton)
Owns every process; the panel only renders and calls functions.

```
property var feeds: []      // [{name, sources, interval_s, mode}]
property var sessions: []   // [{id, feed, query, interval_s, paused, last_item, …}]
property bool loading
property string error

function refresh()                       // feeds + list --json
function start(feed, opts)               // opts: {mode, interval, monitor, query}; only changed ones become flags
function control(id, action)             // "next" | "back" | "pause" | "keep" | "stop"
```

- `start` uses `Quickshell.execDetached(["slideshow", "start", feed, …])`:
  `start` blocks for the window's whole life and must outlive the shell
  (hot reloads).
- `control` runs `slideshow <action> <id>` and refreshes on exit (so pause
  state and the thumbnail update right away).
- Refresh: once on open, then every 2s **only while the panel is open** (no
  daemon polling in the background; there is no event stream). `feeds` only
  changes when feeds.toml changes, so refresh it on open, not on the timer.
- After `start`, sessions appear when the window has its first image (the
  daemon registers the session before that, but `last_item` is empty), so the
  2s timer covers it. Show a "starting…" placeholder row keyed by feed until a
  session for it shows up, or 60s pass (`start`'s own timeout).

### 3. Panel: `panels/slideshow/`
Bottom-edge flared panel, same skeleton as `RunPanel` (flared background at
0.48, slide with `isVisibleOrAnimating`, `HyprlandFocusGrab`, `Esc` closes,
focus to the search field on open). It is a launcher for feeds first; the
open slideshows are an extra section above the list, only when there are any.

```
┌──────────────────────────────────────────────────────┐
│ Open                                   (only if any) │
│ ┌──────┐ slice · 15s · "sunset"   ⏮  ⏯  ⏭  ★  ✕     │  one card per session
│ └──────┘                                             │
│ ──────────────────────────────────────────────────── │
│   escenas      7 sources · 15s                       │  feed list, fuzzy-
│ ▸ slice        4 sources · 15s           ● 1 open    │  filtered by the field
│   noche        4 sources · 15s                       │
│ ──────────────────────────────────────────────────── │
│   mode   [floating]  pseudo   tiled                  │  options for the
│   every  − 15s +        monitor  [HDMI-A-1]  DP-3    │  selected feed
│ ( sli                                           )    │  SearchField
│   ↵ open  ·  / query  ·  ⇥ open slideshows  ·  esc   │  hints
└──────────────────────────────────────────────────────┘
```

#### 3a. Opening a new slideshow (the main flow)
1. `SUPER+CTRL+S` opens the panel; focus is in the search field and the feed
   list shows every feed in feeds.toml (no filtering of any kind: what is in
   the file is what is listed).
2. Typing filters the list (fuzzy, `FuzzyMatch.js`); ↑/↓ moves the selection.
3. The options row under the list belongs to the selected feed and starts at
   that feed's defaults every time the selection changes:
   - **mode** chips (`ModeChip`): `floating | pseudo | tiled`, default = the
     feed's `mode` → `--mode` only if changed.
   - **every**: interval stepper (−/+ buttons, also `Ctrl+←/→`), default = the
     feed's `interval_s` → `--interval` only if changed.
   - **monitor**: one chip per screen (`Quickshell.screens`), default = the
     focused monitor → `--monitor` only when it isn't the focused one.
   - **query**: typing `/` in the field switches it to query mode (like `=`/`;`
     in the launcher); the text after `/` goes as `--q`. The selection stays
     on the feed chosen before the `/`. Feeds whose adapters ignore queries
     just ignore it, so no per-feed check.
4. `↵` (or a click on the row) calls `Slideshow.start(feed, opts)` and closes
   the panel, like the launcher does. The window opens without taking focus
   (rule `no_initial_focus` in slideshow), so the user keeps working.
5. Feedback while it loads comes from slideshow's own notifications
   ("cargando slice…", "el feed está tardando…", errors). If the panel is
   reopened before the first image arrives, the feed shows a "starting…"
   card (see `start` in §2).

Opening the same feed twice is allowed (the daemon deals disjoint images to
each window); the row shows a `● N open` badge so it is a choice, not a
surprise.

#### 3b. Managing open slideshows
- One card per session, above the feed list; the section is absent when
  nothing is open, so the panel is just a launcher then.
- Thumbnail = `last_item` in a `ClippingRectangle` (`rounding.small`),
  `asynchronous: true`, `sourceSize` capped (the pool has 4K+ PNGs). Video
  items (`.mp4/.webm`) get a `movie` MaterialIcon instead of a frame.
- Subtitle: interval, query if any, `paused` state.
- Buttons are `IconButton`s: back, pause (shows `play_arrow` + `fill` 1 when
  paused), next, keep, close (`Theme.error`).
- `Tab` moves focus between the cards and the feed list. On a focused card:
  `b` back, `p`/`Space` pause, `n` next, `k` keep, `Del` close; ←/→ moves
  between cards.
- Selection highlight slides between rows/cards (as in the run panel).

### 4. Entry points
- `ShellState.menus.slideshow`, registered in `Panels.qml` (screen latched to
  the focused monitor on open).
- `GlobalShortcut { name: "toggle-slideshow" }` in `Shortcuts.qml`.
- `Ipc.qml`: `panels` gets `"slideshow"` in `menuKey()`, plus an
  `IpcHandler { target: "slideshow" }` with `open()`, `start(feed, mode, interval, monitor, query)`,
  `control(id, action)` and `state()` (JSON of feeds/sessions as the service
  sees them) for scripting and verification.
- Bind: `SUPER+CTRL+S` → `hl.dsp.global("quickshell:toggle-slideshow")`
  (same pattern as `SUPER+CTRL+W`). The other slideshow binds stay as they are.

## Phases
1. CLI JSON (`feeds --json`, `list --json`) + tests. `pick` → IPC with wofi
   fallback can come at the end, once the panel exists.
2. `services/Slideshow.qml` + the `slideshow` IpcHandler. Verify with
   `qs ipc call slideshow state` before any UI.
3. Panel skeleton + the open flow with defaults: feed list, search, ↵ opens
   with the feed's defaults and closes the panel. Bind it.
4. Options row: mode chips, interval stepper, monitor chips, `/` query mode.
5. Open-slideshow cards with thumbnails, controls and keyboard; hints.
6. `slideshow pick` delegating to the panel; update the slideshow README
   (picker section) and this plan's status in README.md.

## Verification
- **Only use the `slice` feed** for every manual test (start, thumbnails,
  screenshots). Other feeds can carry sensitive content: don't start them,
  and keep their rows out of screenshots when possible (filter the list to
  `slice` with the search field before capturing). The picker itself lists
  every feed; what is in feeds.toml is the user's call.
- `qs log -t 50` clean after hot reload; `qs ipc call slideshow state` matches
  `slideshow list --json`.
- Start `slice` from the panel in each mode and check with `hyprctl clients`
  (class `slideshow`, floating/tiled) that the window opened **without taking
  focus** (`hyprctl activewindow` unchanged).
- Open flow: with `slice` selected, change each option once and check the
  spawned command line (`ps -o args= -C slideshow`): only changed options
  become flags (`--mode`, `--interval`, `--monitor`, `--q`), and the panel
  closes on ↵.
- Controls: next/back change `last_item` (and the thumbnail); pause toggles
  `paused`; keep creates a file under `~/Pictures/slideshow/`; stop removes
  the session.
- Visuals with `grim -g` on the panel area only.

## Decisions
- **No feed filtering**: the picker lists every feed in feeds.toml; what goes
  in that file is the user's call.
- **Thumbnails only for open slideshows**: idle feeds would need peeking into
  the pool (not exposed by the API, and it would show content nobody chose to
  display).
- **Bottom edge**, shared with run/wallpaper (they never open together).

## Outcome
Implemented as planned, with these differences:
- `slideshow pick` calls `qs ipc call slideshow open`, not `panels open
  slideshow`: `qs ipc` exits 0 even on failure ("Target not found.", "Not
  ready…" on stdout), so success = empty output, and only the `slideshow`
  target proves the panel exists.
- Thumbnails read a new `last_path` field, not `last_item` (which is an item
  id, not a path). The daemon sets it on every delivery, and the client reports
  `back` with `PATCH /v1/sessions/{id} {"showing": path}` (paths outside the
  pools are rejected), so the card follows back too.
- The panel takes `WlrKeyboardFocus.Exclusive` while open: every new image
  makes slideshow resize/move its floating window, and Hyprland then gave the
  keyboard to whatever was under the cursor, grab or not.
- The poll also runs while a start is pending (≤60s), so a start made with the
  panel closed doesn't leave a stale "starting…" card. A start that fails
  outright (only possible via IPC with an unknown feed) keeps its placeholder
  until that timeout; slideshow's own notification reports the error.
- Thumbnails wait for the first `list` after opening (`Slideshow.synced`): the
  last open's list may hold windows closed since, whose files are trimmed.
- Layout and keys follow the wallpaper picker, not the launcher: feeds are a
  strip of tabs (name + a dot when one is open; no sources or default
  interval), with one row of options under it (mode, interval, an Open
  button). No search field: the panel holds the keyboard and letters are
  actions. Feeds: ←→/hl or Tab switch feed, ↵ opens, `m`/`M` mode, `[ ]`
  interval, `c` crop, ↑/k goes up to the open slideshows. Cards: the window's own keys
  (`n`, `b`, `p`/Space, `s` keep) plus `x`/Del close; ↑↓/jk move, ↓ past the
  last (or Tab) goes back to the feeds.
- Crop (added after): `c` toggles slideshow's new `crop` (window keeps the
  slot's aspect, or the tile's; mpv crops the image to fill it). It follows
  the feed's `crop` from feeds.toml until touched, then sticks like the other
  options; the flag goes out as `--crop`/`--no-crop` only when it differs.
- No monitor option: windows open on the focused monitor (slideshow's
  default). IPC `slideshow start` still takes one.
- Options don't reset when the feed changes: until touched they show the
  selected feed's default; a value picked sticks (across feeds and opens,
  until the shell restarts), and only becomes a flag where it differs from
  that feed's default.
- No search query (`--q`) in the picker: dropped with the search field. The
  CLI and IPC `slideshow start` still take one; cards show a session's query
  when it has one.
- Extra IPC: `slideshow select <feed>` and `slideshow refresh`, used for
  verification.
