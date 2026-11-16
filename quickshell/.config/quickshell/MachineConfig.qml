pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property list<QtObject> _children: [
        FileView {
            path: Quickshell.shellDir + "/machine.json"
            watchChanges: true
            onFileChanged: reload()

            adapter: JsonAdapter {
                id: config
                property string primaryScreen: Quickshell.screens[0]?.name ?? ""
                property string agentsMonitor: ""
                property int iconFontSize: 22
                property string iconSpacing: " "
                property string thermalPath: ""
                // Tray items to keep out of quick settings, matched against the
                // item's id or title (case-insensitive), e.g. ["nm-applet"].
                property var trayHidden: []
            }
        }
    ]

    readonly property string primaryScreen: config.primaryScreen
    // Monitor dueno del scratchpad de agentes. Si no se setea en machine.json,
    // cae al monitor principal. Ojo: tiene que coincidir con el agents_monitor de
    // ~/.config/hypr/modules/hardware/monitors.local.lua
    readonly property string agentsMonitor: config.agentsMonitor || config.primaryScreen
    readonly property int iconFontSize: config.iconFontSize
    readonly property string iconSpacing: config.iconSpacing
    readonly property string thermalPath: config.thermalPath
    readonly property var trayHidden: config.trayHidden ?? []
}
