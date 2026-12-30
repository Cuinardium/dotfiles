pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth

import qs.components
import qs.services
import qs.style
import qs.style.motions

ColumnLayout {
    id: root

    readonly property int scanSeconds: 30

    signal back()
    signal contextRequested(Item item, real x, real y, var rows, var handler)

    spacing: Tokens.appearance.spacing.smaller

    function showMenu(row: Item, x: real, y: real): void {
        const device = row.device;
        const rows = [];
        if (device.connected)
            rows.push({ key: "disconnect", text: qsTr("Disconnect"), icon: "link_off" });
        if (device.paired)
            rows.push({ key: "forget", text: qsTr("Forget"), icon: "delete", destructive: true });
        root.contextRequested(row, x, y, rows, key => {
            if (key === "disconnect")
                device.disconnect();
            else if (key === "forget")
                BluetoothState.forget(device);
        });
    }

    component SectionLabel: StyledText {
        Layout.topMargin: Tokens.appearance.padding.smaller
        Layout.leftMargin: Tokens.appearance.padding.small
        color: Theme.on_surface_variant
        font.pointSize: Tokens.appearance.fontSize.smaller
        font.weight: Font.Medium
    }

    PageHeader {
        Layout.fillWidth: true
        title: qsTr("Bluetooth")
        checked: BluetoothState.enabled
        onBack: root.back()
        onToggled: BluetoothState.toggle()

        IconButton {
            id: scanButton

            anchors.verticalCenter: parent.verticalCenter
            visible: BluetoothState.enabled
            icon: "bluetooth_searching"
            fill: BluetoothState.discovering ? 1 : 0
            label: BluetoothState.discovering ? qsTr("Stop scanning") : qsTr("Scan for devices")
            onClicked: {
                if (BluetoothState.discovering)
                    BluetoothState.stopScan();
                else
                    BluetoothState.scan(root.scanSeconds);
            }

            BeepMotion {
                running: BluetoothState.discovering
                toColor: Theme.outline_variant
                minOpacity: 1
                target: scanButton.iconItem
            }
        }
    }

    StyledText {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.appearance.padding.normal
        Layout.bottomMargin: Tokens.appearance.padding.normal
        visible: !BluetoothState.enabled || (!BluetoothState.discovering && BluetoothState.connectedDevices.length + BluetoothState.pairedDevices.length === 0)
        horizontalAlignment: Text.AlignHCenter
        text: BluetoothState.enabled ? qsTr("No paired devices. Scan to find some") : qsTr("Bluetooth is off")
        color: Theme.on_surface_variant
    }

    Flickable {
        id: list

        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredHeight: list.contentHeight
        visible: BluetoothState.enabled
        contentHeight: sections.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: list.contentHeight > list.height

        ColumnLayout {
            id: sections

            width: list.width
            spacing: Tokens.appearance.spacing.tiny

            SectionLabel {
                visible: BluetoothState.connectedDevices.length > 0
                text: qsTr("Connected")
            }

            Repeater {
                model: ScriptModel {
                    values: BluetoothState.connectedDevices
                }
                delegate: deviceRow
            }

            SectionLabel {
                visible: BluetoothState.pairedDevices.length > 0
                text: qsTr("Paired")
            }

            Repeater {
                model: ScriptModel {
                    values: BluetoothState.pairedDevices
                }
                delegate: deviceRow
            }

            // BlueZ keeps stale discoveries around, so they only show while a
            // scan is live.
            SectionLabel {
                visible: BluetoothState.discovering
                text: qsTr("Available")
            }

            Repeater {
                model: ScriptModel {
                    values: BluetoothState.discovering ? BluetoothState.availableDevices : []
                }
                delegate: deviceRow
            }
        }
    }

    Component {
        id: deviceRow

        BluetoothDeviceRow {
            id: row

            required property BluetoothDevice modelData

            Layout.fillWidth: true
            device: row.modelData

            onActivated: BluetoothState.connectOrPair(row.modelData)
            onContextRequested: (x, y) => root.showMenu(row, x, y)
        }
    }
}
