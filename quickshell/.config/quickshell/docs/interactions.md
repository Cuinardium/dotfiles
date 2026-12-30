# What a person can do to the shell

Every interaction, and the IPC call that does the same. How the calls work and
what `window` and `element` stand for is in [ipc.md](ipc.md).

- **`ui`** goes after `qs ipc call ui`; **Without the UI** and **Check** go
  after `qs ipc call`.
- `<...>` depends on what is on screen: read it from `ui tree <window>`.
- Scroll areas and text fields have no label: use their id. So does anything
  whose label repeats (two "Reply" buttons, two images in the clipboard).
- Buttons that change name with their state (Mute/Unmute) go by the current one.

## Out of reach

- **The password dialog**: typing, showing the password, changing user and
  authenticating are refused on purpose. It can be read and cancelled.
- **Clicks outside a window**: the compositor handles them. Close with
  `panels close`, or click a menu's button again. Leaving a toast's reply that
  way has no equivalent.
- **Hyprland's own binds**, zen mode among them, and the global shortcuts as
  key presses; the shortcuts' actions all have a call.
- **Disabled controls** are refused, as they are to a click.


## Anywhere

### Global shortcuts

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Toggle the bar (global shortcut) | Shows or hides the bar | - | `bar toggle` | `bar isVisible` → `true` or `false` |
| Toggle the power menu (global shortcut) | Toggles the power panel | - | `panels toggle power` | `panels state` → `power` |
| Toggle the app launcher (global shortcut) | Toggles the launcher in apps mode | - | `launcher toggle apps` | `launcher state` → `open`, `mode` |
| Toggle clipboard history (global shortcut) | Toggles launcher in clipboard mode | - | `launcher toggle clipboard` | `launcher state` → `open`, `mode` |
| Toggle the agent launcher (global shortcut) | Toggles launcher in agents mode | - | `launcher toggle agents` | `launcher state` → `open`, `mode`, `step` |
| Toggle the notifications panel (global shortcut) | Toggles notifications panel | - | `panels toggle notifications` | `panels state` → `notifications` |
| Toggle quick settings (global shortcut) | Toggles quick settings panel | - | `panels toggle quick` | `panels state` → `quick` |
| Toggle the wallpaper picker (global shortcut) | Toggles wallpaper picker panel | - | `panels toggle wallpaper` | `panels state` → `wallpaper` |
| Toggle the slideshow picker (global shortcut) | Toggles slideshow picker panel | - | `panels toggle slideshow` | `panels state` → `slideshow` |
| Clear notifications (global shortcut) | Dismisses every notification at once | - | `notifications clear` | `notifications count` → `0` |
| Toggle zen mode (Hyprland keybind) | Toggles Hyprland zen decorations and bar visibility | - | - | `bar isVisible` → `false` |

### Opening and closing panels

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Press Escape in power, run, notifications, wallpaper or slideshow | Closes the open panel | `key <window> Escape` | `panels close <name>` | `panels state` → `<name>` |
| Press Escape in quick settings with its menu open | Closes context menu, keeping panel open | `key quick Escape` | - | `ui tree quick` → `info.menuOpen` |
| Press Escape on a quick settings subpage | Returns quick settings to its main page | `key quick Escape` | `quickSettings open main` | `ui tree quick` → `info.page` |
| Press Escape on the quick settings main page | Closes the quick settings panel | `key quick Escape` | `panels close quick` | `panels state` → `quick` |
| Press Escape in the polkit dialog | Cancels authentication request and closes dialog | - | `polkit cancel` | `polkit state` → `active` |
| Click outside an open panel or its empty window margin | Closes panel; click passes to window below | - | `panels close <name>` | `panels state` → `<name>` |

### Popup menus and flyouts

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Hover a popup menu row | Opens submenu after 180 ms; other rows close it | `hover <window> <element>` | - | `ui windows` → `visible` of `<window>/flyout` |
| Click a popup menu row that has a submenu | Opens or closes its flyout | `click <window> <element> left` | - | `ui windows` → `visible` of `<window>/flyout` |
| Click a popup menu or flyout action row | Runs the entry and closes the whole menu chain | `click <window> <element> left` | - | `ui windows` → `visible` of `<window>` |
| Click outside a popup menu or flyout | Dismisses the menu and any open flyout | click the button that opened it again | - | `ui windows` → `visible` of `<window>` |
| Click inside quick settings while its menu is open | Dismisses the context menu and swallows the click | `click quick "Dismiss menu" left` | - | `ui tree quick` → `info.menuOpen` |

### Generic controls

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Left click on a button | Runs the button's action on release | `click <window> <element> left` | - | - |
| Right click on a button | Right-clicks buttons that accept the right button | `click <window> <element> right` | - | - |
| Hover a button | Shows hover highlight and pointing-hand cursor | `hover <window> <element>` | - | - |
| Press a button and leave before releasing | Shows press ripple but cancels the click | `drag <window> <element> 200 0` | - | - |
| Press a slider at a point | Jumps slider to pressed point and sets value | `slide <window> <element> 0.5` | - | `ui tree <window>` → `value` of slider |
| Drag a slider | Moves slider value with the pointer | `drag <window> <element> 40 0` | - | `ui tree <window>` → `value` of slider |
| Wheel over a slider | Steps slider value up or down | `wheel <window> <element> 1 false` | - | `ui tree <window>` → `value` of slider |
| Click a switch | Toggles switch through owner's checked binding | `click <window> <element> left` | - | `ui tree <window>` → `checked` |
| Click a clickable progress icon | Runs the owner's click handler | `click <window> <element> left` | - | - |
| Wheel over a clickable progress icon | Forwards wheel notch to owner's handler | `wheel <window> <element> 1 false` | - | - |
| Wheel over a scrollable view | Scrolls list or grid content by wheel notches | `wheel <window> <element> 3 false` | - | `ui tree <window>` → `contentY`, `contentX` |
| Drag a scrollable view | Drags list or grid content with pointer | `drag <window> <element> 0 60` | - | `ui tree <window>` → `contentY`, `contentX` |
| Left click on a tray tile | Activates tray item; menu-only items open their menu | `click <window> <element> left` | `tray activate <item>` | - |
| Middle click on a tray tile | Sends tray item's secondary activation | `click <window> <element> middle` | `tray secondaryActivate <item>` | - |
| Right click on a tray tile | Opens its context menu if it has one | `click <window> <element> right` | - | `ui tree quick` → `info.menuOpen` |
| Wheel over a tray tile | Forwards wheel delta to the tray item | `wheel <window> <element> 1 false` | `tray scroll <item> 120 false` | - |

