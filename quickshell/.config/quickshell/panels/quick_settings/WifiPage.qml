pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
// Qualified: the module has its own `Network` type, which would shadow the
// qs.services singleton (every property read as undefined: "Wi-Fi is off").
import Quickshell.Networking as Nm

import qs.components
import qs.services
import qs.style
import qs.style.motions

ColumnLayout {
    id: root

    // Only one network shows its password field at a time.
    property Nm.WifiNetwork expandedNetwork: null

    signal back()
    signal contextRequested(Item item, real x, real y, var rows, var handler)

    spacing: Tokens.appearance.spacing.smaller

    function activate(network: Nm.WifiNetwork): void {
        if (network.connected || network.stateChanging)
            return;
        if (network.known || !Network.isSecured(network)) {
            root.expandedNetwork = null;
            Network.connect(network);
        } else {
            root.expandedNetwork = root.expandedNetwork === network ? null : network;
        }
    }

    function showMenu(row: Item, x: real, y: real): void {
        const network = row.network;
        const rows = [];
        if (network.connected)
            rows.push({ key: "disconnect", text: qsTr("Disconnect"), icon: "link_off" });
        if (network.known)
            rows.push({ key: "forget", text: qsTr("Forget"), icon: "delete", destructive: true });
        root.contextRequested(row, x, y, rows, key => {
            if (key === "disconnect")
                Network.disconnect(network);
            else if (key === "forget")
                Network.forget(network);
        });
    }

    PageHeader {
        Layout.fillWidth: true
        title: qsTr("Wi-Fi")
        checked: Network.wifiEnabled
        onBack: root.back()
        onToggled: Network.toggleWifi()

        MaterialIcon {
            id: scanIcon

            anchors.verticalCenter: parent.verticalCenter
            visible: Network.scanning
            text: "wifi_find"
            color: Theme.primary
            font.pointSize: Tokens.appearance.fontSize.normal

            BeepMotion {
                running: Network.scanning
                toColor: Theme.outline_variant
                minOpacity: 1
                target: scanIcon
            }
        }
    }

    StyledText {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.appearance.padding.normal
        Layout.bottomMargin: Tokens.appearance.padding.normal
        visible: !Network.wifiEnabled || Network.sortedWifiNetworks.length === 0
        horizontalAlignment: Text.AlignHCenter
        text: Network.wifiEnabled ? qsTr("Searching for networks…") : qsTr("Wi-Fi is off")
        color: Theme.on_surface_variant
    }

    Flickable {
        id: list

        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredHeight: list.contentHeight
        visible: Network.wifiEnabled
        contentHeight: networks.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: list.contentHeight > list.height

        ColumnLayout {
            id: networks

            width: list.width
            spacing: Tokens.appearance.spacing.tiny

            Repeater {
                model: ScriptModel {
                    values: Network.sortedWifiNetworks
                }

                delegate: WifiNetworkRow {
                    id: row

                    required property Nm.WifiNetwork modelData

                    Layout.fillWidth: true
                    network: row.modelData
                    expanded: root.expandedNetwork === row.modelData

                    onActivated: root.activate(row.modelData)
                    onContextRequested: (x, y) => root.showMenu(row, x, y)
                    onPasswordRequested: root.expandedNetwork = row.modelData
                    onPskSubmitted: psk => {
                        root.expandedNetwork = null;
                        Network.connectWithPsk(row.modelData, psk);
                    }
                }
            }
        }
    }
}
