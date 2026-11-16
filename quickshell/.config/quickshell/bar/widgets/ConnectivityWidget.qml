import QtQuick
import QtQuick.Layouts

import qs
import qs.components
import qs.services
import qs.style
import qs.style.motions

StyledRect {
    id: root

    readonly property bool panelOpen: ShellState.menus.quickSettings

    implicitWidth: layout.implicitWidth + Tokens.appearance.padding.small * 2
    implicitHeight: layout.implicitHeight + Tokens.appearance.padding.small
    Layout.alignment: Qt.AlignVCenter
    color: root.panelOpen ? Qt.alpha(Theme.primary, 0.24) : Qt.alpha(Theme.background, 0.24)

    Accessible.role: Accessible.Button
    Accessible.name: qsTr("Quick settings")

    RowLayout {
        id: layout
        anchors.left: parent.left
        anchors.leftMargin: Tokens.appearance.padding.small
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.appearance.spacing.smaller

        Item {
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: networkFg.implicitWidth
            implicitHeight: networkFg.implicitHeight

            MaterialIcon {
                text: "wifi"
                fill: 0
                color: Theme.outline_variant
                visible: Network.isWifi
            }

            MaterialIcon {
                id: networkFg
                text: Network.icon
                fill: Network.isWifi || root.panelOpen ? 1 : 0
                color: Network.currentDevice ? Theme.primary : Theme.outline
            }
        }

        SeparatorDot {}

        MaterialIcon {
            id: btIcon
            text: BluetoothState.icon
            fill: root.panelOpen ? 1 : 0
            Layout.alignment: Qt.AlignVCenter

            // BeepMotion writes the colour imperatively when it stops; the
            // Binding restores the on/off colour afterwards.
            Binding {
                target: btIcon
                property: "color"
                value: BluetoothState.enabled ? Theme.primary : Theme.outline_variant
                when: !btMotion.running
                restoreMode: Binding.RestoreBinding
            }

            BeepMotion {
                id: btMotion
                running: BluetoothState.discovering
                toColor: Theme.outline_variant
                minOpacity: 1
                target: btIcon
            }
        }
    }

    StateLayer {
        anchors.fill: parent
        radius: Tokens.appearance.rounding.full
        effectColor: Theme.primary
        onClicked: ShellState.menus.quickSettings = !ShellState.menus.quickSettings
    }
}