### Generic inputs

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Type into a text field | Types characters into the focused editable field | `type <window> <text>` | - | `ui tree <window>` → `text` of focused input |
| Press editing keys in a text field | Edits focused text: Backspace, arrows, selection keys | `key <window> Backspace` | - | `ui tree <window>` → `text` of input |


## Bar

### Power button

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Left click on the power button | Opens or closes the power panel | `click bar:<screen> "Power menu" left` | `panels toggle power` | `panels state` → `power` |
| Hover over the power button | Shows hover highlight and pointing cursor | `hover bar:<screen> "Power menu"` | - | - |

### Volume and media

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Left click on the volume knob | Toggles output mute | `click bar:<screen> Volume left` | `audio mute toggle` | `audio state` → `output.muted` |
| Scroll on the volume knob | Raises or lowers output volume by 2% per notch | `wheel bar:<screen> Volume <notches> false` | `audio setVolume <volume>` | `audio state` → `output.volume` |
| Hover over the volume knob | Shows hover highlight and pointing cursor | `hover bar:<screen> Volume` | - | - |
| Scroll on the track title display | Switches to the next or previous media player | `wheel bar:<screen> "<title>" <notches> false` | - | `ui tree bar:<screen>` → title element `label` |
| Left click on the track title display | Does nothing; the click is swallowed | `click bar:<screen> "<title>" left` | - | - |
| Left click on the play/pause knob | Toggles play/pause of the selected player | `click bar:<screen> "Play/pause" left` | `media toggle ""` | `media list` → `playing` |
| Scroll on the play/pause knob | Seeks the selected player 5 seconds per notch | `wheel bar:<screen> "Play/pause" <notches> false` | `media seek "" <seconds>` | `media list` → `position` |
| Hover over the play/pause knob | Shows hover highlight and pointing cursor | `hover bar:<screen> "Play/pause"` | - | - |

### Voice typing

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Left click on the voice typing widget | Toggles voice typing on or off | `click bar:<screen> "Voice typing" left` | `dictation control toggle` | `dictation state` → `state` |
| Hover over the voice typing widget | Shows hover highlight and pointing cursor | `hover bar:<screen> "Voice typing"` | - | - |
| Right click on the voice typing widget | Opens the dictation menu | `click bar:<screen> "Voice typing menu" right` | - | `ui windows` → `menu:dictation` `visible` |
| Hover over a dictation menu row | Highlights the row on hover | `hover menu:dictation "Start Voice Typing"` | - | - |
| Click Start Voice Typing in the dictation menu | Starts voice typing | `click menu:dictation "Start Voice Typing" left` | `dictation menu "Start Voice Typing"` | `dictation state` → `state` |
| Click Stop Voice Typing in the dictation menu | Stops voice typing | `click menu:dictation "Stop Voice Typing" left` | `dictation menu "Stop Voice Typing"` | `dictation state` → `state` |
| Click Cancel Transcription in the dictation menu | Cancels the current transcription | `click menu:dictation "Cancel Transcription" left` | `dictation menu "Cancel Transcription"` | `dictation state` → `state` |
| Click Transcribe Audio File in the dictation menu | Opens the audio file transcription flow | `click menu:dictation "Transcribe Audio File" left` | `dictation menu "Transcribe Audio File"` | - |
| Click Dictation Pad in the dictation menu | Opens Dictation Pad | `click menu:dictation "Dictation Pad" left` | `dictation menu "Dictation Pad"` | - |
| Click View Logs in the dictation menu | Opens Vocalinux logs | `click menu:dictation "View Logs" left` | `dictation menu "View Logs"` | - |
| Click Settings in the dictation menu | Opens Vocalinux settings | `click menu:dictation "Settings" left` | `dictation menu "Settings"` | - |
| Click Quit in the dictation menu | Quits Vocalinux | `click menu:dictation "Quit" left` | `dictation menu "Quit"` | `dictation state` → `state` |
| Click a disabled dictation menu row | Nothing happens; the row is disabled | - | - | - |

### Agents

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Left click on the agents robot | Toggles the special agents workspace | `click bar:<screen> Agents left` | `agents toggle` | `agents state` → `workspaceOpen` |
| Right click on the agents robot | Toggles the agents menu | `click bar:<screen> Agents right` | `agents menu` | `ui windows` → `menu:agents` `visible` |
| Hover over the agents robot | Shows hover highlight and pointing cursor | `hover bar:<screen> Agents` | - | - |
| Left click on an agent glyph | Focuses that agent's window | `click bar:<screen> "Agent <address>" left` | `agents focus <address>` | `agents list` → `focused` |
| Middle click on an agent glyph | Closes that agent's window | `click bar:<screen> "Agent <address>" middle` | `agents close <address>` | `agents list` → `address` gone |
| Right click on an agent glyph | Toggles the agents menu | `click bar:<screen> "Agent <address>" right` | `agents menu` | `ui windows` → `menu:agents` `visible` |
| Hover over an agent glyph | Shows hover highlight and pointing cursor | `hover bar:<screen> "Agent <address>"` | - | - |
| Hover over an agents menu row | Highlights the row on hover | `hover menu:agents "<name> — <state> · <since>"` | - | - |
| Click an agent row in the agents menu | Focuses that agent's window | `click menu:agents "<name> — <state> · <since>" left` | `agents focus <address>` | `agents list` → `focused` |
| Click New agent in another project in the agents menu | Opens the launcher in agents mode | `click menu:agents "New agent in another project…" left` | `launcher open agents` | `launcher state` → `open`, `mode` |
| Click New Claude Code in the agents menu | Launches a new Claude Code agent in the shown directory | `click menu:agents "New Claude Code in <dir>" left` | `agents launch claude "" ""` | `agents list` → new `kind` |
| Click New OpenCode in the agents menu | Launches a new OpenCode agent in the shown directory | `click menu:agents "New OpenCode in <dir>" left` | `agents launch opencode "" ""` | `agents list` → new `kind` |
| Click New pi in the agents menu | Launches a new pi agent in the shown directory | `click menu:agents "New pi in <dir>" left` | `agents launch pi "" ""` | `agents list` → new `kind` |

