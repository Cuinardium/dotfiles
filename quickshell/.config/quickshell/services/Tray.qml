pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray

import qs

// Tray items for the quick-settings "Background apps" section.
//
// Always derived from SystemTray.items: Electron apps register late and
// re-register on restart, so a cached item would point at a dead object.
Singleton {
    id: root

    readonly property var hidden: (MachineConfig.trayHidden ?? []).map(name => String(name).toLowerCase())

    // Vocalinux has its own bar widget (same test as services/Vocalinux.qml).
    function isHidden(item: var): bool {
        const id = (item.id || "").toLowerCase();
        if (id.indexOf("vocalinux") === 0)
            return true;
        const title = (item.title || "").toLowerCase();
        return root.hidden.some(name => name === id || (title.length > 0 && name === title));
    }

    // Passive items ("nothing going on") go last; otherwise the bus order is
    // kept so icons don't shuffle around while the panel is open.
    readonly property var items: {
        const visible = SystemTray.items.values.filter(item => !root.isHidden(item));
        return visible.filter(item => item.status !== Status.Passive)
            .concat(visible.filter(item => item.status === Status.Passive));
    }

    // What a tile shows: the tooltip when the app sets one, then its title, then
    // its id with the usual "_status_icon_1"-style suffix stripped.
    function label(item: var): string {
        if (!item)
            return "";
        if (item.tooltipTitle)
            return item.tooltipTitle;
        if (item.title)
            return item.title;
        return (item.id || "").replace(/[_-]status[_-]?icon.*$/i, "").replace(/[_-]+/g, " ");
    }
}
