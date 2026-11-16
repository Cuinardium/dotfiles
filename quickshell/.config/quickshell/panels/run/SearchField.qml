pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

import qs.components
import qs.style
import qs.services.launcher

// The search pill: mode chip, text input, clear button. Owns the keys that
// drive the list; the list itself never takes focus.
StyledRect {
    id: root

    required property ResultList list

    property alias text: input.text

    readonly property var placeholders: ({
            apps: "Search apps",
            calc: "Type an expression",
            clipboard: "Search clipboard",
            agents: "Project for a new agent"
        })
    function focusInput(): void {
        input.forceActiveFocus();
    }

    implicitHeight: 44
    radius: Tokens.appearance.rounding.full
    color: Qt.alpha(Theme.primary, 0.12)

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.appearance.padding.large
        anchors.rightMargin: Tokens.appearance.padding.larger
        spacing: Tokens.appearance.spacing.smaller

        ModeChip {
            mode: Launcher.mode
        }

        TextInput {
            id: input
            Layout.fillWidth: true
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.on_surface_variant
            selectionColor: Qt.alpha(Theme.primary, 0.4)
            font.pixelSize: Tokens.appearance.fontSize.large
            font.family: Tokens.appearance.fontFamily.sans
            clip: true
            focus: true

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: Launcher.mode === "agents" && AgentsLaunch.step === "prompt" ? "First message (optional)" : (root.placeholders[Launcher.mode] ?? "")
                color: Theme.on_surface_variant
                visible: !input.text
            }

            onTextChanged: {
                // A leading ">", "=" or ";" switches mode and is eaten; setting
                // the text re-enters here with the remainder.
                const shown = Launcher.input(input.text);
                if (shown !== input.text) {
                    input.text = shown;
                    return;
                }
                // Rows that don't follow the query (the agent prompt step) keep
                // the selection: you pick a mode, then type, then Enter.
                if (!Launcher.rowsFixed)
                    root.list.reset();
            }

            Keys.onPressed: event => {
                const ctrl = event.modifiers & Qt.ControlModifier;
                const k = event.key;
                if (k === Qt.Key_Down || k === Qt.Key_Tab || (ctrl && (k === Qt.Key_J || k === Qt.Key_N))) {
                    root.list.move(1);
                } else if (k === Qt.Key_Up || k === Qt.Key_Backtab || (ctrl && (k === Qt.Key_K || k === Qt.Key_P))) {
                    root.list.move(-1);
                } else if (k === Qt.Key_PageDown) {
                    root.list.move(root.list.maxRows);
                } else if (k === Qt.Key_PageUp) {
                    root.list.move(-root.list.maxRows);
                } else if (k === Qt.Key_Return || k === Qt.Key_Enter) {
                    Launcher.activate(root.list.currentIndex);
                } else if (k === Qt.Key_Backspace && ctrl) {
                    input.text = "";
                } else if (k === Qt.Key_Backspace && input.text === "" && Launcher.leaveMode()) {
                    root.list.reset();
                } else {
                    return;
                }
                event.accepted = true;
            }
        }

        MaterialIcon {
            text: "close"
            color: Theme.on_surface_variant
            verticalAlignment: Text.AlignVCenter
            visible: input.text.length > 0

            StateLayer {
                radius: Tokens.appearance.rounding.full
                onClicked: input.text = ""
            }
        }
    }
}
