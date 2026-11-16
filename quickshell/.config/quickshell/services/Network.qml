pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Networking

/**
 * Network state for the bar pill and the quick settings Wi-Fi page.
 *
 * Wi-Fi control needs the NetworkManager backend; machines without it (or
 * without a Wi-Fi card) still get the wired/offline status, just no page.
 */
Singleton {
    id: root

    readonly property bool available: Networking.backend === NetworkBackendType.NetworkManager

    readonly property var devices: Networking.devices.values

    // The device carrying the connection, wired or wireless.
    readonly property NetworkDevice currentDevice: root.devices.find(d => d.connected) ?? null
    readonly property WifiDevice wifiDevice: root.devices.find(d => d.type === DeviceType.Wifi) ?? null

    readonly property bool hasWifi: root.available && root.wifiDevice !== null
    readonly property bool wifiEnabled: Networking.wifiEnabled
    readonly property bool isWifi: root.currentDevice?.type === DeviceType.Wifi

    readonly property var wifiNetworks: root.wifiDevice?.networks.values ?? []
    readonly property WifiNetwork activeWifiNetwork: root.wifiNetworks.find(n => n.connected) ?? null

    // Connected, then known, then by signal. Signal is compared by icon bucket
    // rather than raw strength, so rows don't shuffle on every scan update while
    // the user is aiming at one (or typing its password).
    readonly property var sortedWifiNetworks: root.wifiNetworks
        .filter(n => n.name.length > 0)
        .sort((a, b) => {
            if (a.connected !== b.connected)
                return a.connected ? -1 : 1;
            if (a.known !== b.known)
                return a.known ? -1 : 1;
            const bucket = root.signalBucket(b.signalStrength) - root.signalBucket(a.signalStrength);
            return bucket !== 0 ? bucket : a.name.localeCompare(b.name);
        })

    readonly property string icon: {
        if (!root.currentDevice)
            return "signal_wifi_off";
        if (!root.isWifi)
            return "lan";
        return root.signalIcon(root.activeWifiNetwork?.signalStrength ?? 0);
    }

    // Short status for the quick settings tile.
    readonly property string statusText: {
        if (root.activeWifiNetwork)
            return root.activeWifiNetwork.name;
        if (root.currentDevice)
            return qsTr("Ethernet");
        if (root.hasWifi && !root.wifiEnabled)
            return qsTr("Off");
        return qsTr("Disconnected");
    }

    // Scanning drains power, so it only runs while something asks for it (the
    // Wi-Fi page while visible).
    property bool scanRequested: false
    readonly property bool scanning: root.wifiDevice?.scannerEnabled ?? false

    Binding {
        target: root.wifiDevice
        property: "scannerEnabled"
        value: root.scanRequested && root.wifiEnabled
        when: root.wifiDevice !== null
        restoreMode: Binding.RestoreNone
    }

    function signalBucket(strength: real): int {
        if (strength > 0.66)
            return 3;
        if (strength > 0.33)
            return 2;
        if (strength > 0)
            return 1;
        return 0;
    }

    function signalIcon(strength: real): string {
        return ["signal_wifi_0_bar", "wifi_1_bar", "wifi_2_bar", "wifi"][root.signalBucket(strength)];
    }

    // OWE ("enhanced open") encrypts without a password, so it counts as open.
    function isSecured(network: WifiNetwork): bool {
        return network.security !== WifiSecurityType.Open && network.security !== WifiSecurityType.Owe;
    }

    function failReasonText(reason: int): string {
        switch (reason) {
        case ConnectionFailReason.NoSecrets:
            return qsTr("Password required");
        case ConnectionFailReason.WifiClientFailed:
            return qsTr("Authentication failed, check the password");
        case ConnectionFailReason.WifiAuthTimeout:
            return qsTr("Authentication timed out");
        case ConnectionFailReason.WifiNetworkLost:
            return qsTr("Network out of range");
        case ConnectionFailReason.WifiClientDisconnected:
            return qsTr("Disconnected by the access point");
        default:
            return qsTr("Connection failed");
        }
    }

    function toggleWifi(): void {
        Networking.wifiEnabled = !Networking.wifiEnabled;
    }

    function connect(network: WifiNetwork): void {
        network.connect();
    }

    function connectWithPsk(network: WifiNetwork, psk: string): void {
        network.connectWithPsk(psk);
    }

    function disconnect(network: WifiNetwork): void {
        network.disconnect();
    }

    function forget(network: WifiNetwork): void {
        network.forget();
    }
}