### Quick settings and notifications

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Left click on the quick settings pill | Opens or closes the quick settings panel | `click bar:<screen> "Quick settings" left` | `panels toggle quick` | `panels state` → `quick` |
| Hover over the quick settings pill | Shows hover highlight and pointing cursor | `hover bar:<screen> "Quick settings"` | - | - |
| Left click on the notification button | Opens or closes the notifications panel | `click bar:<screen> Notifications left` | `panels toggle notifications` | `panels state` → `notifications` |
| Hover over the notification button | Shows hover highlight and pointing cursor | `hover bar:<screen> Notifications` | - | - |

### Workspaces

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Left click on an unfocused workspace pill | Switches to that workspace | `click bar:<screen> "Workspace <name>" left` | `workspaces focus <name>` | `workspaces list` → `focused` |
| Hover over an unfocused workspace pill | Shows hover highlight and pointing cursor | `hover bar:<screen> "Workspace <name>"` | - | - |

### Menus

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Click outside the agents menu | Closes the agents menu | - | `agents menu` | `ui windows` → `menu:agents` `visible` |
| Click outside the dictation menu | Closes the dictation menu | `click bar:<screen> "Voice typing menu" right` (its button again) | - | `ui windows` → `menu:dictation` `visible` |


## Quick settings

### Panel and pages

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Left click Quick settings pill in the bar | Toggle the quick settings panel | `click bar:<screen> "Quick settings" left` | `panels toggle quick` | `panels state` → `quick` |
| Click outside the panel | Close panel, even with menu open | - | `panels close quick` | `panels state` → `quick` |
| Press Escape | Close menu, then subpage, then panel | `key quick Escape` | `quickSettings open main`; `panels close quick` | `ui tree quick` → `info.menuOpen`, `info.page`; `panels state` → `quick` |
| Click inside panel with a menu open | Dismiss the context menu only | `click quick "Dismiss menu" left` | - | `ui tree quick` → `info.menuOpen` |
| Left click Back on a subpage header | Return to the main page | `click quick "Back" left` | `quickSettings open main` | `ui tree quick` → `info.page` |
| Left click Wi-Fi tile body | Open the Wi-Fi subpage | `click quick "Wi-Fi settings" left` | `quickSettings open wifi` | `ui tree quick` → `info.page` |
| Left click Bluetooth tile body | Open the Bluetooth subpage | `click quick "Bluetooth settings" left` | `quickSettings open bluetooth` | `ui tree quick` → `info.page` |

### Radio toggles

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Left click Wi-Fi tile icon or Wi-Fi header switch | Toggle the Wi-Fi radio | `click quick "Toggle Wi-Fi" left` | `wifi power toggle` | `wifi state` → `enabled` |
| Left click Bluetooth tile icon or Bluetooth header switch | Toggle the Bluetooth radio | `click quick "Toggle Bluetooth" left` | `bluetooth power toggle` | `bluetooth state` → `enabled` |

### Audio devices

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Left click Output row header | Expand or collapse output device list | `click quick "Output devices" left` | - | `ui tree quick` → `elements[].expanded` |
| Left click Output mute | Mute output; label flips to Unmute Output | `click quick "Mute Output" left` | `audio mute toggle` | `audio state` → `output.muted` |
| Left click a listed output device | Set the default output device | `click quick "<device>" left` | `audio setOutput <device>` | `audio state` → `output.devices[].current` |
| Left click Input row header | Expand or collapse input device list | `click quick "Input devices" left` | - | `ui tree quick` → `elements[].expanded` |
| Left click Input mute | Mute input; label flips to Unmute Input | `click quick "Mute Input" left` | `audio muteInput toggle` | `audio state` → `input.muted` |
| Left click a listed input device | Set the default input device | `click quick "<device>" left` | `audio setInput <device>` | `audio state` → `input.devices[].current` |
| Left click Output or Input row with one device | Disabled; nothing expands | - | - | `ui tree quick` → `elements[].enabled` |

### Main page list

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Wheel over the main page list | Scroll the main page content | `wheel quick "<scroll id>" <steps> false` | - | `ui tree quick` → `elements[].contentY` |
| Drag the main page list | Scroll the main page content | `drag quick "<scroll id>" 0 <dy>` | - | `ui tree quick` → `elements[].contentY` |
| Wheel over a row, tile or header | Wheel swallowed; list does not scroll | `wheel quick "Mute Output" 3 false` | - | `ui tree quick` → `elements[].contentY` |

### App volume

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Click an app volume slider track | Set app volume to clicked value | `slide quick "<app> volume" <value>` | `audio setProgramVolume <app> <value>` | `audio state` → `programs[].volume` |
| Drag an app volume slider | Drag app volume continuously | `drag quick "<app> volume" <dx> 0` | `audio setProgramVolume <app> <value>` | `audio state` → `programs[].volume` |
| Wheel over an app volume slider | Step app volume 0.02 per notch | `wheel quick "<app> volume" <steps> false` | `audio setProgramVolume <app> <value>` | `audio state` → `programs[].volume` |
| Hover an app volume slider | Enlarge slider handle (visual only) | `hover quick "<app> volume"` | - | - |
| Left click app mute | Toggle app mute; label flips Mute/Unmute | `click quick "Mute <app>" left` | `audio muteProgram <app> toggle` | `audio state` → `programs[].muted` |

