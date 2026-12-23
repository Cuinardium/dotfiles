# Quick settings panel

Read [README.md](README.md) first for shared conventions.

## Goal
Clicking the connectivity pill (Wi-Fi • Bluetooth) opens a panel that lets you
do everything you currently need `nmtui`, `bluetoothctl` or `pavucontrol` for,
without leaving the shell:

- Wi-Fi on/off, network list, connect (with password), disconnect, forget.
- Bluetooth on/off, paired + discovered devices, connect/disconnect/pair,
  device battery.
- Audio output and input device selection, per-app volume and mute.

## Non-goals
- VPN, wired-connection settings, IP configuration (keep `nmtui` for that).
- Brightness (no OSD was wanted; can be added later as one slider).
- Do-not-disturb toggle (declined).

## UX

### Entry
- Left click on `ConnectivityWidget` toggles `ShellState.menus.quickSettings`.
  The pill gets the same "open" treatment as the notification/power buttons:
  background `Qt.alpha(Theme.primary, 0.24)` and icons `fill: 1` while open.
- Scroll on the pill: nothing (avoid accidental toggles).
- `GlobalShortcut` `toggle-quick-settings` and IPC `panels toggle quick`.

### Layout
A **floating card** under the right side of the bar (rounded, `Theme.background`
at 0.48 + 1px outline border), dropping in with a short slide + fade. It is not
edge-attached: the bar's exclusive zone keeps it off the screen edge, so flares
would end in mid-air. Very compact: 320px wide, single-line 36–40px rows,
small fonts. Height grows with content up to 70% of the screen. Tiles show the
connected SSID/device when there is one, else their name.

```
╭───────────────────────────────╮
│ [ Wi-Fi  ▸ ] [ Bluetooth ▸ ] │  ← two large tiles: icon, name, subtitle
│  HomeNet        Buds Pro 80%  │     (SSID / device), click = open its page,
├───────────────────────────────┤     round icon = toggle radio
│ 🔊 Output: FiiO K11       ▾  │  ← device rows: click expands an inline list
│ 🎙 Input:  Blue Yeti       ▾  │
├───────────────────────────────┤
│ Apps                          │
│ firefox   ───────●──── 🔊    │  ← per-app sliders (Audio.programs)
│ spotify   ────●─────── 🔊    │
╰───────────────────────────────╯
```

### Pages
The Wi-Fi and Bluetooth tiles open a sub-page in place: the main page slides
left and the sub-page slides in from the right (`x` animated with
`Anim.DefaultSpatial`, opacity with `StandardSmall`). A back arrow (and `Esc`
once) returns; `Esc` on the main page closes the panel.

**Wi-Fi page**
- Header: back, "Wi-Fi", switch (`Networking.wifiEnabled`).
- Scanning: `WifiDevice.scannerEnabled = true` while the page is visible,
  `false` on leave (avoid draining power). Header shows the same
  `BeepMotion` pulse the BT icon uses for discovering.
- List sorted: connected, known, then by `signalStrength`. Row = signal icon
  (same mapping as `ConnectivityWidget.networkIcon`), SSID, lock icon when
  `security` isn't open, state text while `stateChanging`.
- Click on a known/open network → `connect()`. Click on a secured unknown
  network → the row expands into an inline password field (`TextInput` styled
  like the launcher search) → `connectWithPsk(psk)`. Failure
  (`connectionFailed` + `ConnectionFailReason`) shows a one-line error under
  the row in `Theme.error`.
- Row context (right click): Disconnect / Forget, rendered with the shared
  popup menu component (see "Shared work").

**Bluetooth page**
- Header: back, "Bluetooth", switch (`Bluetooth.defaultAdapter.enabled`),
  scan button toggling `discovering` (auto-stops after 30s).
