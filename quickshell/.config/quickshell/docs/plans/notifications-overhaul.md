# Notifications overhaul

Read [README.md](README.md) first for shared conventions.

## Goal
Make notifications fully functional (actions, images, links, replies), never
lose a toast, and make the history panel easier to scan, while keeping the
existing look and the beeping bell.

Do-not-disturb was declined; don't add it.

## Known bugs to fix first (phase 1)
1. **Actions never render.** `NotificationCard.qml` shows the actions `Flow`
   only when `hasActionIcons` is true (that hint means "render actions as
   icons", not "has actions"). Gate on `actions.length > 0`, and use
   `hasActionIcons` only to switch the button to an icon (`action.identifier`
   is then an icon name).
2. **Server capabilities not advertised.** `services/Notifications.qml` keeps
   Quickshell's defaults, so clients don't send actions, markup, images or
   inline replies. Set `actionsSupported`, `actionIconsSupported`,
   `bodyMarkupSupported`, `bodyHyperlinksSupported`, `imageSupported`,
   `inlineReplySupported`, `persistenceSupported: true`.
3. **"Clear all" misses off-screen cards.** It iterates
   `notifList.itemAtIndex()`, which only returns instantiated delegates. Keep
   the staggered swipe for visible cards, then call `Notifications.clearAll()`
   (already added) for the rest when the last animation ends. The
   `clear-notifications` shortcut already uses `clearAll()`.
4. **Toasts get lost and ignore timeouts.** `ShellState.showToast` replaces the
   current toast; bursts lose all but the last. The timer is always 5s.
   Replaced by the queue below.

## Toasts
- Move toast state out of `ShellState` into `services/Toasts.qml`: a queue
  (`toasts: []`), `push(notification)`, `remove(notification)`.
- Show up to **3 stacked** toasts (newest on top). Older ones move down with
  `displaced` transitions (`Anim.DefaultSpatial`); a 4th pushes the oldest out
  (it stays in the history panel).
- Timeout per toast:
  - `expireTimeout > 0` → that value; `-1/0` → 5s default,
  - `urgency === Critical` → no timeout (stays until dismissed),
  - `transient` → 3s, and it's not tracked in history.
- Hovering any toast pauses all timers (resume with remaining time, not a
  restart).
- Clicking the toast body → invoke the `"default"` action if present, else
  focus the sender's window (match `desktopEntry`/`appName` against
  `Hyprland.toplevels` appIds) and dismiss the toast.
- The ignore list (`opencode`, `Hyprshot`, "Claude Code") becomes config:
  `notifications.json` next to `machine.json` (loaded with `FileView` +
  `JsonAdapter`), with per-app rules:
  ```json
  { "rules": [
      { "app": "Hyprshot", "toast": "brief", "history": false },
      { "summaryContains": "Claude Code", "toast": "brief" },
      { "app": "Spotify", "toast": false }
  ] }
  ```
  `toast: "brief"` keeps today's behaviour (shown, auto-dismissed). The agents
  overhaul may route agent notifications here instead of ignoring them.

## Card content
- **Header**: app icon (16px; `appIcon`, else
  `DesktopEntries.byId(desktopEntry)?.icon`, else Material
  `notifications`), app name, **relative time** ("now", "3m", "2h"; stored on
  arrival because the protocol has no timestamp; refreshed by one shared
  1-minute `SystemClock`), close button.
- **Image**: `image` hint shown as a 48px rounded thumbnail to the right of
  summary/body (avatars, screenshots). Screenshot-like wide images: full
  width under the body, max 120px tall, rounded `Tokens.rounding.small`.
- **Body**: max 4 lines in toasts with "…", full in the panel; links
  clickable (`onLinkActivated` → `Qt.openUrlExternally`), cursor changes on
  hover.
- **Actions**: current pill buttons; icon variant when `hasActionIcons`.
- **Inline reply** (`hasInlineReply`): a "Reply" pill that expands an input
  field in the card (height `Anim.DefaultSpatial`); Enter →
  `sendInlineReply(text)`. Needs the toast/panel window to take keyboard
  focus while the field is active.
- **Progress hint** (`hints.value` 0-100, used by some apps for downloads):
  thin progress bar at the bottom of the card.
- Critical: keep the error tint and warning icon.

## History panel
- **Group by app**: consecutive notifications from the same app collapse into
  a stack (shows newest + "+N more"; click expands with height animation).
  Group header has its own clear button.
- Keep `BottomToTop` ordering, swipe-to-dismiss and the staggered clear-all
  animation.
- Empty state: Material `notifications_off` icon above the text.
- Keyboard: arrows move a sliding highlight, `Delete` dismisses, `Enter`
  runs the default action.

## Bell
Keep the `BeepMotion` exactly as it is. Optional: a small count badge (number)
on the bell when > 1, in `Theme.on_primary` over `Theme.primary`.

## Architecture
| File | Change |
|---|---|
| `services/Notifications.qml` | capabilities, arrival timestamps (`Map` id → Date), rules, routing to `Toasts` |
| `services/Toasts.qml` (new) | queue, timers, pause on hover |
| `notifications.json(.sample)` + loader in `MachineConfig` or own singleton | rules |
| `panels/notifications/NotificationCard.qml` | split: `CardHeader`, `CardBody`, `CardActions`, `InlineReply` |
| `panels/notifications/NotificationToast.qml` | becomes a stack (`ListView` of cards) |
| `panels/notifications/NotificationsPanelContent.qml` | grouping, clear-all fix |
| `ShellState.qml` | remove toast fields once `Toasts` exists |

## Phases
1. Bugs 1–3 (small, independent, test with
   `notify-send -A ok=OK -A no=Nope "t" "body <b>bold</b> <a href='https://example.com'>link</a>"`).
2. Toast queue + timeouts + hover pause (bug 4).
3. Card content: icon, time, image, links, progress.
4. Rules file.
5. Grouping in the panel.
6. Inline reply.

## Testing
`notify-send` covers urgency (`-u critical`), timeouts (`-t`), actions (`-A`),
images (`-i`, `-h string:image-path:...`), transient (`-e`), progress
(`-h int:value:42`). Inline reply needs a real client (e.g. a messaging app);
keep a tiny `gdbus` script in `docs/` for manual testing.