### Background apps (tray)

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Left click Background apps row | Expand or collapse the tray grid | `click quick "Background apps" left` | - | `ui tree quick` → `elements[].expanded` |
| Left click a tray icon | Activate its app and close panel | `click quick "<label>" left` | `tray activate <name>`; `panels close quick` | `panels state` → `quick` |
| Left click a menu-only tray icon | Open its tray menu | `click quick "<label>" left` | - | `ui tree quick` → `info.menuOpen` |
| Middle click a tray icon | Trigger its secondary action | `click quick "<label>" middle` | `tray secondaryActivate <name>` | - |
| Right click a tray icon | Open its tray menu | `click quick "<label>" right` | - | `ui tree quick` → `info.menuOpen` |
| Wheel over a tray icon | Scroll the tray item | `wheel quick "<label>" <steps> false` | `tray scroll <name> <delta> false` | - |

### Wi-Fi page

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Left click a connected Wi-Fi network | Clear error; no connection change | `click quick "<network>" left` | - | `wifi state` → `networks[].connected` |
| Left click a saved or open Wi-Fi network | Connect to that network | `click quick "<network>" left` | `wifi connect <network>` | `wifi state` → `networks[].connected` |
| Left click an unknown secured network | Show its password field | `click quick "<network>" left` | - | `ui tree quick` → `elements[].expanded` |
| Type into the Wi-Fi password field | Enter password into focused field | `type quick "<password>"` | - | `ui tree quick` → `elements[].enabled` |
| Press Enter in the password field | Submit password and connect | `key quick Return` | - | `wifi state` → `networks[].busy` |
| Left click the Connect arrow | Submit password and connect | `click quick "Connect" left` | - | `wifi state` → `networks[].busy` |
| Right click a Wi-Fi network row | Open its context menu | `click quick "<network>" right` | - | `ui tree quick` → `info.menuOpen` |
| Left click Disconnect in the Wi-Fi menu | Disconnect that network | `click menu:quick "Disconnect" left` | `wifi disconnect <network>` | `wifi state` → `networks[].connected` |
| Left click Forget in the Wi-Fi menu | Forget saved network and password | `click menu:quick "Forget" left` | `wifi forget <network>` | `wifi state` → `networks[].known` |
| Wheel over the Wi-Fi network list | Scroll the Wi-Fi network list | `wheel quick "<scroll id>" <steps> false` | - | `ui tree quick` → `elements[].contentY` |
| Drag the Wi-Fi network list | Scroll the Wi-Fi network list | `drag quick "<scroll id>" 0 <dy>` | - | `ui tree quick` → `elements[].contentY` |

### Bluetooth page

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Left click Scan for devices | Start scan; label becomes Stop scanning | `click quick "Scan for devices" left` | `bluetooth scan 30`; `bluetooth scan 0` | `bluetooth state` → `scanning` |
| Left click a connected device row | Disconnect the device | `click quick "<device>" left` | `bluetooth disconnect <device>` | `bluetooth state` → `devices[].connected` |
| Left click a paired device row | Connect the device | `click quick "<device>" left` | `bluetooth connect <device>` | `bluetooth state` → `devices[].connected` |
| Left click an unpaired available device | Pair and connect the device | `click quick "<device>" left` | `bluetooth connect <device>` | `bluetooth state` → `devices[].connected` |
| Right click a Bluetooth device row | Open its context menu | `click quick "<device>" right` | - | `ui tree quick` → `info.menuOpen` |
| Left click Disconnect in the Bluetooth menu | Disconnect the device | `click menu:quick "Disconnect" left` | `bluetooth disconnect <device>` | `bluetooth state` → `devices[].connected` |
| Left click Forget in the Bluetooth menu | Forget the paired device | `click menu:quick "Forget" left` | `bluetooth forget <device>` | `bluetooth state` → `devices[].paired` |

### Context menu and flyout

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Hover a tray menu row with submenu | Open submenu flyout after a pause | `hover menu:quick "<label>"` | - | `ui tree menu:quick/flyout` → `ok` |
| Move pointer off a menu row | Clear hover; pending timer may still open flyout | `unhover menu:quick` | - | `ui tree menu:quick/flyout` → `ok` |
| Left click a tray menu row with submenu | Open or close its submenu flyout | `click menu:quick "<label>" left` | - | `ui tree menu:quick/flyout` → `ok` |
| Left click a tray leaf, check or radio entry | Trigger entry and close menu | `click menu:quick "<label>" left` | - | `ui tree quick` → `info.menuOpen` |
| Left click a disabled menu row | No action; menu stays open | - | - | - |
| Hover or click a row in a submenu flyout | Act on nested tray submenu rows | `click menu:quick/flyout "<label>" left` | - | `ui tree quick` → `info.menuOpen` |

### Shared controls

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Hover or press any enabled control | Show hover highlight or press ripple | `hover quick "Mute Output"` | - | - |


## Notifications, password dialog and power menu