- Sections: "Connected", "Paired", "Available" (only while discovering).
- Row = device icon (`BluetoothDevice.icon` mapped to Material symbols:
  audio-headset → `headphones`, input-mouse → `mouse`, phone → `smartphone`,
  fallback `bluetooth`), name, battery % when `batteryAvailable`, spinner
  while `pairing` / state connecting.
- Click: connect/disconnect; unpaired: `pair()` then `trusted = true` then
  `connect()`. Right click: Forget.

### Audio section
- Extend `services/Audio.qml`:
  - `sinks` / `sources`: `Pipewire.nodes` filtered by `isSink` / audio
    source, not streams; `setDefaultSink(node)` via
    `Pipewire.preferredDefaultAudioSink`, same for source.
  - `defaultSource`, `sourceMuted`, `toggleSourceMute()`.
  - `programs` already exists; add a tracker for their `audio`.
- Device rows expand inline (height animated with `Anim.DefaultSpatial`) into
  the list of devices, current one with `fill: 1` check icon.
- Per-app row: app icon (`DesktopEntries.heuristicLookup(appName)?.icon`,
  fallback Material `music_note`), name, slider, mute toggle. The slider is a
  new `components/StyledSlider.qml`: 4px track `Qt.alpha(Theme.primary, 0.15)`,
  filled part `Theme.primary`, 14px round handle, wheel ±2% like the bar knob.

## Architecture

| File | Change |
|---|---|
| `ShellState.qml` | `menus.quickSettings` |
| `services/Network.qml` (new) | wraps `Quickshell.Networking`: current device, wifi device, sorted networks, `connect/connectWithPsk/forget`, scan lifetime. `ConnectivityWidget` moves its logic here. |
| `services/BluetoothState.qml` (new) | wraps `Quickshell.Bluetooth`: adapter, grouped devices, `toggle()`, `scan(seconds)`, `connectOrPair(dev)`. |
| `services/Audio.qml` | sinks/sources/default switching, source mute, program tracking. |
| `components/StyledSlider.qml`, `components/StyledSwitch.qml` (new) | Material 3 switch: 52×32 track, thumb grows 16→24px when on, `Anim.FastSpatial`. |
| `components/PopupMenu.qml` (new) | Generic version of `VocalinuxMenu` (rows model, separators, anchor logic). `VocalinuxMenu` becomes a thin wrapper. |
| `panels/quick_settings/QuickSettingsPanel.qml` | window, focus grab, slide. |
| `panels/quick_settings/MainPage.qml`, `WifiPage.qml`, `BluetoothPage.qml`, `AudioSection.qml`, rows... | content. |
| `bar/widgets/ConnectivityWidget.qml` | read from services, `StateLayer` click, open state. |
| `Panels.qml`, `Shortcuts.qml`, `Ipc.qml` | register. |

## Phases
1. **Groundwork**: `Network`/`BluetoothState` services, move logic out of
   `ConnectivityWidget` (no visual change). Switch,
   slider, generic `PopupMenu`.
2. **Panel shell + main page**: tiles with toggles, audio device rows.
   *Done when* toggling Wi-Fi/BT from the panel is reflected in the pill.
3. **Wi-Fi page** including PSK entry and errors.
4. **Bluetooth page** including pairing.
5. **Per-app volume**.
6. Polish: tray section from [system-tray.md](system-tray.md) (done).
   Keyboard navigation (arrows move a sliding highlight, Enter activates,
   Space toggles) was dropped: the panel is mouse-driven, `Esc` still closes.

## Risks / open questions
- `Quickshell.Networking` requires NetworkManager; confirm on every machine
  (`Networking.backend`). If a machine uses iwd only, hide the Wi-Fi page.
- PSK entry: the panel must be `focusable: true` and the text input needs
  focus while the grab is active; test with the existing textinput warnings in
  the log in mind.
- Pairing devices that ask for a PIN needs a BlueZ agent; Quickshell doesn't
  provide one. Out of scope: show "Pair from bluetoothctl" for those.
