pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Whether logind can reboot straight into the UEFI/BIOS setup. False on BIOS
    // boots and on firmware that doesn't expose the OsIndications variable.
    property bool canRebootToFirmware: false

    function lock() {
        Quickshell.execDetached(["hyprlock"]);
    }

    function suspend() {
        Quickshell.execDetached(["systemctl", "suspend"]);
    }

    function poweroff() {
        Quickshell.execDetached(["systemctl", "poweroff"]);
    }

    function reboot() {
        Quickshell.execDetached(["systemctl", "reboot"]);
    }

    function rebootToFirmware() {
        Quickshell.execDetached(["systemctl", "reboot", "--firmware-setup"]);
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
