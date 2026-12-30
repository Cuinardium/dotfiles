pragma Singleton

import QtQuick
import Quickshell

// Stopped, so captures don't change with the hour.
Singleton {
    readonly property date now: new Date()
    readonly property string date: "Wed 14 Jan"
    readonly property string time: "10:08"
}