### Notification panel

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Left-click Notifications in the bar (or its shortcut) | Opens or closes history panel; clears toasts | `click bar:<screen> Notifications left` | `panels toggle notifications` | `panels state` → `notifications` |
| Left-click outside the notification panel | Closes the panel | - | `panels close notifications` | `panels state` → `notifications` |
| Press Up / Down in the panel | Moves keyboard highlight between notification groups | `key notifications Up` / `key notifications Down` | - | `ui tree notifications` → `info.current` |
| Press Delete in the panel | Dismisses newest notification of highlighted group | `key notifications Delete` | `notifications dismiss <id>` | `notifications list` → entry gone |
| Press Return / Enter in the panel | Activates highlighted notification; closes panel | `key notifications Return` | `notifications activate <id>` | `notifications list` → entry gone |
| Press Space in the panel | Expands or collapses highlighted stacked group | `key notifications Space` | - | `ui tree notifications` → button label `Collapse` |
| Left-click Clear all | Dismisses every notification with stagger animation | `click notifications "Clear all" left` | `notifications clear` | `notifications count` → 0 |
| Press the clear-notifications global shortcut | Dismisses every notification | - | `notifications clear` | `notifications count` → 0 |
| Left-click a notification card | Runs default action or focuses sender; closes panel | `click notifications "<app>: <summary>" left` | `notifications activate <id>` | `notifications list` → entry gone |
| Drag a notification card sideways | Swipes card away and dismisses notification | `drag notifications "<app>: <summary>" -200 0` | `notifications dismiss <id>` | `notifications list` → entry gone |
| Left-click a card's close button | Dismisses that notification | `click notifications "Dismiss <summary>" left` | `notifications dismiss <id>` | `notifications list` → entry gone |
| Left-click a link in a card body | Opens URL in external handler | `click notifications "<url>" left` | - | - |
| Hover a link in a card body | Shows pointing-hand cursor | `hover notifications "<url>"` | - | - |
| Left-click a notification action pill | Invokes the application action | `click notifications "<action>" left` | `notifications invoke <id> <action>` | `notifications list` → entry gone (if non-resident) |
| Left-click a Reply pill | Opens inline reply field | `click notifications Reply left` | - | `ui tree notifications` → input `focused` |
| Type in a reply field | Enters reply text | `type notifications "<text>"` | - | `ui tree notifications` → input `text` |
| Press Return in a reply field | Sends reply and closes field | `key notifications Return` | `notifications reply <id> <text>` | `ui tree notifications` → no input |
| Left-click Send in a reply field | Sends reply and closes field | `click notifications Send left` | `notifications reply <id> <text>` | `ui tree notifications` → no input |
| Press Escape in a reply field | Closes reply field and discards draft | `key notifications Escape` | - | `ui tree notifications` → no input |
| Left-click Expand / Collapse in a group header | Expands or collapses the stacked group | `click notifications Expand left` / `click notifications Collapse left` | - | `ui tree notifications` → label `Collapse` / `Expand` |
| Left-click Clear in a group header | Dismisses every notification in that group | `click notifications "Clear <app>" left` | `notifications dismiss <id>` (each member) | `notifications list` → group entries gone |
| Left-click "+N more" under a stack | Expands the stacked group | `click notifications "+<N> more" left` | - | `ui tree notifications` → label `Collapse` |
| Wheel over the notification list | Scrolls the history | `wheel notifications "<app>: <summary>" 3 false` | - | `ui tree notifications` → scroll `contentY` |

### Notification toasts

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Left-click a toast card | Removes toast and activates notification | `click toasts "<app>: <summary>" left` | `notifications activate <id>` | `notifications list` → entry gone |
| Drag a toast card sideways | Swipes toast away and dismisses notification | `drag toasts "<app>: <summary>" -200 0` | `notifications dismiss <id>` | `notifications list` → entry gone |
| Left-click a toast's close button | Dismisses toast and notification | `click toasts "Dismiss <summary>" left` | `notifications dismiss <id>` | `notifications list` → entry gone |
| Left-click a toast action pill | Invokes the application action | `click toasts "<action>" left` | `notifications invoke <id> <action>` | `notifications list` → entry gone (if non-resident) |
| Left-click a toast Reply pill | Opens reply field; pauses timers; grabs keyboard | `click toasts Reply left` | - | `ui tree toasts` → `info.replying` |
| Type in a toast reply field | Enters reply text | `type toasts "<text>"` | - | `ui tree toasts` → input `text` |
| Press Return in a toast reply field | Sends reply and closes field | `key toasts Return` | `notifications reply <id> <text>` | `ui tree toasts` → `info.replying` |
| Left-click Send on a toast reply | Sends reply and closes field | `click toasts Send left` | `notifications reply <id> <text>` | `ui tree toasts` → `info.replying` |
| Press Escape in a toast reply field | Closes reply field and discards draft | `key toasts Escape` | - | `ui tree toasts` → `info.replying` |
| Hover over the toast stack | Pauses toast timers | `hover toasts "<app>: <summary>"` | - | `ui tree toasts` → `info.paused` |
| Move pointer off the toast stack | Resumes toast timers | `unhover toasts` | - | `ui tree toasts` → `info.paused` |
| Left-click a link in a toast body | Opens URL in external handler | `click toasts "<url>" left` | - | - |
| Hover a link in a toast body | Shows pointing-hand cursor | `hover toasts "<url>"` | - | - |
| Left-click outside a replying toast | Drops focus; reply field and draft stay | - | - | `ui tree toasts` → `info.replying` |
| Left-click beside a toast | Click passes through; toast stays | - | - | - |

### Polkit dialog

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Trigger a polkit request from an application | Opens password dialog over all panels | - | - | `polkit state` → `active` |
| Type in the password field | Enters password as bullets | - | - | - |
| Left-click the show/hide password eye | Reveals or masks the password | - | - | - |
| Press Escape in the dialog | Cancels request and closes dialog | - | `polkit cancel` | `polkit state` → `active` |
| Press Return in the password field | Submits password to PAM | - | - | `polkit state` → `active` |
| Left-click Authenticate | Submits password to PAM | - | - | `polkit state` → `active` |
| Left-click Cancel | Cancels request and closes dialog | - | `polkit cancel` | `polkit state` → `active` |
| Left-click the user name row | Switches to next identity; clears password | - | - | - |
| Left-click outside the dialog | Click passes through; dialog stays open | - | - | `polkit state` → `active` |

### Power menu

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Left-click Power menu in the bar (or its shortcut) | Opens or closes the power menu | `click bar:<screen> "Power menu" left` | `panels toggle power` | `panels state` → `power` |
| Left-click outside the power menu | Closes the power menu | - | `panels close power` | `panels state` → `power` |
| Press Escape in the power menu | Closes the power menu | `key power Escape` | `panels close power` | `panels state` → `power` |
| Press Tab / arrow keys in the power menu | Ignored; buttons have no keyboard activation | `key power Tab` | - | `panels state` → `power` |
| Left-click Lock | Locks the screen and closes the menu | `click power Lock left` | `session run lock` | `session state` → `last` |
| Left-click Suspend | Suspends the system and closes the menu | `click power Suspend left` | `session run suspend` | `session state` → `last` |
| Left-click Reboot | Reboots the system and closes the menu | `click power Reboot left` | `session run reboot` | `session state` → `last` |
| Left-click Power off | Powers off the system and closes the menu | `click power "Power off" left` | `session run poweroff` | `session state` → `last` |
| Left-click Reboot to firmware | Reboots into firmware setup; shown when supported | `click power "Reboot to firmware" left` | `session run rebootToFirmware` | `session state` → `last` |

