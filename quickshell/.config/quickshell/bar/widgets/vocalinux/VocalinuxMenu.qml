pragma ComponentBehavior: Bound

import QtQuick

import qs.components
import qs.services

// Vocalinux's own tray menu, re-rendered with the shell's popup menu.
PopupMenu {
    id: root

    uiName: "menu:dictation"

    // Prefixes into vocalinux's own menu, grouped as rendered. Labels, enabled
    // state and visibility all come from that menu; a missing entry is hidden.
    // "Recent Snippets" is left out because it needs a nested flyout.
    readonly property var groups: [
        ["Start Voice Typing", "Stop Voice Typing", "Cancel Transcription"],
        ["Transcribe Audio File", "Dictation Pad", "View Logs", "Settings"],
        ["Quit"],
    ]

    ready: Vocalinux.menuReady

    rows: {
        const rows = [];
        for (const group of root.groups) {
            const entries = group.map(prefix => ({ prefix: prefix, entry: Vocalinux.menuEntry(prefix) }))
                .filter(row => row.entry !== null)
                .map(row => ({ key: row.prefix, text: row.entry.text, enabled: row.entry.enabled }));
            if (entries.length === 0)
                continue;
            if (rows.length > 0)
                rows.push({ separator: true });
            rows.push(...entries);
        }
        return rows;
    }

    onOpenChanged: {
        if (root.open && !Vocalinux.menuReady)
            console.warn("Vocalinux: menu opened before its dbusmenu layout was ready");
    }

    onActivated: key => Vocalinux.trigger(key)
}
