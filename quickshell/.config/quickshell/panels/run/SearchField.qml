pragma ComponentBehavior: Bound
import QtQuick

import qs.components
import qs.style
import qs.services.launcher

// The search pill: mode icon, text input, clear button and, for a new agent,
// which one. Owns the keys that drive the view above (a ResultList or an
// AppGrid); the view itself never takes focus.
TextField {
    id: root

    required property Item view

    // Ctrl+Tab: the next mode over (-1 for the previous one).
    signal modeKey(int step)

    readonly property var placeholders: ({
            apps: "Search apps, or type a sum",
            calc: "Type an expression",
            clipboard: "Search clipboard",
            agents: "Project for a new agent"
        })

    large: true
    icon: ({ apps: "search", calc: "calculate", clipboard: "content_paste", agents: "smart_toy" })[Launcher.mode] ?? "search"
    placeholder: root.placeholders[Launcher.mode] ?? ""

    onTextChanged: {
        // A leading ">", "=" or ";" switches mode and is eaten; setting
        // the text re-enters here with the remainder.
        const shown = Launcher.input(root.text);
        if (shown !== root.text) {
            root.text = shown;
            return;
        }
        root.view.reset();
    }

    onKeyPressed: event => {
        const ctrl = event.modifiers & Qt.ControlModifier;
        const k = event.key;
        // On an empty field the cursor has nowhere to go, so left and
        // right move along the grid.
        const across = Launcher.grid && !event.modifiers;
        if (ctrl && (k === Qt.Key_Tab || k === Qt.Key_Backtab)) {
            root.modeKey(k === Qt.Key_Tab ? 1 : -1);
        } else if (ctrl && Launcher.mode === "agents" && (k === Qt.Key_Left || k === Qt.Key_Right)) {
            AgentsLaunch.cycle(k === Qt.Key_Left ? -1 : 1);
        } else if (k === Qt.Key_Tab || (across && k === Qt.Key_Right)) {
            root.view.move(1);
        } else if (k === Qt.Key_Backtab || (across && k === Qt.Key_Left)) {
            root.view.move(-1);
        } else if (k === Qt.Key_Down || (ctrl && (k === Qt.Key_J || k === Qt.Key_N))) {
            root.view.moveRow(1);
        } else if (k === Qt.Key_Up || (ctrl && (k === Qt.Key_K || k === Qt.Key_P))) {
            root.view.moveRow(-1);
        } else if (k === Qt.Key_PageDown) {
            root.view.movePage(1);
        } else if (k === Qt.Key_PageUp) {
            root.view.movePage(-1);
        } else if (k === Qt.Key_Return || k === Qt.Key_Enter) {
            Launcher.activate(Launcher.selected);
        } else if (k === Qt.Key_Backspace && ctrl) {
            root.text = "";
        } else if (k === Qt.Key_Backspace && root.text === "" && Launcher.leaveMode()) {
            root.view.reset();
        } else {
            return;
        }
        event.accepted = true;
    }

    KindPicker {
        visible: Launcher.mode === "agents"
        onPicked: root.focusInput()
    }

    IconButton {
        visible: root.text.length > 0
        icon: "close"
        iconColor: Theme.on_surface_variant
        label: "Clear"
        onClicked: root.text = ""
    }
}