### Notification rules and test script

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|


## Launcher

### Opening and closing

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Press the app launcher shortcut | Toggle the launcher on its Apps tab | - | `launcher toggle apps` | `launcher state` → `open`, `mode` |
| Press the clipboard shortcut | Open or close the launcher on Clipboard | - | `launcher toggle clipboard` | `launcher state` → `mode` |
| Press the new-agent shortcut | Open or close the launcher on Agents | - | `launcher toggle agents` | `launcher state` → `mode`, `step` |
| Press Esc | Close the launcher panel | `key run Escape` | `panels close run` | `panels state` → `run` |
| Click outside the panel or move focus away | Close the launcher; outside click passes through | - | `panels close run` | `panels state` → `run` |

### Search and editing

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Type in the search field in Apps | Filter apps; a sum also adds a calc row | `type run <text>` | `launcher query <text>` | `launcher state` → `query`, `results` |
| Type = as the first character | Switch to Calc with the rest as expression | `type run "=2+2"` | `launcher query "=2+2"` | `launcher state` → `mode`, `query`, `results[0]` |
| Type ; as the first character | Switch to Clipboard with the rest as query | `type run ";foo"` | `launcher query ";foo"` | `launcher state` → `mode`, `query`, `results` |
| Type > as the first character | Switch to Agents project step | `type run ">foo"` | `launcher query ">foo"` | `launcher state` → `mode`, `step`, `query` |
| Type in the search field in Calc | Evaluate the expression and show result or error | `type run 2+2` | `launcher query 2+2` | `launcher state` → `results[0]` |
| Type in the search field in Clipboard | Filter clipboard history entries | `type run <text>` | `launcher query <text>` | `launcher state` → `results` |
| Type in the Agents project search | Filter projects; a leading c/o/p alias picks kind | `type run <text>` | `launcher query <text>` | `launcher state` → `results`, `kind` |
| Click the Clear button | Empty the search field and reset results | `click run Clear left` | `launcher query ""` | `launcher state` → `query` |
| Press Ctrl+Backspace in search | Clear the whole search text | `key run ctrl+Backspace` | `launcher query ""` | `launcher state` → `query` |
| Press Backspace on an empty search field | Leave Calc, Clipboard or Agents for Apps | `key run Backspace` | `launcher back` | `launcher state` → `mode` |
| Click or drag in the search field | Place the caret or select text only | `click run "RunPanelContent/SearchField:input#1" left` | - | - |
| Move caret or select in search text | Move the caret or selection only | `key run Left` | - | - |

### Modes and agent kind

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Click a mode tab | Switch to that mode and clear the query | `click run Apps left` | `launcher open <mode>` | `launcher state` → `mode`, `query` |
| Press Ctrl+Tab / Ctrl+Shift+Tab | Cycle launcher modes in search or prompt | `key run ctrl+Tab` | `launcher open <mode>` | `launcher state` → `mode` |
| Click a kind chip | Pick Claude Code, OpenCode or pi for new agent | `click run "Claude Code" left` | `launcher pickKind claude` | `launcher state` → `kind` |
| Press Ctrl+Left / Ctrl+Right in Agents | Cycle the agent kind in project step or empty message | `key run ctrl+Right` | `launcher pickKind <kind>` | `launcher state` → `kind` |

### Moving through results

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Press Tab / Shift+Tab, or Left / Right in the grid | Move selection to next or previous item | `key run Tab` | - | `launcher state` → `selected` |
| Press Down / Up or Ctrl+J/K/N/P | Move selection one row; clipboard preview follows | `key run Down` | - | `launcher state` → `selected` |
| Press PageDown / PageUp | Move selection a page down or up | `key run PageDown` | - | `launcher state` → `selected` |
| Hover a result row or grid cell | Move selection to hovered row; clipboard preview follows | `hover run <name>` | - | `launcher state` → `selected` |
| Scroll the result list or app grid | Scroll list or grid without changing selection | `wheel run <name> -3 false` | - | `ui tree run` → `contentY` |
| Drag the result list or app grid | Scroll the view by dragging | `drag run "<scroll id>" 0 <dy>` | - | `ui tree run` → `contentY` |
| Hover a button, tab or chip | Show the hover highlight only | `hover run Apps` | - | - |
| Right-click or middle-click a control | Nothing; no context menu exists | `click run Apps right` | - | - |
| Press and hold a button | Show ripple; no long-press action; release clicks | `click run Apps left` | - | - |

### Choosing and copying results

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Click an app in the grid or results | Launch that app and close launcher | `click run <name> left` | `launcher activate <index>` | `launcher state` → `open` |
| Click the inline calc row | Copy the result and close launcher | `click run <name> left` | `launcher activate 0` | `launcher state` → `open` |
| Click a clipboard result | Copy that entry to clipboard and close | `click run <name> left` | `launcher activate <index>` | `launcher state` → `open` |
| Click an agent project | Open the first-message prompt for it | `click run <name> left` | `launcher activate <index>` | `launcher state` → `step`, `project` |
| Click Copy result on the calc card | Copy the result and close launcher | `click run "Copy result" left` | `launcher activate 0` | `launcher state` → `open` |
| Click the calc card with an invalid expression | Nothing; card is disabled | `click run "Copy result" left` | `launcher activate 0` | `launcher state` → `open` |
| Press Return / Enter in Apps | Launch selected app or copy inline calc result | `key run Return` | `launcher activate -1` | `launcher state` → `open` |
| Press Return / Enter in Calc | Copy the result and close launcher | `key run Return` | `launcher activate -1` | `launcher state` → `open` |
| Press Return / Enter in Clipboard | Copy selected entry and close launcher | `key run Return` | `launcher activate -1` | `launcher state` → `open` |
| Press Return / Enter on an agent project | Choose project and open the message prompt | `key run Return` | `launcher activate -1` | `launcher state` → `step`, `project` |
| Press Return / Enter with nothing to run | Nothing happens; panel stays open | `key run Return` | `launcher activate -1` | `launcher state` → `open` |

