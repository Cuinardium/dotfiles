pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Whether logind can reboot straight into the UEFI/BIOS setup. False on BIOS
    // boots and on firmware that doesn't expose the OsIndications variable.
    property bool canRebootToFirmware: false

    readonly property var actions: ["lock", "suspend", "reboot", "poweroff", "rebootToFirmware"]

    // Testing the power menu without the consequences (`qs ipc call session
    // dryRun`): actions are only noted. It always runs out on its own, so the
    // real buttons can't stay dead.
    readonly property bool dryRun: pretending.running
    // The last action asked for, "" for none.
    property string last: ""

    function pretend(seconds: int): void {
        root.last = "";
        pretending.stop();
        if (seconds > 0) {
            pretending.interval = Math.min(seconds, 600) * 1000;
            pretending.start();
        }
    }

    Timer {
        id: pretending
    }

    function _run(action: string, command: var): void {
        root.last = action;
        if (!root.dryRun)
            Quickshell.execDetached(command);
    }

    function lock() {
        root._run("lock", ["hyprlock"]);
    }

    function suspend() {
        root._run("suspend", ["systemctl", "suspend"]);
    }

    function poweroff() {
        root._run("poweroff", ["systemctl", "poweroff"]);
    }

    function reboot() {
        root._run("reboot", ["systemctl", "reboot"]);
    }

    function rebootToFirmware() {
        root._run("rebootToFirmware", ["systemctl", "reboot", "--firmware-setup"]);
    }

    Process {
        running: true
        command: ["busctl", "call", "org.freedesktop.login1", "/org/freedesktop/login1",
            "org.freedesktop.login1.Manager", "CanRebootToFirmwareSetup"]
        stdout: StdioCollector {
            // Reply looks like: s "yes"
            onStreamFinished: root.canRebootToFirmware = text.trim() === 's "yes"'
        }
    }
}
