pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Bluetooth

/**
 * Bluetooth state for the bar pill and the quick settings Bluetooth page.
 *
 * Pairing only works for devices that don't ask for a PIN/passkey: that needs
 * a BlueZ agent, which Quickshell doesn't provide. Those fail with
 * `pairFailed` and have to be paired from bluetoothctl.
 */
Singleton {
    id: root

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
    readonly property bool available: root.adapter !== null
    readonly property bool enabled: root.adapter?.enabled ?? false
    readonly property bool discovering: root.adapter?.discovering ?? false
    // A scan started here, as opposed to one bluetoothctl is running.
    readonly property bool ownScan: scanTimer.running

    readonly property var devices: root.adapter?.devices.values ?? []

    readonly property var connectedDevices: root.devices.filter(d => d.connected)
    readonly property var pairedDevices: root.devices.filter(d => d.paired && !d.connected).sort(root.byName)
    // Nameless devices are mostly BLE beacons nobody wants to pair with.
    readonly property var availableDevices: root.devices.filter(d => !d.paired && !d.connected && d.deviceName.length > 0).sort(root.byName)

    readonly property BluetoothDevice primaryDevice: root.connectedDevices[0] ?? null

    readonly property string icon: {
        if (!root.enabled)
            return "bluetooth_disabled";
        if (root.primaryDevice)
            return "bluetooth_connected";
        if (root.discovering)
            return "bluetooth_searching";
        return "bluetooth";
    }

    readonly property string statusText: {
        if (!root.available)
            return qsTr("Unavailable");
        if (!root.enabled)
            return qsTr("Off");
        if (!root.primaryDevice)
            return qsTr("On");
        if (root.primaryDevice.batteryAvailable)
            return qsTr("%1 · %2%").arg(root.primaryDevice.name).arg(Math.round(root.primaryDevice.battery * 100));
        return root.primaryDevice.name;
    }

    signal pairFailed(BluetoothDevice device)

    function byName(a, b): int {
        return a.name.localeCompare(b.name);
    }

    function deviceIcon(device: BluetoothDevice): string {
        const icon = device?.icon ?? "";
        if (icon.startsWith("audio-headset") || icon.startsWith("audio-headphones"))
            return "headphones";
        if (icon.startsWith("audio"))
            return "speaker";
        if (icon === "input-mouse")
            return "mouse";
        if (icon === "input-keyboard")
            return "keyboard";
        if (icon === "input-gaming")
            return "sports_esports";
        if (icon === "phone")
            return "smartphone";
        if (icon === "computer")
            return "computer";
        return "bluetooth";
    }

    function isBusy(device: BluetoothDevice): bool {
        return device.pairing || device.state === BluetoothDeviceState.Connecting || device.state === BluetoothDeviceState.Disconnecting;
    }

    function toggle(): void {
        if (root.adapter)
            root.adapter.enabled = !root.adapter.enabled;
    }

    // Discovery keeps the radio busy, so it always times out.
    function scan(seconds: int): void {
        if (!root.adapter || !root.enabled)
            return;
        scanTimer.interval = seconds * 1000;
        scanTimer.restart();
        root.adapter.discovering = true;
    }

    function stopScan(): void {
        scanTimer.stop();
        if (root.adapter?.discovering)
            root.adapter.discovering = false;
    }

    function connectOrPair(device: BluetoothDevice): void {
        if (device.connected) {
            device.disconnect();
        } else if (device.paired) {
            device.connect();
        } else {
            root.pendingPair = device;
            device.pair();
        }
    }

    function forget(device: BluetoothDevice): void {
        device.forget();
    }

    Timer {
        id: scanTimer
        onTriggered: root.stopScan()
    }

    // A freshly paired device is trusted (so it reconnects on its own) and then
    // connected; pairing ending without `paired` means it was refused or needs
    // an agent.
    property BluetoothDevice pendingPair: null

    Connections {
        target: root.pendingPair

        function onPairedChanged() {
            const device = root.pendingPair;
            if (!device.paired)
                return;
            root.pendingPair = null;
            device.trusted = true;
            device.connect();
        }

        // `Paired` can land a moment after the pair call returns, so give it a
        // beat before calling it a failure.
        function onPairingChanged() {
            if (!root.pendingPair.pairing)
                pairCheck.restart();
        }
    }

    Timer {
        id: pairCheck
        interval: 1000

        onTriggered: {
            const device = root.pendingPair;
            if (!device || device.pairing || device.paired)
                return;
            root.pendingPair = null;
            root.pairFailed(device);
        }
    }
}