### Agent message prompt

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Type in the message box | Set the first message; prefixes stay literal | `type run <text>` | `launcher query <text>` | `launcher state` → `query` |
| Press Shift+Enter in the message box | Insert a new line in the message | `key run shift+Return` | `launcher query <multiline text>` | `launcher state` → `query` |
| Move caret or select in the message | Move the caret or selection only | `key run Left` | - | - |
| Click or drag in the message box | Place the caret or select text only | `click run "RunPanelContent/PromptBox:input#1" left` | - | - |
| Scroll the message box | Scroll the message text | `wheel run "RunPanelContent/PromptBox:scroll#1" <notches> false` | - | `ui tree run` → `contentY` |
| Press Return / Enter in the message box | Launch the agent with message and close | `key run Return` | `launcher activate 0` | `launcher state` → `open` |
| Click Launch | Launch the agent with message and close | `click run Launch left` | `launcher activate 0` | `launcher state` → `open` |
| Click Back to projects | Return to the project picker step | `click run "Back to projects" left` | `launcher back` | `launcher state` → `step` |
| Press Backspace on an empty message | Return to the project picker step | `key run Backspace` | `launcher back` | `launcher state` → `step` |


## Wallpaper and slideshow pickers

### Wallpaper picker — open and close

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Open the wallpaper picker | Show picker on focused monitor | - | `panels open wallpaper` | `panels state` → `wallpaper` true |
| Press Esc in wallpaper picker | Close wallpaper picker | `key wallpaper Escape` | `panels close wallpaper` | `panels state` → `wallpaper` false |
| Left click outside wallpaper card | Close picker when focus grab clears | - | `panels close wallpaper` | `panels state` → `wallpaper` false |

### Wallpaper picker — tabs and grid

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Press Left / H in grid | Move selection one image left | `key wallpaper Left` | - | `ui tree wallpaper` → `info.selected` |
| Press Right / L in grid | Move selection one image right | `key wallpaper Right` | - | `ui tree wallpaper` → `info.selected` |
| Press Up / K in grid | Move selection one image up | `key wallpaper Up` | - | `ui tree wallpaper` → `info.selected` |
| Press Down / J in grid | Move selection down; fetch more at feed end | `key wallpaper Down` | - | `ui tree wallpaper` → `info.selected` |
| Press Tab | Switch to next folder or feed tab | `key wallpaper Tab` | - | `ui tree wallpaper` → `info.tab` |
| Press Shift+Tab | Switch to previous folder or feed tab | `key wallpaper Shift+Tab` | - | `ui tree wallpaper` → `info.tab` |
| Left click folder tab | Select folder tab | `click wallpaper "<folder>" left` | - | `ui tree wallpaper` → `info.tab` |
| Left click feed tab | Select feed tab | `click wallpaper "<feed>" left` | `wallpaper openFeed <feed>` | `ui tree wallpaper` → `info.tab` |
| Left click an image cell | Select and apply image immediately | `click wallpaper "<file>" left` | `wallpaper applyTo <path> <target> <seed>` | `wallpaper state` → `monitors` |
| Wheel over wallpaper grid | Scroll grid vertically; fetch at feed end | `wheel wallpaper "<file>" -3 false` | - | `ui tree wallpaper` → scroll `contentY` |
| Drag wallpaper grid | Flick grid; fetch at feed end | `drag wallpaper "<file>" 0 -200` | - | `ui tree wallpaper` → scroll `contentY` |
| Wheel over tab strip | Scroll overflowing tabs sideways | `wheel wallpaper "<tab>" -3 false` | - | `ui tree wallpaper` → scroll `contentX` |
| Left click feed footer Fetch more | Fetch more images for feed | `click wallpaper "Fetch more" left` | `wallpaper fetch <feed> <target>` | `wallpaper state` → `fetching` |

### Wallpaper picker — palette and footer

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Press [ | Choose previous palette seed | `key wallpaper [` | `wallpaper applyTo <path> <target> <seed>` | `ui tree wallpaper` → `info.seed` |
| Press ] | Choose next palette seed | `key wallpaper ]` | `wallpaper applyTo <path> <target> <seed>` | `ui tree wallpaper` → `info.seed` |
| Left click palette seed chip | Choose palette seed candidate | `click wallpaper "Seed <n>" left` | `wallpaper applyTo <path> <target> <seed>` | `ui tree wallpaper` → `info.seed` |
| Press Return / Enter | Apply selected image to current target | `key wallpaper Return` | `wallpaper applyTo <path> <target> <seed>` | `wallpaper state` → `monitors` |
| Press R | Apply random folder image or fresh feed image | `key wallpaper r` | `wallpaper random <folder>` / `wallpaper fromFeed <feed> <target>` | `wallpaper state` → `monitors` |
| Press T | Cycle apply target monitor, orientation or all | `key wallpaper t` | - | `ui tree wallpaper` → `info.target` |
| Press F | Fetch more images for feed | `key wallpaper f` | `wallpaper fetch <feed> <target>` | `wallpaper state` → `fetching` |
| Press S | Keep selected feed image in library | `key wallpaper s` | `wallpaper keep <path>` | `wallpaper library` → rotation folder `images` |
| Left click target option | Choose apply target: This monitor, Landscape, Portrait, All | `click wallpaper "<target>" left` | - | `ui tree wallpaper` → `info.target` |
| Left click Keep button | Keep selected feed image in library | `click wallpaper "Keep in the library (s)" left` | `wallpaper keep <path>` | `wallpaper library` → rotation folder `images` |
| Left click Random button in folder | Apply random image from this folder | `click wallpaper "Random from this folder (r)" left` | `wallpaper random <folder>` | `wallpaper state` → `monitors` |
| Left click Random button on feed | Apply fresh image from this feed | `click wallpaper "A fresh one from the feed (r)" left` | `wallpaper fromFeed <feed> <target>` | `wallpaper state` → `monitors` |
| Left click Apply button | Apply selected image to current target | `click wallpaper Apply left` | `wallpaper applyTo <path> <target> <seed>` | `wallpaper state` → `monitors` |
| Hover over wallpaper cell, tab, chip or button | Show hover highlight only | `hover wallpaper "<file>"` | - | - |

