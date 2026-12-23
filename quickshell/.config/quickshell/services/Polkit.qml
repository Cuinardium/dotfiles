pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Polkit

// The session's polkit agent: whatever asks for privileges (pkexec, systemctl,
// udisks...) ends up here, and panels/polkit shows the dialog.
//
// Only one agent can be registered per session, and Quickshell tries once per
// process: if another one (hyprpolkitagent) is already running, `registered`
// stays false until that one is gone and the shell is restarted.
//
// The password only passes through submit(): it is never stored, logged or
// reachable over IPC.
Singleton {
    id: root

    readonly property bool registered: agent.isRegistered
    readonly property var flow: agent.flow
    readonly property bool active: root.flow !== null

    // Latched per request: the flow is gone while the dialog fades out.
    property string message: ""
    property string actionId: ""
    property string userName: ""

    // A response was sent and PAM hasn't answered yet (a wrong password takes
    // it a couple of seconds).
    property bool checking: false
    // What went wrong with the last attempt, or what PAM has to say.
    property string notice: ""
    property bool noticeIsError: false
    // PAM asks for something that isn't secret (a username, a token prompt).
    readonly property bool responseVisible: root.flow?.responseVisible ?? false
    readonly property string prompt: (root.flow?.inputPrompt ?? "").trim().replace(/:$/, "")

    readonly property bool canSwitchUser: (root.flow?.identities.length ?? 0) > 1

    // A request came in, before `active` dialogs react to it: the moment to
    // pick a screen.
    signal requested
    signal failed

    function submit(response: string): void {
        if (!root.flow?.isResponseRequired || root.checking)
            return;
        root.checking = true;
        root.notice = "";
        root.flow.submit(response);
    }

    function cancel(): void {
        root.flow?.cancelAuthenticationRequest();
    }

    // Next of the identities polkit accepts (every member of wheel, usually).
    function switchUser(): void {
        if (!root.canSwitchUser || root.checking)
            return;
        const list = root.flow.identities;
        const i = list.indexOf(root.flow.selectedIdentity);
        root.notice = "";
        root.flow.selectedIdentity = list[(i + 1) % list.length];
        root.userName = root.flow.selectedIdentity.displayName;
    }

    onFlowChanged: {
        root.checking = false;
        root.notice = "";
        if (!root.flow)
            return;
        root.message = root.flow.message;
        root.actionId = root.flow.actionId;
        root.userName = root.flow.selectedIdentity?.displayName ?? "";
        root.requested();
    }

    PolkitAgent {
        id: agent
    }

    Connections {
        target: root.flow

        // The flow starts a new session on its own: just ask again.
        function onAuthenticationFailed(): void {
            root.checking = false;
            // PAM's own reason (a locked account) beats the generic one.
            if (root.notice === "") {
                root.notice = qsTr("That didn't work. Try again.");
                root.noticeIsError = true;
            }
            root.failed();
        }

        // A second question in the same session (password, then a token).
        function onIsResponseRequiredChanged(): void {
            if (root.flow?.isResponseRequired)
                root.checking = false;
        }

        function onSupplementaryMessageChanged(): void {
            root.notice = root.flow?.supplementaryMessage ?? "";
            root.noticeIsError = root.flow?.supplementaryIsError ?? false;
        }
    }
}
