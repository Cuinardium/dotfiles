pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Bluetooth

import qs.components
import qs.services
import qs.style

ColumnLayout {
    id: root

    required property BluetoothDevice device
    property string error: ""

    readonly property bool busy: BluetoothState.isBusy(root.device)

    signal activated()
    signal contextRequested(real x, real y)

    spacing: 0

    // Battery takes the slot once connected and settled.
    readonly property string stateText: {
        if (root.device.pairing)
            return qsTr("Pairing…");
        if (root.device.state === BluetoothDeviceState.Connecting)
            return qsTr("Connecting…");
        if (root.device.state === BluetoothDeviceState.Disconnecting)
            return qsTr("Disconnecting…");
        if (root.device.connected && !root.device.batteryAvailable)
            return qsTr("Connected");
        return "";
    }

    Connections {
        target: BluetoothState

        function onPairFailed(device) {
            if (device === root.device)
                root.error = qsTr("Pairing failed. Needs a PIN? Pair from bluetoothctl");
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 36

        StateLayer {
            anchors.fill: parent
            radius: Tokens.appearance.rounding.small
            effectColor: Theme.primary
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            uiName: root.device.name
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) {
                    root.contextRequested(mouse.x, mouse.y);
                } else {
                    root.error = "";
                    root.activated();
                }
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Tokens.appearance.padding.small
            anchors.rightMargin: Tokens.appearance.padding.small
            spacing: Tokens.appearance.spacing.smaller

            MaterialIcon {
                id: deviceIcon

                text: BluetoothState.deviceIcon(root.device)
                fill: root.device.connected ? 1 : 0
                color: root.device.connected ? Theme.primary : Theme.on_surface_variant
                font.pointSize: Tokens.appearance.fontSize.normal

                // Busy pulse, same as the voice typing button.
                SequentialAnimation {
                    running: root.busy
                    loops: Animation.Infinite

                    onRunningChanged: {
                        if (!running)
                            deviceIcon.scale = 1;
                    }

                    NumberAnimation {
                        target: deviceIcon
                        property: "scale"
                        to: 0.82
                        duration: Tokens.appearance.animDurations.expressiveSlowSpatial
                        easing.type: Easing.InOutSine
                    }
                    NumberAnimation {
                        target: deviceIcon
                        property: "scale"
                        to: 1
                        duration: Tokens.appearance.animDurations.expressiveSlowSpatial
                        easing.type: Easing.InOutSine
                    }
                }
            }

            StyledText {
                Layout.fillWidth: true
                text: root.device.name
                color: root.device.connected ? Theme.primary : Theme.on_surface
                font.pointSize: Tokens.appearance.fontSize.small
                elide: Text.ElideRight
            }

            StyledText {
                visible: text.length > 0
                text: root.stateText
                color: Theme.on_surface_variant
                font.pointSize: Tokens.appearance.fontSize.smaller
            }

            Row {
                visible: root.device.batteryAvailable && root.stateText.length === 0
                spacing: 2

                MaterialIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    rotation: 90
                    text: root.device.battery >= 0.95 ? "battery_full" : `battery_${Math.round(root.device.battery * 6)}_bar`
                    color: root.device.battery <= 0.15 ? Theme.error : Theme.on_surface_variant
                    font.pointSize: Tokens.appearance.fontSize.smaller
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("%1%").arg(Math.round(root.device.battery * 100))
                    color: Theme.on_surface_variant
                    font.pointSize: Tokens.appearance.fontSize.smaller
                }
            }
        }
    }

    StyledText {
        Layout.fillWidth: true
        Layout.leftMargin: Tokens.appearance.padding.small
        Layout.bottomMargin: Tokens.appearance.padding.smaller
        visible: root.error.length > 0
        text: root.error
        color: Theme.error
        font.pointSize: Tokens.appearance.fontSize.smaller
        wrapMode: Text.Wrap
    }
}