### Slideshow picker — open and close

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Open the slideshow picker | Show slideshow picker | - | `slideshow open` | `panels state` → `slideshow` true |
| Press Esc in slideshow picker | Close slideshow picker | `key slideshow Escape` | `panels close slideshow` | `panels state` → `slideshow` false |
| Left click outside slideshow card | Close picker when focus grab clears | - | `panels close slideshow` | `panels state` → `slideshow` false |

### Slideshow picker — feeds

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Press Left / H / Shift+Tab in feeds | Select previous feed | `key slideshow Left` | `slideshow select <feed>` | `ui tree slideshow` → `info.feed` |
| Press Right / L / Tab in feeds | Select next feed | `key slideshow Right` | `slideshow select <feed>` | `ui tree slideshow` → `info.feed` |
| Press Up / K in feeds | Select last open slideshow; enter cards area | `key slideshow Up` | - | `ui tree slideshow` → `info.area` (`cards`) |
| Press Return / Enter in feeds | Open selected feed slideshow | `key slideshow Return` | `slideshow start <feed> "" 0 "" ""` | `slideshow state` → `starting` |
| Press M / Shift+M in feeds | Cycle slideshow mode forward or backward | `key slideshow m` | `slideshow start <feed> <mode> 0 "" ""` | `ui tree slideshow` → `info.mode` |
| Press C in feeds | Toggle crop-to-fill option | `key slideshow c` | - | `ui tree slideshow` → `info.crop` |
| Press V in feeds | Hide or show selected feed cover | `key slideshow v` | `slideshow toggleCover <feed>` | - |
| Press [ / ] in feeds | Step interval shorter or longer | `key slideshow [` | `slideshow start <feed> "" <interval> "" ""` | `ui tree slideshow` → `info.interval` |
| Left click feed card | Select feed; click again opens slideshow | `click slideshow "<feed>" left` | `slideshow select <feed>` / `slideshow start <feed> "" 0 "" ""` | `ui tree slideshow` → `info.feed`; `slideshow state` → `starting` |
| Hover over feed card | Reveal cover hide/show button | `hover slideshow "<feed>"` | - | - |
| Left click cover eye button after hover | Hide or show cover; label flips when hidden | `click slideshow "Hide cover (v)" left` | `slideshow toggleCover <feed>` | - |
| Wheel over feed strip | Scroll feeds sideways | `wheel slideshow "<feed>" -3 false` | - | `ui tree slideshow` → scroll `contentX` |

### Slideshow picker — open slideshows

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Press Up / K in cards | Select previous open slideshow card | `key slideshow Up` | - | `ui tree slideshow` → `info.session` |
| Press Down / J in cards | Select next card; past last returns to feeds | `key slideshow Down` | - | `ui tree slideshow` → `info.session` |
| Press Tab / Shift+Tab in cards | Return keyboard focus to feeds | `key slideshow Tab` | - | `ui tree slideshow` → `info.area` |
| Left click open slideshow card | Select open slideshow card; placeholders ignored | `click slideshow "Session <id>" left` | - | `ui tree slideshow` → `info.session` |
| Hover over open slideshow card | Reveal its control buttons | `hover slideshow "Session <id>"` | - | - |
| Press N in cards | Show next image in selected slideshow | `key slideshow n` | `slideshow control <id> next` | `slideshow state` → `sessions` `last_path` |
| Press B / Backspace in cards | Show previous image in selected slideshow | `key slideshow b` | `slideshow control <id> back` | `slideshow state` → `sessions` `last_path` |
| Press P / Space in cards | Pause or resume selected slideshow | `key slideshow p` | `slideshow control <id> pause` | `slideshow state` → `sessions[].paused` |
| Press S in cards | Keep current image in library | `key slideshow s` | `slideshow control <id> keep` | - |
| Press X / Delete in cards | Close selected slideshow window | `key slideshow x` | `slideshow control <id> stop` | `slideshow state` → `sessions` omits id |
| Press Return / Enter in cards | Swallow key; no action | `key slideshow Return` | - | - |
| Left click Back control | Show previous image in that slideshow | `click slideshow Back left` | `slideshow control <id> back` | `slideshow state` → `sessions` `last_path` |
| Left click Pause / Resume control | Pause or resume that slideshow | `click slideshow Pause left` | `slideshow control <id> pause` | `slideshow state` → `sessions[].paused` |
| Left click Next control | Show next image in that slideshow | `click slideshow Next left` | `slideshow control <id> next` | `slideshow state` → `sessions` `last_path` |
| Left click Keep control | Keep current image in library | `click slideshow Keep left` | `slideshow control <id> keep` | - |
| Left click Close control | Close that slideshow window | `click slideshow Close left` | `slideshow control <id> stop` | `slideshow state` → `sessions` omits id |
| Wheel over open-slideshows list | Scroll list when more than three slideshows | `wheel slideshow "Session <id>" -3 false` | - | `ui tree slideshow` → scroll `contentY` |
| Drag open-slideshows list | Flick list when more than three slideshows | `drag slideshow "Session <id>" 0 -200` | - | `ui tree slideshow` → scroll `contentY` |

### Slideshow picker — footer

| Interaction | What it does | `ui` | Without the UI | Check |
|---|---|---|---|---|
| Left click mode chip | Pick floating, pseudo or tiled mode | `click slideshow "floating" left` | `slideshow start <feed> <mode> 0 "" ""` | `ui tree slideshow` → `info.mode` |
| Left click Shorter interval | Step interval down to previous value | `click slideshow "Shorter interval" left` | `slideshow start <feed> "" <interval> "" ""` | `ui tree slideshow` → `info.interval` |
| Left click Longer interval | Step interval up to next value | `click slideshow "Longer interval" left` | `slideshow start <feed> "" <interval> "" ""` | `ui tree slideshow` → `info.interval` |
| Left click crop button | Toggle crop-to-fill option | `click slideshow "Crop to fill the window (c)" left` | - | `ui tree slideshow` → `info.crop` |
| Left click Open button | Start selected feed with options; close picker | `click slideshow Open left` | `slideshow start <feed> "" 0 "" ""` | `slideshow state` → `starting` |
