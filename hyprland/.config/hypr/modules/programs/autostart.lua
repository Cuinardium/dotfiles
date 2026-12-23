local wallpaper = "/home/cuini/.local/bin/wallpaper"

hl.on("hyprland.start", function()
    -- System Services (hyprpaper is started by `wallpaper`, which writes its
    -- config first so it comes up already on the right image)
    -- Quickshell is also the polkit agent (services/Polkit.qml). Don't start
    -- hyprpolkitagent next to it: only one can register per session.
    hl.exec_cmd("quickshell &")

    -- Wallpaper: a different one every session (per orientation, re-themes).
    -- If the rotation folder is empty or gone, come back on the last one.
    hl.exec_cmd(wallpaper .. " random --per-orientation || " .. wallpaper .. " restore --theme")

    -- Clipboard: cliphist owns the history (see ~/.config/cliphist/config);
    -- the launcher only reads it. Two watchers because one only fires for the
    -- type it asks for: without --type it infers text and images never land.
    hl.exec_cmd("wl-paste --type text --watch cliphist store &")
    hl.exec_cmd("wl-paste --type image --watch cliphist store &")

    -- Images landing in ~/Downloads (LocalSend sends, browser downloads) go to
    -- the Wayland clipboard, so pi can paste them with Ctrl+V like a screenshot
    -- and cliphist stores them for Super+V. Zero-poll inotify watcher; it
    -- self-guards with a lock, so a hand-launched duplicate just exits.
    hl.exec_cmd("localsend-clip &")

    -- LocalSend: always-on receiver, hidden in tray from session start. No
    -- window, no dock entry; files from favorites land straight in
    -- ~/Downloads (quick save is "paired"). `localsend` re-run just shows
    -- the existing instance's window, and closing it keeps the process alive
    -- (localsend#3392 does not reproduce here), so the LAN never drops.
    hl.exec_cmd("localsend --hidden &")

    -- Cursor Setup
    hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-theme BreezeX-RosePine-Linux")
    hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-size 24")

    -- XDG Desktop Portal settings
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")

    -- Voice dictation (Vocalinux). Hyprland does not process XDG autostart
    -- (~/.config/autostart), so the entry the app writes from its own settings
    -- is never launched here; we start it explicitly. No pgrep guard needed:
    -- vocalinux is single-instance and exits by itself if already running.
    hl.exec_cmd("vocalinux --start-minimized")
end)
