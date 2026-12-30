pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell

import qs.components
import qs.services
import qs.style

// Radio tiles, default audio devices and per-app volume.
Flickable {
    id: root

    signal pageRequested(string page)
    signal trayMenuRequested(Item tile, var item)
    signal dismissRequested()

    // A list in it is sliding open or shut, so its height is already moving.
    readonly property bool resizing: outputRow.resizing || inputRow.resizing || tray.resizing

    implicitHeight: content.implicitHeight
    contentHeight: content.implicitHeight
    boundsBehavior: Flickable.StopAtBounds
    clip: root.contentHeight > root.height

    ColumnLayout {
        id: content

        width: root.width
        spacing: Tokens.appearance.spacing.smaller

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.appearance.spacing.extraSmall

            // Machines without a Wi-Fi card (or without NetworkManager) get a
            // read-only wired status instead.
            RadioTile {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                title: Network.hasWifi ? qsTr("Wi-Fi") : Network.statusText
                detail: Network.activeWifiNetwork?.name ?? ""
                icon: {
                    if (!Network.hasWifi)
                        return Network.icon;
                    if (!Network.wifiEnabled)
                        return "wifi_off";
                    return Network.activeWifiNetwork ? Network.signalIcon(Network.activeWifiNetwork.signalStrength) : "wifi";
                }
                active: Network.hasWifi ? Network.wifiEnabled : Network.currentDevice !== null
                toggleable: Network.hasWifi
                hasPage: Network.hasWifi
                onToggled: Network.toggleWifi()
                onPageRequested: root.pageRequested("wifi")
            }

            RadioTile {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                title: qsTr("Bluetooth")
                detail: BluetoothState.primaryDevice ? BluetoothState.statusText : ""
                icon: BluetoothState.icon
                active: BluetoothState.enabled
                toggleable: BluetoothState.available
                hasPage: BluetoothState.available
                onToggled: BluetoothState.toggle()
                onPageRequested: root.pageRequested("bluetooth")
            }
        }

        StyledRect {
            Layout.fillWidth: true
            implicitHeight: devices.implicitHeight + Tokens.appearance.spacing.tiny * 2
            radius: Surfaces.inner(Surfaces.panel.radius, Tokens.appearance.padding.normal)
            color: Surfaces.card

            ColumnLayout {
                id: devices

                anchors.fill: parent
                anchors.margins: Tokens.appearance.spacing.tiny
                spacing: 0

                AudioDeviceRow {
                    id: outputRow

                    Layout.fillWidth: true
                    label: qsTr("Output")
                    icon: "volume_up"
                    mutedIcon: "volume_off"
                    muted: Audio.muted
                    current: Audio.activeSink
                    devices: Audio.sinks
                    onMuteToggled: Audio.toggleMute()
                    onSelected: node => Audio.setDefaultSink(node)
                }

                AudioDeviceRow {
                    id: inputRow

                    Layout.fillWidth: true
                    label: qsTr("Input")
                    icon: "mic"
                    mutedIcon: "mic_off"
                    muted: Audio.sourceMuted
                    current: Audio.defaultSource
                    devices: Audio.sources
                    onMuteToggled: Audio.toggleSourceMute()
                    onSelected: node => Audio.setDefaultSource(node)
                }
            }
        }

        StyledText {
            Layout.leftMargin: Tokens.appearance.padding.small
            visible: Audio.programs.length + Audio.idlePrograms.length > 0
            text: qsTr("Apps")
            color: Theme.on_surface_variant
            font.pointSize: Tokens.appearance.fontSize.smaller
            font.weight: Font.Medium
        }

        Repeater {
            model: ScriptModel {
                values: [...Audio.programs, ...Audio.idlePrograms]
            }

            delegate: AppVolumeRow {
                required property var modelData

                Layout.fillWidth: true
                Layout.leftMargin: Tokens.appearance.spacing.tiny
                node: modelData
            }
        }

        TraySection {
            id: tray

            Layout.fillWidth: true
            Layout.topMargin: Tokens.appearance.spacing.smaller - content.spacing

            onMenuRequested: (tile, item) => root.trayMenuRequested(tile, item)
            onDismissRequested: root.dismissRequested()
        }
    }
}
