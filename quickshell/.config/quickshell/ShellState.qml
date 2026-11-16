pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    property bool barVisible: true

    property QtObject menus: QtObject {
        property bool powerMenu: false
        property bool runMenu: false
        property bool notificationsOpen: false
        property bool quickSettings: false
        property bool wallpaper: false
        property bool slideshow: false
        // Feed tab to select on the picker's next open ("" = current folder).
        property string wallpaperFeed: ""
    }

    // Quick settings sub-page ("wifi" | "bluetooth") to show on the next open;
    // the panel consumes it and resets it.
    property string quickSettingsPage: ""
}
