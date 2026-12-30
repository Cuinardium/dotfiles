pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
// Qualified: the module has its own `Network` type, which would shadow the
// qs.services singleton (every property read as undefined: "Wi-Fi is off").
import Quickshell.Networking as Nm

import qs.components
import qs.services
import qs.style
import qs.style.motions

// One Wi-Fi network. Expands into a password field for unknown secured networks.
ColumnLayout {
    id: root

    required property Nm.WifiNetwork network
    property bool expanded: false
    property string error: ""

    readonly property bool secured: Network.isSecured(root.network)

    signal activated()
    signal contextRequested(real x, real y)
    signal passwordRequested()
    signal pskSubmitted(string psk)

    spacing: 0

    readonly property string stateText: {
        if (root.network.stateChanging)
            return root.network.state === Nm.ConnectionState.Disconnecting ? qsTr("Disconnecting…") : qsTr("Connecting…");
        if (root.network.connected)
            return qsTr("Connected");
        if (root.network.known)
            return qsTr("Saved");
        return "";
    }

    onExpandedChanged: {
        password.text = "";
        if (root.expanded)
            password.forceActiveFocus();
    }

    Connections {
        target: root.network

        function onConnectionFailed(reason) {
            root.error = Network.failReasonText(reason);
            const badSecret = reason === Nm.ConnectionFailReason.NoSecrets
                || reason === Nm.ConnectionFailReason.WifiClientFailed
                || reason === Nm.ConnectionFailReason.WifiAuthTimeout;
            if (root.secured && badSecret)
                root.passwordRequested();
        }

        function onConnectedChanged() {
            if (root.network.connected)
                root.error = "";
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
            uiName: root.network.name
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
                text: Network.signalIcon(root.network.signalStrength)
                fill: root.network.connected ? 1 : 0
                color: root.network.connected ? Theme.primary : Theme.on_surface_variant
                font.pointSize: Tokens.appearance.fontSize.normal
            }

            StyledText {
                Layout.fillWidth: true
                text: root.network.name
                color: root.network.connected ? Theme.primary : Theme.on_surface
                font.pointSize: Tokens.appearance.fontSize.small
                elide: Text.ElideRight
            }

            StyledText {
                visible: text.length > 0
                text: root.stateText
                color: Theme.on_surface_variant
                font.pointSize: Tokens.appearance.fontSize.smaller
            }

            MaterialIcon {
                visible: root.secured
                text: "lock"
                color: Theme.outline
                font.pointSize: Tokens.appearance.fontSize.smaller
            }
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: root.expanded ? passwordBox.height + Tokens.appearance.padding.smaller * 2 : 0
        clip: true
        visible: Layout.preferredHeight > 0

        Behavior on Layout.preferredHeight {
            Anim { type: Anim.DefaultSpatial }
        }

        Rectangle {
            id: passwordBox

            y: Tokens.appearance.padding.smaller
            width: parent.width
            height: 32
            radius: Tokens.appearance.rounding.full
            color: Qt.alpha(Theme.primary, 0.12)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Tokens.appearance.padding.normal
                anchors.rightMargin: 2
                spacing: Tokens.appearance.spacing.smaller

                MaterialIcon {
                    text: "key"
                    color: Theme.primary
                    font.pointSize: Tokens.appearance.fontSize.smaller
                }

                TextInput {
                    id: password

                    Layout.fillWidth: true
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.on_surface_variant
                    font.pointSize: Tokens.appearance.fontSize.small
                    font.family: Tokens.appearance.fontFamily.sans
                    echoMode: TextInput.Password
                    clip: true

                    Accessible.role: Accessible.EditableText
                    Accessible.name: qsTr("Password for %1").arg(root.network.name)

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("Password")
                        color: Theme.on_surface_variant
                        visible: !parent.text
                    }

                    onAccepted: {
                        if (submit.enabled)
                            submit.clicked();
                    }
                }

                IconButton {
                    id: submit

                    icon: "arrow_forward"
                    label: qsTr("Connect")
                    enabled: password.text.length > 0
                    onClicked: {
                        root.error = "";
                        root.pskSubmitted(password.text);
                    }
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
        elide: Text.ElideRight
    }
}
