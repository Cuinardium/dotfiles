pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

import qs.components
import qs.services
import qs.style
import qs.style.motions

// Default device row (output or input) that expands inline into the device list.
ColumnLayout {
    id: root

    property string label
    property string icon
    property string mutedIcon
    property bool muted: false
    property var current: null
    property var devices: []
    property bool expanded: false
    // The list is sliding open or shut.
    readonly property bool resizing: resizeAnim.running

    signal muteToggled()
    signal selected(var node)

    spacing: 0

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 36

        StateLayer {
            anchors.fill: parent
            radius: Tokens.appearance.rounding.small
            effectColor: Theme.primary
            enabled: root.devices.length > 1
            uiName: qsTr("%1 devices").arg(root.label)
            onClicked: root.expanded = !root.expanded
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 4
            anchors.rightMargin: Tokens.appearance.padding.small
            spacing: Tokens.appearance.spacing.smaller

            IconButton {
                icon: root.muted ? root.mutedIcon : root.icon
                iconColor: root.muted ? Theme.error : Theme.primary
                fill: root.muted ? 0 : 1
                label: root.muted ? qsTr("Unmute %1").arg(root.label) : qsTr("Mute %1").arg(root.label)
                enabled: root.current !== null
                onClicked: root.muteToggled()
            }

            StyledText {
                text: root.label
                color: Theme.on_surface_variant
                font.pointSize: Tokens.appearance.fontSize.smaller
            }

            StyledText {
                Layout.fillWidth: true
                text: root.current ? Audio.deviceName(root.current) : qsTr("None")
                font.pointSize: Tokens.appearance.fontSize.small
                elide: Text.ElideRight
            }

            MaterialIcon {
                visible: root.devices.length > 1
                text: "expand_more"
                color: Theme.on_surface_variant
                font.pointSize: Tokens.appearance.fontSize.normal
                rotation: root.expanded ? 180 : 0

                Behavior on rotation {
                    Anim { type: Anim.DefaultSpatial }
                }
            }
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: root.expanded ? list.implicitHeight : 0
        clip: true
        visible: Layout.preferredHeight > 0

        Behavior on Layout.preferredHeight {
            Anim { id: resizeAnim; type: Anim.DefaultSpatial }
        }

        Column {
            id: list

            width: parent.width
            bottomPadding: Tokens.appearance.padding.smaller

            Repeater {
                model: root.devices

                delegate: Item {
                    id: device

                    required property var modelData
                    readonly property bool isCurrent: device.modelData === root.current

                    width: list.width
                    height: 30

                    StateLayer {
                        anchors.fill: parent
                        radius: Tokens.appearance.rounding.small
                        effectColor: Theme.primary
                        uiName: Audio.deviceName(device.modelData)
                        onClicked: {
                            root.selected(device.modelData);
                            root.expanded = false;
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 4
                        anchors.rightMargin: Tokens.appearance.padding.small
                        spacing: Tokens.appearance.spacing.smaller

                        MaterialIcon {
                            Layout.preferredWidth: 28
                            horizontalAlignment: Text.AlignHCenter
                            text: device.isCurrent ? "check_circle" : "radio_button_unchecked"
                            fill: device.isCurrent ? 1 : 0
                            color: device.isCurrent ? Theme.primary : Theme.outline
                            font.pointSize: Tokens.appearance.fontSize.normal
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: Audio.deviceName(device.modelData)
                            color: device.isCurrent ? Theme.primary : Theme.on_surface
                            font.pointSize: Tokens.appearance.fontSize.smaller
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
