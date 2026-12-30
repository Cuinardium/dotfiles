import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import qs.services

import "../util/IpcReply.js" as Reply

// Wi-Fi, Bluetooth and the tray. Connecting and pairing take a while: these
// answer once asked, `state` shows how it went.
Scope {
    id: root

    function network(name: string): var {
        return Reply.pick(Network.sortedWifiNetworks, name, n => n.name, n => n.name);
    }

    IpcHandler {
        target: "wifi"

        // JSON {"available", "enabled", "scanning", "status", "networks": [{name, connected, known, secured, busy, signal}]}
        // Networks out of date unless the Wi-Fi page is open: only it scans.
        function state(): string {
            return JSON.stringify({
                available: Network.hasWifi, enabled: Network.wifiEnabled, scanning: Network.scanning, status: Network.statusText,
                networks: Network.sortedWifiNetworks.map(n => ({
                    name: n.name, connected: n.connected, known: n.known, secured: Network.isSecured(n),
                    busy: n.stateChanging, signal: n.signalStrength
                }))
            });
        }
        // state: "on" | "off" | "toggle"
        function power(state: string): string {
            const wanted = Reply.wanted(state, Network.wifiEnabled);
            if (wanted === null)
                return Reply.fail(Reply.BAD_STATE);
            if (!Network.hasWifi)
                return Reply.fail("no Wi-Fi here");
            if (wanted !== Network.wifiEnabled)
                Network.toggleWifi();
            return Reply.ok({ enabled: wanted });
        }
        // Saved and open networks only: a password doesn't belong in a command line.
        function connect(name: string): string {
            const found = root.network(name);
            if (found.error)
                return Reply.fail(found.error);
            if (found.item.connected || found.item.stateChanging)
                return Reply.fail(found.item.connected ? "already connected" : "busy");
            if (!found.item.known && Network.isSecured(found.item))
                return Reply.fail("needs a password: connect from quick settings");
            Network.connect(found.item);
            return Reply.ok();
        }
        function disconnect(name: string): string {
            const found = root.network(name);
            if (found.error)
                return Reply.fail(found.error);
            if (!found.item.connected)
                return Reply.fail("not connected");
            Network.disconnect(found.item);
            return Reply.ok();
        }
        // Deletes the saved network, password included.
        function forget(name: string): string {
            const found = root.network(name);
            if (found.error)
                return Reply.fail(found.error);
            if (!found.item.known)
                return Reply.fail("not a saved network");
            Network.forget(found.item);
            return Reply.ok();
        }
    }

    function device(name: string): var {
        return Reply.pick(BluetoothState.devices, name, d => d.address, d => d.name);
    }

    IpcHandler {
        target: "bluetooth"

        // JSON {"available", "enabled", "scanning", "devices": [{address, name, connected, paired, trusted, busy, battery}]}
        function state(): string {
            return JSON.stringify({
                available: BluetoothState.available, enabled: BluetoothState.enabled, scanning: BluetoothState.discovering,
                devices: BluetoothState.devices.map(d => ({
                    address: d.address, name: d.name, connected: d.connected, paired: d.paired, trusted: d.trusted,
                    busy: BluetoothState.isBusy(d), battery: d.batteryAvailable ? d.battery : null
                }))
            });
        }
        // state: "on" | "off" | "toggle"
        function power(state: string): string {
            const wanted = Reply.wanted(state, BluetoothState.enabled);
            if (wanted === null)
                return Reply.fail(Reply.BAD_STATE);
            if (!BluetoothState.available)
                return Reply.fail("no Bluetooth adapter");
            if (wanted !== BluetoothState.enabled)
                BluetoothState.toggle();
            return Reply.ok({ enabled: wanted });
        }
        // 0 stops a running scan.
        function scan(seconds: int): string {
            if (!BluetoothState.enabled)
                return Reply.fail("Bluetooth is off");
            if (seconds > 0)
                BluetoothState.scan(Math.min(seconds, 300));
            else
                BluetoothState.stopScan();
            return Reply.ok();
        }
        // device: an address or name from `state`. Pairs first if it has to.
        function connect(device: string): string {
            const found = root.device(device);
            if (found.error)
                return Reply.fail(found.error);
            if (found.item.connected || BluetoothState.isBusy(found.item))
                return Reply.fail(found.item.connected ? "already connected" : "busy");
            BluetoothState.connectOrPair(found.item);
            return Reply.ok();
        }
        function disconnect(device: string): string {
            const found = root.device(device);
            if (found.error)
                return Reply.fail(found.error);
            if (!found.item.connected)
                return Reply.fail("not connected");
            found.item.disconnect();
            return Reply.ok();
        }
        // Unpairs it.
        function forget(device: string): string {
            const found = root.device(device);
            if (found.error)
                return Reply.fail(found.error);
            if (!found.item.paired)
                return Reply.fail("not paired");
            BluetoothState.forget(found.item);
            return Reply.ok();
        }
    }

    function trayItem(name: string): var {
        return Reply.pick(Tray.items, name, i => i.id, i => Tray.label(i));
    }

    // An item's menu is only on screen: open it with `ui click`, right button.
    IpcHandler {
        target: "tray"

        // JSON [{id, label, hasMenu, onlyMenu}]
        function list(): string {
            return JSON.stringify(Tray.items.map(i => ({ id: i.id, label: Tray.label(i), hasMenu: i.hasMenu, onlyMenu: i.onlyMenu })));
        }
        // item: an id or label from `list`.
        function activate(item: string): string {
            const found = root.trayItem(item);
            if (found.error)
                return Reply.fail(found.error);
            if (found.item.onlyMenu)
                return Reply.fail("this one only has a menu");
            found.item.activate();
            return Reply.ok();
        }
        // The middle click.
        function secondaryActivate(item: string): string {
            const found = root.trayItem(item);
            if (found.error)
                return Reply.fail(found.error);
            found.item.secondaryActivate();
            return Reply.ok();
        }
        function scroll(item: string, delta: int, horizontal: bool): string {
            const found = root.trayItem(item);
            if (found.error)
                return Reply.fail(found.error);
            found.item.scroll(delta, horizontal);
            return Reply.ok();
        }
    }
}
