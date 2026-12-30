import QtQuick
import Quickshell
import Quickshell.Io

// Stands in for the system's polkit in services/Polkit.qml, driven by
//     qs ipc call fakePolkit request
//     qs ipc call fakePolkit answer right     (anything else is a wrong one)
Scope {
    id: root

    readonly property bool isRegistered: true
    property var flow: null

    component Flow: QtObject {
        id: flow

        readonly property string message: "Authentication is needed to run `/usr/bin/true' as the super user"
        readonly property string actionId: "org.freedesktop.policykit.exec"
        readonly property string inputPrompt: "Password: "
        readonly property bool responseVisible: false
        property bool isResponseRequired: true
        readonly property string supplementaryMessage: ""
        readonly property bool supplementaryIsError: false
        readonly property var identities: [{ displayName: "qa" }, { displayName: "admin" }]
        property var selectedIdentity: flow.identities[0]

        signal authenticationFailed

        function submit(response: string): void {
            verdict.right = response === "right";
            verdict.restart();
        }
        function cancelAuthenticationRequest(): void {
            root.flow = null;
        }
    }

    Component {
        id: flowComponent
        Flow {}
    }

    // PAM takes its time.
    Timer {
        id: verdict
        property bool right: false
        interval: 600
        onTriggered: {
            if (verdict.right)
                root.flow = null;
            else
                root.flow?.authenticationFailed();
        }
    }

    IpcHandler {
        target: "fakePolkit"

        function request(): void {
            root.flow = flowComponent.createObject(root);
        }
        function answer(password: string): void {
            Polkit.submit(password);
        }
    }
}
